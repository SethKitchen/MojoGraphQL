# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Find the fields that an operation marks `@private`.

Port of Apollo MCP Server 2.4.0 (4f4e239)
`crates/apollo-mcp-server/src/operations/private_fields.rs`,
`collect_private_fields` and `PrivateFieldsError`.

An operation that uses `@private` has limits on its nesting and on its
size, and its fragments must not form a cycle. An operation that does not
use `@private` never has these limits.

Differences from upstream:

- `selects_private_fields` returns only whether the operation selects a
  private field. The upstream returns the tree of the private fields, which
  its response filter reads. The filter is not ported (phase 2).
"""

from gql_language.ast import Document, Kind, NO_NODE, Role

comptime MAX_DEPTH = 200
"""The deepest nesting of fields and fragments that is followed."""

comptime MAX_SELECTIONS = 100_000
"""The most selections that are visited. A fragment counts again each time
it is spread."""

comptime LONG_NAME_BYTES = 256
"""The length at which a name starts to count as more selections."""

comptime MANY_DIRECTIVES = 16
"""The number of directives at which a field starts to count as more
selections."""


struct PrivateFieldsError(Equatable, ImplicitlyCopyable, Writable):
    """Why `@private` cannot be applied to an operation."""

    var value: UInt8
    """The error's number."""

    comptime TOO_DEEP = PrivateFieldsError(0)
    """The fields and the fragments nest too deep."""
    comptime TOO_LARGE = PrivateFieldsError(1)
    """The fragments expand to too many selections."""
    comptime FRAGMENT_CYCLE = PrivateFieldsError(2)
    """A fragment contains itself."""

    def __init__(out self, value: UInt8):
        """Make an error from its number.

        Args:
            value: The number.
        """
        self.value = value

    def is_valid(self) -> Bool:
        """Return whether the error is one of the three errors.

        Returns:
            True for a known error.
        """
        return self.value <= 2

    def write_to(self, mut writer: Some[Writer]):
        """Write the message that upstream `Display` writes.

        Args:
            writer: The writer.
        """
        writer.write("@private is not supported when ")
        if self == Self.TOO_DEEP:
            writer.write(
                "fields and fragments nest more than ",
                MAX_DEPTH,
                " levels deep",
            )
        elif self == Self.TOO_LARGE:
            writer.write(
                "fragments expand to more than ", MAX_SELECTIONS, " selections"
            )
        else:
            writer.write("fragments form a cycle")


def _is_private(document: Document, field: Int) -> Bool:
    """Whether a field has the `@private` directive."""
    var directive = document.child(field, Role.DIRECTIVE)
    while directive != NO_NODE:
        if document.name(directive) == "private":
            return True
        directive = document.next_with_role(directive)
    return False


def _uses_private(document: Document) -> Bool:
    """Whether a field of the document has `@private`, reached or not."""
    var node = 0
    while node < len(document.nodes):
        if document.kind(node) == Kind.FIELD and _is_private(document, node):
            return True
        node += 1
    return False


struct _Collector(Movable):
    """The state of one walk, as upstream `Collector`."""

    var fragments: Dict[String, Int]
    """The fragment definitions by name; the last one of a name wins."""
    var open_fragments: List[String]
    """The fragments on the current path. A spread of one of them is a
    cycle."""
    var selections: Int
    """The selections visited so far."""
    var found: Bool
    """Whether a visited field is private."""

    def __init__(out self, document: Document):
        """Collect the fragments of a document."""
        self.fragments = Dict[String, Int]()
        self.open_fragments = List[String]()
        self.selections = 0
        self.found = False
        var definition = document.first_child(document.root)
        while definition != NO_NODE:
            if document.kind(definition) == Kind.FRAGMENT_DEFINITION:
                self.fragments[String(document.name(definition))] = definition
            definition = document.next_sibling(definition)

    def collect(
        mut self, document: Document, selection_set: Int, depth: Int
    ) raises PrivateFieldsError:
        """Visit a selection set and what it contains."""
        if depth >= MAX_DEPTH:
            raise PrivateFieldsError.TOO_DEEP
        var selection = document.first_child(selection_set)
        while selection != NO_NODE:
            self.selections += _weight(document, selection)
            if self.selections > MAX_SELECTIONS:
                raise PrivateFieldsError.TOO_LARGE
            var kind = document.kind(selection)
            if kind == Kind.FRAGMENT_SPREAD:
                var name = String(document.name(selection))
                if name in self.open_fragments:
                    raise PrivateFieldsError.FRAGMENT_CYCLE
                var fragment = self.fragments.get(name)
                if fragment:
                    self.open_fragments.append(name^)
                    self.collect(
                        document,
                        document.child(fragment.value(), Role.SELECTION_SET),
                        depth + 1,
                    )
                    _ = self.open_fragments.pop()
            elif kind == Kind.FIELD and _is_private(document, selection):
                self.found = True
            else:
                var inner = document.child(selection, Role.SELECTION_SET)
                if inner != NO_NODE:
                    self.collect(document, inner, depth + 1)
            selection = document.next_sibling(selection)


def _weight(document: Document, selection: Int) -> Int:
    """The selections that one selection counts as. Very long names and
    directive lists count extra, so the work stays bounded."""
    var kind = document.kind(selection)
    if kind == Kind.INLINE_FRAGMENT:
        return 1
    var length = document.name(selection).byte_length()
    var directives = 0
    if kind == Kind.FIELD:
        var alias = document.child(selection, Role.ALIAS)
        if alias != NO_NODE:
            length = document.text(alias).byte_length()
        var directive = document.child(selection, Role.DIRECTIVE)
        while directive != NO_NODE:
            directives += 1
            directive = document.next_with_role(directive)
    return 1 + length // LONG_NAME_BYTES + directives // MANY_DIRECTIVES


def selects_private_fields(
    document: Document, selection_set: Int
) raises PrivateFieldsError -> Bool:
    """Return whether an operation selects a field with `@private`, as
    upstream `collect_private_fields(...).has_private_fields()`.

    Args:
        document: The document, with one operation and its fragments.
        selection_set: The `SelectionSet` node of the operation.

    Returns:
        True when the operation or a fragment that it reaches has a private
        field.

    Raises:
        PrivateFieldsError: When the document uses `@private` and the
            operation is over a limit, or its fragments form a cycle.
    """
    if not _uses_private(document):
        return False
    var collector = _Collector(document)
    collector.collect(document, selection_set, 0)
    return collector.found
