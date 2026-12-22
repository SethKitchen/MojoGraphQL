# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.
"""The validation rules of `@defer`.

Port of `DeferDirectiveOnRootField` and `DeferDirectiveLabel` of
graphql-tools 0.5.15 `validation/rules/defer_directive_on_root_field.rs`
and `defer_directive_label.rs`, and of `DeferInSubscriptionRule` and
`MaxDefersRule` of hive-router 0.6.2 `pipeline/validation/`.

- **`DeferDirectiveOnRootField`:** `@defer` is not on the root selection
  set of a mutation or a subscription. A fragment on the root counts too.
- **`DEFER_IN_SUBSCRIPTION`:** a subscription has no `@defer` below the
  root, except a literal `@defer(if: false)`.
- **`DeferDirectiveLabel`:** a `label` is a static string, and unique in
  the document.
- **`MAX_DEFERS_EXCEEDED`:** an operation has at most a given count of
  `@defer`. A fragment counts for each place that spreads it. The contents
  of a `@defer` whose `if` is a variable count twice.

**Differences from upstream.** Each rule walks the document by itself, so
the errors are in the order of the rules, and they come after the errors
of the other rules.
"""

from gql_language.ast import NO_NODE, Document, Kind, OperationType, Role
from gql_router.graphql_error import GraphQLError, error_with_code

comptime DEFAULT_MAX_DEFERS = 4
"""How many `@defer` an operation can have, as upstream `limits`."""

comptime _MANY = 1 << 40
"""A count that no limit reaches. A larger count stops here."""


def _error(
    document: Document, message: String, code: String, at: List[Int]
) -> GraphQLError:
    """Make an error at some nodes."""
    var error = error_with_code(message, code)
    # Every caller gives a node.
    for node in at:  # pragma: no branch
        var location = document.location(node)
        error.lines.append(location.line)
        error.columns.append(location.column)
    return error^


def _defer(document: Document, node: Int) -> Int:
    """Return the `@defer` of a selection, or `NO_NODE`."""
    var directive = document.child(node, Role.DIRECTIVE)
    while directive != NO_NODE:
        if document.name(directive) == "defer":
            return directive
        directive = document.next_with_role(directive)
    return NO_NODE


def _argument(document: Document, directive: Int, name: StringSpan) -> Int:
    """Return the value of an argument, or `NO_NODE`."""
    var argument = document.child(directive, Role.ARGUMENT)
    while argument != NO_NODE:
        if document.name(argument) == name:
            return document.child(argument, Role.VALUE)
        argument = document.next_with_role(argument)
    return NO_NODE


def _if_kind(document: Document, directive: Int) -> Optional[Kind]:
    """Return the kind of the `if` of a `@defer`, or None."""
    var value = _argument(document, directive, "if")
    if value == NO_NODE:
        return None
    return document.kind(value)


def _never_defers(document: Document, directive: Int) -> Bool:
    """Tell whether a `@defer` is a literal `@defer(if: false)`."""
    var value = _argument(document, directive, "if")
    if value == NO_NODE or document.kind(value) != Kind.BOOLEAN:
        return False
    return not document.boolean_value(value)


