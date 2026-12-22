# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The object types that the planner plans the same way.

Port of the `interchangeable_types` part of Hive Router `0.6.2`
`query_planner/graph/mod.rs`.

Two object types of an interface or a union are in one group when every
subgraph treats them the same way: the same keys, subgraphs, abstract types
and fields. Types that differ in some fields have a profile instead, so
that `interchangeable_for` can compare them for the fields of an operation.
`gql_router.fragment_groups` plans the fragments of such types once.

**Differences from upstream.** Upstream compares parsed directives. This
port compares their text, with the types and the directives in a fixed
order. It reads `@authenticated`, `@requiresScopes` and `@policy` also when
no `@link` names their specification. Upstream then ignores them, so this
port can plan two types apart that upstream plans together.
"""

from gql_language.ast import NO_NODE, Document, Kind, Role
from gql_language.parser import parse
from gql_router.ast import NONE
from gql_router.federation_spec import JoinFieldDirective
from gql_router.store import Store
from gql_router.supergraph_state import (
    DefinitionKind,
    SupergraphDefinition,
    SupergraphField,
    SupergraphState,
)


@fieldwise_init
struct SubgraphProfile(ImplicitlyCopyable, Movable):
    """An object type in one subgraph, as upstream `SubgraphProfile`."""

    var graph_id: Int
    """The graph id, as a symbol."""
    var memberships: Int
    """The interfaces and unions that have the type there, a type set."""
    var resolvable: Bool
    """Whether an entity call can go in."""


struct TypeProfile(Copyable, Movable):
    """What decides how the fields of an object type are planned, as
    upstream `TypeProfile`."""

    var key: List[Int]
    """The fields of the key, sorted: the same plain fields in every
    subgraph."""
    var subgraphs: List[SubgraphProfile]
    """The subgraphs that have the type."""
    var fields: Dict[Int, Int]
    """The profile of each field that does not name the type, by field."""

    def __init__(out self, var key: List[Int]):
        """Start a profile with no subgraphs and no fields.

        Args:
            key: The fields of the key, sorted.
        """
        self.key = key^
        self.subgraphs = List[SubgraphProfile]()
        self.fields = Dict[Int, Int]()

    def _subgraph(self, graph_id: Int) -> Int:
        """Return the position of a subgraph, or `NONE`."""
        for index in range(len(self.subgraphs)):  # pragma: no branch
            # A type is in at least one subgraph.
            if self.subgraphs[index].graph_id == graph_id:
                return index
        return NONE

    def _same_field(self, other: Self, field: Int) -> Bool:
        """Return True if both types have a field with the same profile."""
        var own = self.fields.get(field)
        var theirs = other.fields.get(field)
        return Bool(own) and Bool(theirs) and own.value() == theirs.value()

    def is_planned_like(
        self, other: Self, fields: List[Int], subgraphs: List[Int]
    ) -> Bool:
        """Return True if some fields of two types are planned the same way.

        Args:
            other: The profile of the other type.
            fields: The field names, as symbols.
            subgraphs: The graph ids that the objects come from.

        Returns:
            Whether the types have the same key and the same fields, are in
            each of the subgraphs, and are in the same abstract types where
            both are.
        """
        if self.key != other.key:
            return False
        for name in self.key:  # pragma: no branch
            # A profile has a key.
            if not self._same_field(other, name):
                return False
        for own in self.subgraphs:  # pragma: no branch
            # A type is in at least one subgraph.
            var index = other._subgraph(own.graph_id)
            if index == NONE:
                continue
            ref theirs = other.subgraphs[index]
            if (
                own.memberships != theirs.memberships
                or own.resolvable != theirs.resolvable
            ):
                return False
        for graph_id in subgraphs:  # pragma: no branch
            # The caller gives at least one subgraph.
            if (
                self._subgraph(graph_id) == NONE
                or other._subgraph(graph_id) == NONE
            ):
                return False
        for name in fields:  # pragma: no branch
            # The caller gives at least one field.
            if not self._same_field(other, name):
                return False
        return True


@fieldwise_init
struct RequiredFields(Copyable, Movable):
    """What the `@requires` of a field needs, as an entry of upstream
    `RequiredFields`."""

    var is_plain: Bool
    """Whether it is only fields with no selections and no arguments."""
    var names: List[Int]
    """Those fields, as symbols."""


struct TypeGroups(Movable):
    """The object types that the planner plans the same way, as the
    `type_groups`, `type_profiles` and `required_fields` of upstream
    `Graph`."""

    var groups: Dict[Int, Int]
    """The group of each type that shares one with another type."""
    var profiles: Dict[Int, TypeProfile]
    """The profile of each type whose key is the same plain fields in every
    subgraph."""
    var required: Dict[Int, RequiredFields]
    """What each field with `@requires` needs, by type and field."""

    def __init__(out self):
        """Start with no types."""
        self.groups = Dict[Int, Int]()
        self.profiles = Dict[Int, TypeProfile]()
        self.required = Dict[Int, RequiredFields]()

    def is_empty(self) -> Bool:
        """Return True if every type is planned on its own.

        Returns:
            Whether there is no group and no profile.
        """
        return len(self.groups) == 0 and len(self.profiles) == 0

    def has_type(self, type_name: Int) -> Bool:
        """Return True if a type can be planned with another one.

        Args:
            type_name: The type, as a symbol.

        Returns:
            Whether the type has a group or a profile.
        """
        return type_name in self.groups or type_name in self.profiles

    def interchangeable(self, a: Int, b: Int) -> Bool:
        """Return True if the planner cannot tell two types apart.

        Args:
            a: A type, as a symbol.
            b: Another type, as a symbol.

        Returns:
            Whether both are in one group.
        """
        var own = self.groups.get(a)
        var theirs = self.groups.get(b)
        return Bool(own) and Bool(theirs) and own.value() == theirs.value()

    def interchangeable_for(
        self, a: Int, b: Int, fields: List[Int], subgraphs: List[Int]
    ) -> Bool:
        """Return True if the planner plans some fields of two types the same
        way, as upstream `interchangeable_for`.

        Args:
            a: A type, as a symbol.
            b: Another type, as a symbol.
            fields: The field names, as symbols.
            subgraphs: The graph ids that the objects come from.

        Returns:
            Whether the types are in one group, or have the same profile for
            these fields.
        """
        if self.interchangeable(a, b):
            return True
        var own = self.profiles.get(a)
        var theirs = self.profiles.get(b)
        if not own or not theirs:
            return False
        return own.value().is_planned_like(theirs.value(), fields, subgraphs)

    def required_by(
        self, type_name: Int, field: Int
    ) -> Optional[RequiredFields]:
        """Return what the `@requires` of a field needs.

        Args:
            type_name: The type, as a symbol.
            field: The field, as a symbol.

        Returns:
            The fields, or `None` for a field without `@requires`.
        """
        return self.required.get(_pair(type_name, field))


def _pair(type_name: Int, field: Int) -> Int:
    """Pack a type and a field symbol into one key."""
    return (type_name << 32) | field


def _put(mut out: String, text: String):
    """Write a text with its length, so that two lists of texts are equal
    only when each text is."""
    out += String(text.byte_length())
    out += ":"
    out += text


def _put_optional(mut out: String, text: Optional[String]):
    """Write an optional text."""
    if text:
        _put(out, text.value())
    else:
        out += "-"


def _put_sorted(mut out: String, var texts: List[String]):
    """Write texts in a fixed order."""
    sort(texts)
    for text in texts:
        _put(out, text)
    out += ";"


def _join_field_text(store: Store, join: JoinFieldDirective) -> String:
    """Return a `@join__field` as text."""
    var out = String(join.graph_id)
    _put_optional(out, join.requires)
    _put_optional(out, join.provides)
    if join.type_in_graph:
        _put(out, join.type_in_graph.value().text(store))
    out += "x" if join.external else "-"
    out += "u" if join.used_overridden else "-"
    _put_optional(out, join.override_value)
    if join.override_label:
        ref label = join.override_label.value()
        out += "p" + String(label.percent) + "c" + String(label.custom)
    return out^


def _field_text(
    store: Store, field: SupergraphField, with_subgraphs: Bool
) -> String:
    """Return everything about a field that the graph is built from, as
    upstream `FieldProfile`.

    `with_subgraphs` is false when it does not matter which subgraphs
    resolve the field."""
    var out = String(field.name)
    out += "i" if field.inaccessible else "-"
    _put(out, field.field_type.text(store))
    for join in field.join_field:
        _put(out, _join_field_text(store, join))
    var arguments = List[String]()
    for argument in field.arguments:
        arguments.append(
            String(argument.name) + "," + argument.argument_type.text(store)
        )
    _put_sorted(out, arguments^)
    _put(out, field.traits)
    if with_subgraphs:
        for subgraph in field.resolvable_in:
            out += "," + String(subgraph)
    return out^


def _names_type(field: SupergraphField, type_name: Int) -> Bool:
    """Return True if a field returns a type, or takes or reads it."""
    if field.field_type.name == type_name:
        return True
    for argument in field.arguments:
        if argument.argument_type.name == type_name:
            return True
    for join in field.join_field:
        if join.type_in_graph and join.type_in_graph.value().name == type_name:
            return True
    return False


def _type_text(
    store: Store, object: SupergraphDefinition, unions: List[Tuple[Int, Int]]
) -> String:
    """Return everything about an object type that the graph is built from,
    but its name, as upstream `TypeSignature`."""
    var out = String()
    var joins = List[String]()
    for join in object.join_types:
        var text = String(join.graph_id)
        _put_optional(text, join.key)
        text += "e" if join.extension else "-"
        text += "r" if join.resolvable else "-"
        text += "o" if join.is_interface_object else "-"
        joins.append(text^)
    _put_sorted(out, joins^)
    var implements = List[String]()
    for join in object.join_implements:
        implements.append(String(join.graph_id) + "," + String(join.interface))
    _put_sorted(out, implements^)
    var members = List[String]()
    for item in unions:
        members.append(String(item[0]) + "," + String(item[1]))
    _put_sorted(out, members^)
    _put(out, object.traits)
    var fields = List[String]()
    for field in object.fields:  # pragma: no branch
        # A type has at least one field.
        fields.append(_field_text(store, field, True))
    _put_sorted(out, fields^)
    return out^


def plain_field_names(
    mut store: Store, fields: String
) raises -> Optional[List[Int]]:
    """Return the names of a field set that has only fields with no
    selections, arguments, aliases and directives, as upstream
    `plain_field_names`.

    Args:
        store: The store; the names are added to it.
        fields: The field set, such as `price currency`.

    Returns:
        The names, as symbols, or `None` for another field set.

    Raises:
        Error: When the field set does not parse.
    """
    var document = parse("{" + fields + "}")
    var names = List[Int]()
    var set = document.first_child(document.definitions()[0])
    var item = document.first_child(set)
    while item != NO_NODE:
        # A plain field has only its name below it.
        var first = document.first_child(item)
        if (
            document.kind(item) != Kind.FIELD
            or document.next_sibling(first) != NO_NODE
        ):
            return None
        names.append(store.sym(document.name(item)))
        item = document.next_sibling(item)
    return names^


def _add_type_conditions(
    mut store: Store, document: Document, node: Int, mut named: Dict[Int, Bool]
):
    """Add the types that the inline fragments below a node name."""
    var child = document.first_child(node)
    while child != NO_NODE:
        if document.kind(child) == Kind.NAMED_TYPE:
            named[store.sym(document.name(child))] = True
        _add_type_conditions(store, document, child, named)
        child = document.next_sibling(child)


def _types_named_in_field_sets(
    mut store: Store, state: SupergraphState
) raises -> Dict[Int, Bool]:
    """Return the types that a `... on T` in a field set names, as upstream
    `types_named_in_field_sets`. Such a type gets something that the others
    do not get."""
    var field_sets = Dict[String, Bool]()
    for definition in state.definitions:  # pragma: no branch
        # A supergraph has at least its query type.
        for join in definition.join_types:
            if join.key:
                field_sets[join.key.value()] = True
        for field in definition.fields:
            for join in field.join_field:
                if join.provides:
                    field_sets[join.provides.value()] = True
                if join.requires:
                    field_sets[join.requires.value()] = True
    var named = Dict[Int, Bool]()
    for fields in field_sets.keys():
        var document = parse("{" + fields + "}")
        _add_type_conditions(store, document, document.root, named)
    return named^


def _is_behind_interface_object(
    state: SupergraphState, object: SupergraphDefinition
) -> Bool:
    """Return True if an interface of an object type has a key, or is an
    interface object in some subgraph. The object type then has moves of its
    own."""
    for implements in object.join_implements:
        var interface = state.definition(implements.interface)
        if interface == NONE:
            continue
        for join in state.definitions[interface].join_types:
            if join.is_interface_object or join.key:
                return True
    return False


def _shared_key(
    mut store: Store, object: SupergraphDefinition
) raises -> List[Int]:
    """Return the fields of the key of an object type, sorted, when it is the
    same plain fields in every subgraph; empty when it is not."""
    var shared = List[Int]()
    for join in object.join_types:
        if not join.key:
            return List[Int]()
        var names = plain_field_names(store, join.key.value())
        if not names:
            return List[Int]()
        var key = names.take()
        sort(key)
        if len(shared) == 0:
            shared = key^
        elif shared != key:
            return List[Int]()
    return shared^


def _is_leaf_type(state: SupergraphState, type_name: Int) -> Bool:
    """Return True for a scalar and an enum."""
    var definition = state.definition(type_name)
    return (
        definition == NONE
        or not state.definitions[definition].is_composite_type()
    )


def _type_profile(
    mut store: Store,
    state: SupergraphState,
    object: SupergraphDefinition,
    unions: List[Tuple[Int, Int]],
    var key: List[Int],
    mut field_ids: Dict[String, Int],
) -> TypeProfile:
    """Return the profile of an object type with a shared key, as upstream
    `type_profile`."""
    var profile = TypeProfile(key^)
    for join in object.join_types:  # pragma: no branch
        # A type is in at least one subgraph.
        var memberships = List[Int]()
        for implements in object.join_implements:
            if implements.graph_id == join.graph_id:
                memberships.append(implements.interface)
        for item in unions:
            if item[1] == join.graph_id:
                memberships.append(item[0])
        profile.subgraphs.append(
            SubgraphProfile(
                join.graph_id, store.type_set(memberships), join.resolvable
            )
        )
    for field in object.fields:  # pragma: no branch
        # A type has at least one field.
        if _names_type(field, object.name):
            continue
        # A leaf without `@join__field` is in every subgraph that has the
        # type, so also in the one that the objects are in, and a path there
        # is better than any other. So it does not matter which subgraphs
        # those are. Below a field with selections, a path through another
        # subgraph can win.
        var is_local_leaf = len(field.join_field) == 0 and _is_leaf_type(
            state, field.field_type.name
        )
        var text = _field_text(store, field, not is_local_leaf)
        var id = field_ids.get(text).or_else(len(field_ids))
        field_ids[text^] = id
        profile.fields[field.name] = id
    return profile^


def _add_required_fields(
    mut store: Store, object: SupergraphDefinition, mut groups: TypeGroups
) raises:
    """Read what the `@requires` of each field of a type needs, as upstream
    `required_fields`."""
    for field in object.fields:  # pragma: no branch
        # A type has at least one field.
        var required = RequiredFields(True, List[Int]())
        var has_requires = False
        for join in field.join_field:
            if not join.requires:
                continue
            has_requires = True
            var names = plain_field_names(store, join.requires.value())
            if not names:
                required.is_plain = False
                break
            required.names.extend(names.take())
        if has_requires:
            groups.required[_pair(object.name, field.name)] = required^


def new_type_groups(
    mut store: Store, state: SupergraphState
) raises -> TypeGroups:
    """Find the object types that the planner plans the same way, as upstream
    `interchangeable_types`.

    Args:
        store: The store; the names of the field sets are added to it.
        state: The supergraph.

    Returns:
        The types. It is empty when a field of the supergraph has an argument
        from `@fromContext`: the value depends on the whole path.

    Raises:
        Error: When a field set does not parse.
    """
    var out = TypeGroups()
    # Fragments on two object types are only side by side under a field of an
    # interface or a union that has both, so no other type is compared.
    var in_abstract_types = Dict[Int, Bool]()
    var unions = Dict[Int, List[Tuple[Int, Int]]]()
    for definition in state.definitions:  # pragma: no branch
        # A supergraph has at least its query type.
        for field in definition.fields:
            for join in field.join_field:
                if len(join.context_arguments) > 0:
                    return out^
        for name in state.possible_types(definition.name):
            in_abstract_types[name] = True
        for member in definition.union_members:
            var known = unions.get(member.member).or_else(
                List[Tuple[Int, Int]]()
            )
            known.append((definition.name, member.graph))
            unions[member.member] = known^
    if len(in_abstract_types) < 2:
        return out^
    var named = _types_named_in_field_sets(store, state)
    var field_ids = Dict[String, Int]()
    var same = Dict[String, List[Int]]()
    for object in state.definitions:  # pragma: no branch
        # A supergraph has at least its query type.
        if (
            object.kind != DefinitionKind.OBJECT
            or object.name not in in_abstract_types
            or object.root_type != NONE
            or object.name in named
            or _is_behind_interface_object(state, object)
        ):
            continue
        _add_required_fields(store, object, out)
        var memberships = unions.get(object.name).or_else(
            List[Tuple[Int, Int]]()
        )
        var key = _shared_key(store, object)
        if len(key) > 0:
            out.profiles[object.name] = _type_profile(
                store, state, object, memberships, key^, field_ids
            )
        # A type that names itself has nothing in common with another one.
        var names_itself = False
        for field in object.fields:  # pragma: no branch
            # A type has at least one field.
            if _names_type(field, object.name):
                names_itself = True
        if names_itself:
            continue
        var text = _type_text(store, object, memberships)
        var names = same.get(text).or_else(List[Int]())
        names.append(object.name)
        same[text^] = names^
    for names in same.values():
        if len(names) > 1:
            for name in names:  # pragma: no branch
                # There is more than one name.
                out.groups[name] = names[0]
    return out^
