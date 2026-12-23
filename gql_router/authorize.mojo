# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Apply `@authenticated`, `@requiresScopes` and `@policy` to a request.

Port of `apply_authorization_to_operation` in Hive Router `0.6.2`
`pipeline/authorization/mod.rs`, on the normalized
operation of this router.

`AuthRules.from_supergraph` reads the directives of each type and field of
the supergraph. For one request, `denied_elements` names the types and
fields that its `UserAuth` cannot see, with `authorization_allows`. A field
is denied when its parent type, the field, or its output type is denied.

`filter_operation` copies the normalized operation without the denied
fields and the fragments on denied types, so that no subgraph resolves them.
It returns one `AuthorizationError` for each. `authorization_errors` gives
the errors of one request: `Unauthorized field or type` with the code
`UNAUTHORIZED_FIELD_OR_TYPE` and the `affectedPath` of its response keys. A
fragment has the path of the field around it. A selection that `@skip` or
`@include` turns off has no error. A selection set that loses every
field keeps `__typename`, so the subgraph operation stays valid. The
projection plan of the whole operation then writes `null` for each denied
field, and the `null` bubbles as for any non-null field.

**Differences from upstream.** This router has no JWT plugin. The caller
gives the identity, the scopes and the policies of a request as a
`UserAuth`, and an anonymous request is the default. As upstream,
`@authenticated` and `@requiresScopes` apply by default: a router with no
identity source treats each request as anonymous, and does not serve those
fields. Only filter mode is ported: a denied field is `null` with an error,
and the request is not rejected. An error has no `path`, only
`affectedPath`. Upstream also removes a `__typename` in a fragment on a
denied type.
"""

from std.collections import Dict, Set

from gql_language.ast import NO_NODE, Document, Kind, Role
from gql_router.ast import NONE, Cond, ItemKind
from gql_router.authorization import AuthRule, UserAuth, authorization_allows
from gql_router.exec_variables import CoerceVariablesPayload
from gql_router.graphql_error import GraphQLError, graphql_error
from gql_router.operation import OperationDefinition
from gql_router.schema_metadata import SchemaMetadata
from gql_router.store import Store

comptime UNAUTHORIZED_MESSAGE = "Unauthorized field or type"
"""The message of the error of a denied field."""
comptime UNAUTHORIZED_CODE = "UNAUTHORIZED_FIELD_OR_TYPE"
"""The code of the error of a denied field."""


def anonymous() -> UserAuth:
    """Return the identity of a request that has none.

    Returns:
        Not authenticated, with no scopes and no policies.
    """
    return UserAuth(False, List[String](), List[String]())


def _groups(document: Document, value: Int) -> List[List[String]]:
    """Read a `[[String!]!]!` argument: an OR of AND groups. An outer item
    that is one string is a group of that string, as input coercion makes
    it.

    An empty list requires nothing, as upstream, so it gives one empty group,
    which every request satisfies. A group with an item that is not a string
    is left out: no request satisfies it. Upstream refuses such a supergraph.
    """
    var out = List[List[String]]()
    if value == NO_NODE or document.kind(value) != Kind.LIST:
        return out^
    if document.count(value, Role.LIST_ITEM) == 0:
        out.append(List[String]())
        return out^
    for item in document.children(value, Role.LIST_ITEM):  # pragma: no branch
        # The list has at least one item.
        var group = List[String]()
        var valid = True
        if document.kind(item) == Kind.LIST:
            for name in document.children(item, Role.LIST_ITEM):
                if document.kind(name) == Kind.STRING:
                    group.append(document.string_value(name))
                else:
                    valid = False
        elif document.kind(item) == Kind.STRING:
            group.append(document.string_value(item))
        else:
            valid = False
        if valid:
            out.append(group^)
    return out^


def _argument(document: Document, directive: Int, name: StringSpan) -> Int:
    """Return the value of a directive argument, or `NO_NODE`."""
    for argument in document.children(directive, Role.ARGUMENT):
        if document.name(argument) == name:
            return document.child(argument, Role.VALUE)
    return NO_NODE


def _rule_of(document: Document, node: Int) -> Optional[AuthRule]:
    """Return the authorization directives of a definition, or none."""
    var rule = AuthRule(
        False, False, List[List[String]](), False, List[List[String]]()
    )
    var found = False
    for directive in document.children(node, Role.DIRECTIVE):
        var name = document.name(directive)
        if name == "authenticated":
            rule.authenticated = True
            found = True
        elif name == "requiresScopes":
            rule.has_scopes = True
            rule.scope_groups.extend(
                _groups(document, _argument(document, directive, "scopes"))
            )
            found = True
        elif name == "policy":
            rule.has_policies = True
            rule.policy_groups.extend(
                _groups(document, _argument(document, directive, "policies"))
            )
            found = True
    if not found:
        return None
    return rule^


def _merge(mut rules: Dict[String, AuthRule], key: String, var rule: AuthRule):
    """Add a rule, or join it to the rule of a type and its extension."""
    var existing = rules.get(key)
    if not existing:
        rules[key] = rule^
        return
    var joined = existing.value().copy()
    joined.authenticated = joined.authenticated or rule.authenticated
    if rule.has_scopes:
        joined.has_scopes = True
        joined.scope_groups.extend(rule.scope_groups.copy())
    if rule.has_policies:
        joined.has_policies = True
        joined.policy_groups.extend(rule.policy_groups.copy())
    rules[key] = joined^


struct AuthRules(Copyable, Movable):
    """The authorization directives of a supergraph."""

    var types: Dict[String, AuthRule]
    """The rule of each type that has one, by type name."""
    var fields: Dict[String, AuthRule]
    """The rule of each field that has one, by `Type.field`."""

    def __init__(out self):
        """Make an empty set of rules."""
        self.types = Dict[String, AuthRule]()
        self.fields = Dict[String, AuthRule]()

    def is_empty(self) -> Bool:
        """Return True when no type and no field has a rule.

        Returns:
            Whether the supergraph has no authorization directive.
        """
        return len(self.types) == 0 and len(self.fields) == 0

    @staticmethod
    def from_supergraph(document: Document) -> AuthRules:
        """Read the rules of each type and field of a supergraph.

        Args:
            document: The supergraph document.

        Returns:
            The rules.
        """
        var out = AuthRules()
        for definition in document.definitions():  # pragma: no branch
            # A document always has a definition.
            var kind = document.kind(definition)
            if not (kind.is_type_definition() or kind.is_type_extension()):
                continue
            var type_name = String(document.name(definition))
            var own = _rule_of(document, definition)
            if own:
                _merge(out.types, type_name, own.value().copy())
            for field in document.children(definition, Role.FIELD):
                var rule = _rule_of(document, field)
                if rule:
                    _merge(
                        out.fields,
                        type_name + "." + String(document.name(field)),
                        rule.value().copy(),
                    )
        return out^


struct DeniedElements(Copyable, Movable):
    """The types and fields that one request cannot see."""

    var types: Set[String]
    """The denied type names."""
    var fields: Set[String]
    """The denied fields, as `Type.field`."""
    var signature: String
    """The denied names, sorted and joined: the part of the cache key that
    depends on the request. Empty when nothing is denied."""

    def __init__(out self):
        """Deny nothing."""
        self.types = Set[String]()
        self.fields = Set[String]()
        self.signature = String()

    def is_empty(self) -> Bool:
        """Return True when the request can see everything.

        Returns:
            Whether no type and no field is denied.
        """
        return self.signature.byte_length() == 0

    def field_denied(
        self, parent: StringSpan, field: StringSpan, output: StringSpan
    ) -> Bool:
        """Return True when a field is denied.

        Args:
            parent: The parent type.
            field: The field name.
            output: The named output type of the field.

        Returns:
            Whether the parent type, the field or the output type is denied.
        """
        if self.is_empty():
            return False
        return (
            String(parent) in self.types
            or String(parent) + "." + String(field) in self.fields
            or String(output) in self.types
        )


def denied_elements(
    rules: AuthRules, user: UserAuth, enforce_jwt: Bool
) -> DeniedElements:
    """Name the types and fields that a request cannot see.

    Args:
        rules: The rules of the supergraph.
        user: The identity, scopes and policies of the request.
        enforce_jwt: Whether `@authenticated` and `@requiresScopes` apply.

    Returns:
        The denied elements.
    """
    var out = DeniedElements()
    var names = List[String]()
    for entry in rules.types.items():
        if not authorization_allows(entry.value, user, enforce_jwt):
            out.types.add(entry.key)
            names.append("type " + entry.key)
    for entry in rules.fields.items():
        if not authorization_allows(entry.value, user, enforce_jwt):
            out.fields.add(entry.key)
            names.append(entry.key)
    sort(names)
    out.signature = String(",").join(names)
    return out^


struct AuthorizationError(Copyable, Movable):
    """The error of a denied selection, and when a request gets it.

    A plan serves requests with different variables, and upstream gives no
    error for a selection that `@skip` or `@include` turns off. So the error
    keeps the conditions of its selection and of each selection around it.
    """

    var path: String
    """The response keys of the selection, joined with a dot."""
    var conditions: List[Cond]
    """The `@skip` and `@include` conditions around the selection."""

    def __init__(out self, var path: String, conditions: List[Cond]):
        """Hold a path and its conditions.

        Args:
            path: The response keys.
            conditions: The conditions around the selection.
        """
        self.path = path^
        self.conditions = conditions.copy()

    def applies(self, store: Store, variables: CoerceVariablesPayload) -> Bool:
        """Return True when a request selects the denied selection, as
        upstream `is_ignored` returns False for it and its parents.

        Args:
            store: The store with the variable names.
            variables: The coerced variables of the request.

        Returns:
            Whether the request gets the error.
        """
        for condition in self.conditions:
            if condition.skip != NONE and variables.variable_equals_true(
                store.name(condition.skip)
            ):
                return False
            if (
                condition.include != NONE
                and not variables.variable_equals_true(
                    store.name(condition.include)
                )
            ):
                return False
        return True


def authorization_errors(
    errors: List[AuthorizationError],
    store: Store,
    variables: CoerceVariablesPayload,
) -> List[GraphQLError]:
    """Return the errors that one request gets.

    Args:
        errors: The errors of `filter_operation`.
        store: The store with the variable names.
        variables: The coerced variables of the request.

    Returns:
        One GraphQL error for each denied selection that the request selects.
    """
    var out = List[GraphQLError]()
    for ref entry in errors:
        if entry.applies(store, variables):
            var error = graphql_error(String(UNAUTHORIZED_MESSAGE))
            error.code = String(UNAUTHORIZED_CODE)
            error.affected_path = entry.path
            out.append(error^)
    return out^


def _filter_set(
    mut store: Store,
    metadata: SchemaMetadata,
    set: Int,
    parent_type: String,
    path: String,
    conditions: List[Cond],
    denied: DeniedElements,
    mut errors: List[AuthorizationError],
):
    """Remove the denied selections under a selection set, in place."""
    var kept = List[Int]()
    for child in store.children(set):
        var item = store.items[child]
        var around = conditions.copy()
        var condition = Cond(item.skip, item.include)
        if condition.is_some():
            around.append(condition)
        if item.kind == ItemKind.FIELD:
            var name = String(store.name(item.name))
            var info = metadata.field_types.get(parent_type + "." + name)
            if not info:
                # `__typename` and the introspection fields have no rule.
                kept.append(child)
                continue
            var output = info.value().output_type_name
            var key = path + String(store.name(store.response_key(child)))
            if denied.field_denied(parent_type, name, output):
                errors.append(AuthorizationError(key^, around))
                continue
            if item.first != NONE:
                _filter_set(
                    store,
                    metadata,
                    child,
                    output,
                    key + ".",
                    around,
                    denied,
                    errors,
                )
            kept.append(child)
        else:
            # A normalized operation has only inline fragments.
            var type_condition = String(store.name(item.name))
            if type_condition in denied.types:
                # One error for the fragment, at the field around it.
                errors.append(
                    AuthorizationError(String(path.removesuffix(".")), around)
                )
                continue
            _filter_set(
                store,
                metadata,
                child,
                type_condition,
                path,
                around,
                denied,
                errors,
            )
            if not store.is_empty(child):
                kept.append(child)
    if len(kept) == 0 and path.byte_length() > 0:
        # An empty selection set under a field is not valid: ask for
        # `__typename`, which the projection of the client operation does
        # not write. An empty root set plans no fetch.
        kept.append(
            store.add_item(
                ItemKind.FIELD, name=store.sym("__typename"), omit=True
            )
        )
    store.set_children(set, kept)


def filter_operation(
    mut store: Store,
    metadata: SchemaMetadata,
    operation: OperationDefinition,
    root_type: String,
    denied: DeniedElements,
) -> Tuple[OperationDefinition, List[AuthorizationError]]:
    """Copy an operation without the fields that a request cannot see.

    Args:
        store: The store with the selections; the copy goes into it.
        metadata: The metadata of the consumer schema.
        operation: The normalized operation. It does not change.
        root_type: The root type of the operation.
        denied: The denied elements of the request.

    Returns:
        The filtered copy, and one error for each removed field or fragment.
    """
    var errors = List[AuthorizationError]()
    var copy = operation.copy()
    copy.selection_set = store.copy_set(operation.selection_set)
    _filter_set(
        store,
        metadata,
        copy.selection_set,
        root_type,
        String(),
        List[Cond](),
        denied,
        errors,
    )
    return (copy^, errors^)