struct _DeferRules(Movable):
    """The fragments of a document, and the state of the rules."""

    var names: List[String]
    """The name of each fragment."""
    var bodies: List[Int]
    """The selection set of each fragment, parallel to `names`."""
    var counts: List[Int]
    """How many `@defer` each fragment brings; -1 before the count."""
    var walked: List[Tuple[Int, Bool]]
    """The fragments that the subscription rule read, and whether on the
    root type."""
    var crossed: Int
    """Where the count of an operation first went over the limit."""
    var errors: List[GraphQLError]
    """The errors."""

    def __init__(out self, document: Document):
        """Find the fragments of a document.

        Args:
            document: The document.
        """
        self.names = List[String]()
        self.bodies = List[Int]()
        self.counts = List[Int]()
        self.walked = List[Tuple[Int, Bool]]()
        self.crossed = NO_NODE
        self.errors = List[GraphQLError]()
        var node = document.child(document.root, Role.DEFINITION)
        while node != NO_NODE:
            if document.kind(node) == Kind.FRAGMENT_DEFINITION:
                self.names.append(String(document.name(node)))
                self.bodies.append(document.child(node, Role.SELECTION_SET))
                self.counts.append(-1)
            node = document.next_with_role(node)

    def _fragment(self, document: Document, spread: Int) -> Int:
        """Return the index of the fragment of a spread, or -1."""
        var name = document.name(spread)
        for index in range(len(self.names)):
            if self.names[index] == name:
                return index
        return -1

    def on_root_field(
        mut self,
        document: Document,
        set: Int,
        place: String,
        mut visited: List[Int],
    ):
        """Check the root selection set of a mutation or a subscription.

        Args:
            document: The document.
            set: The selection set.
            place: Such as `mutation type "Mutation"`.
            visited: The fragments that this operation already read.
        """
        var selection = document.child(set, Role.SELECTION)
        while selection != NO_NODE:
            var kind = document.kind(selection)
            if kind != Kind.FIELD:
                var directive = _defer(document, selection)
                if directive != NO_NODE:
                    self.errors.append(
                        _error(
                            document,
                            "Defer directive cannot be used on root "
                            + place
                            + ".",
                            "DeferDirectiveOnRootField",
                            [directive],
                        )
                    )
                if kind == Kind.INLINE_FRAGMENT:
                    self.on_root_field(
                        document,
                        document.child(selection, Role.SELECTION_SET),
                        place,
                        visited,
                    )
                else:
                    var index = self._fragment(document, selection)
                    if index >= 0 and index not in visited:
                        visited.append(index)
                        self.on_root_field(
                            document, self.bodies[index], place, visited
                        )
            selection = document.next_with_role(selection)

    def in_subscription(mut self, document: Document, set: Int, at_root: Bool):
        """Check a selection set of a subscription.

        Args:
            document: The document.
            set: The selection set.
            at_root: Whether the set is on the subscription type.
        """
        var selection = document.child(set, Role.SELECTION)
        while selection != NO_NODE:
            var kind = document.kind(selection)
            var directive = _defer(document, selection)
            if (
                directive != NO_NODE
                and not at_root
                and not _never_defers(document, directive)
            ):
                self.errors.append(
                    _error(
                        document,
                        "`@defer` is not supported in subscriptions.",
                        "DEFER_IN_SUBSCRIPTION",
                        [directive],
                    )
                )
            if kind == Kind.FRAGMENT_SPREAD:
                var index = self._fragment(document, selection)
                var seen = index < 0
                for walk in self.walked:
                    if walk[0] == index and walk[1] == at_root:
                        seen = True
                if not seen:
                    self.walked.append((index, at_root))
                    self.in_subscription(document, self.bodies[index], at_root)
            else:
                # A leaf field has no selection set, and so no selection.
                var inner = document.child(selection, Role.SELECTION_SET)
                if inner != NO_NODE:
                    self.in_subscription(
                        document, inner, at_root and kind != Kind.FIELD
                    )
            selection = document.next_with_role(selection)

    def label(mut self, document: Document):
        """Check the label of each `@defer`, in document order.

        Args:
            document: The document.
        """
        var labels = List[String]()
        var known = List[Int]()
        var found = List[Int]()
        # A document always has nodes.
        for node in range(len(document.nodes)):  # pragma: no branch
            if (
                document.kind(node) == Kind.DIRECTIVE
                and document.name(node) == "defer"
            ):
                found.append(node)
        for directive in found:
            var value = _argument(document, directive, "label")
            if value == NO_NODE or document.kind(value) == Kind.NULL:
                continue
            if document.kind(value) != Kind.STRING:
                self.errors.append(
                    _error(
                        document,
                        'Argument "@defer(label:)" must be a static string.',
                        "DeferDirectiveLabel",
                        [directive],
                    )
                )
                continue
            var label = document.string_value(value)
            var first = 0
            while first < len(labels) and labels[first] != label:
                first += 1
            if first < len(labels):
                self.errors.append(
                    _error(
                        document,
                        (
                            'Value for argument "defer(label:)" must be'
                            " unique across all Defer directive usages."
                        ),
                        "DeferDirectiveLabel",
                        [known[first], directive],
                    )
                )
            else:
                labels.append(label^)
                known.append(directive)

    def _add(mut self, total: Int, count: Int, at: Int, limit: Int) -> Int:
        """Add to a count; note `at` when the count first goes over the
        limit."""
        var sum = min(total + count, _MANY)
        if self.crossed == NO_NODE and sum > limit:
            self.crossed = at
        return sum

    def count(
        mut self, document: Document, set: Int, start: Int, limit: Int
    ) -> Int:
        """Count the `@defer` of a selection set, with its spreads inlined.

        Args:
            document: The document.
            set: The selection set.
            start: The count so far.
            limit: The limit; `_MANY` notes nothing.

        Returns:
            `start` and the count of the set.
        """
        var total = start
        var selection = document.child(set, Role.SELECTION)
        while selection != NO_NODE:
            var kind = document.kind(selection)
            var directive = _defer(document, selection)
            var twice = directive != NO_NODE and (
                _if_kind(document, directive) == Kind.VARIABLE
            )
            if kind == Kind.FRAGMENT_SPREAD:
                var inside = self._fragment_count(document, selection)
                if twice:
                    total = self._add(total, inside * 2 + 1, directive, limit)
                else:
                    if directive != NO_NODE:
                        total = self._add(total, 1, directive, limit)
                    total = self._add(total, inside, selection, limit)
            else:
                var inner = document.child(selection, Role.SELECTION_SET)
                if kind == Kind.INLINE_FRAGMENT and twice:
                    var inside = self.count(document, inner, 0, _MANY)
                    total = self._add(total, inside * 2 + 1, directive, limit)
                else:
                    if kind == Kind.INLINE_FRAGMENT and directive != NO_NODE:
                        total = self._add(total, 1, directive, limit)
                    if inner != NO_NODE:
                        total = self.count(document, inner, total, limit)
            selection = document.next_with_role(selection)
        return total

    def _fragment_count(mut self, document: Document, spread: Int) -> Int:
        """Return how many `@defer` a fragment brings. A fragment that is
        not defined, or that spreads itself, brings none."""
        var index = self._fragment(document, spread)
        if index < 0:
            return 0
        if self.counts[index] < 0:
            self.counts[index] = 0
            self.counts[index] = self.count(
                document, self.bodies[index], 0, _MANY
            )
        return self.counts[index]


def defer_errors(
    document: Document,
    mutation_type: String,
    subscription_type: String,
    max_defers: Int = DEFAULT_MAX_DEFERS,
) -> List[GraphQLError]:
    """Check the `@defer` directives of a document.

    Args:
        document: The parsed operation document.
        mutation_type: The root mutation type, or empty.
        subscription_type: The root subscription type, or empty.
        max_defers: How many `@defer` an operation can have.

    Returns:
        The errors, in the order of the rules.
    """
    var rules = _DeferRules(document)
    var operations = List[Int]()
    # A document always has a definition.
    for node in document.definitions():  # pragma: no branch
        if document.kind(node) == Kind.OPERATION_DEFINITION:
            operations.append(node)
    for node in operations:
        var kind = document.operation(node)
        var type = String()
        var word = String("mutation")
        if kind == OperationType.MUTATION:
            type = mutation_type
        elif kind == OperationType.SUBSCRIPTION:
            type = subscription_type
            word = "subscription"
        if type:
            var visited = List[Int]()
            rules.on_root_field(
                document,
                document.child(node, Role.SELECTION_SET),
                word + ' type "' + type + '"',
                visited,
            )
    for node in operations:
        if document.operation(node) == OperationType.SUBSCRIPTION:
            rules.in_subscription(
                document, document.child(node, Role.SELECTION_SET), True
            )
    rules.label(document)
    for node in operations:
        rules.crossed = NO_NODE
        _ = rules.count(
            document, document.child(node, Role.SELECTION_SET), 0, max_defers
        )
        if rules.crossed != NO_NODE:
            rules.errors.append(
                _error(
                    document,
                    "Defer limit exceeded.",
                    "MAX_DEFERS_EXCEEDED",
                    [rules.crossed],
                )
            )
    return rules.errors.copy()
