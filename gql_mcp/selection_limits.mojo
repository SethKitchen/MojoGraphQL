# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""How far the server follows the selections of an operation.

Port of Apollo MCP Server 2.4.0 (4f4e239)
`crates/apollo-mcp-server/src/schema_tree_shake.rs`, `SelectionLimits` and
`SelectionLimitError`. The tree shaker and the output schema walker count
the levels and the fragments that they follow. An operation over a limit
does not become a tool.

Differences from upstream: none known.
"""

comptime MAX_SELECTION_DEPTH = 200
"""The deepest nesting of fields and fragments that is followed."""

comptime MAX_FRAGMENTS_FOLLOWED = 10_000
"""The most fragments that are followed. A fragment counts again each time
it is reached."""


struct SelectionLimitError(Equatable, ImplicitlyCopyable, Writable):
    """Which limit the selections of an operation are over."""

    var value: UInt8
    """The error's number."""

    comptime TOO_DEEP = SelectionLimitError(0)
    """The fields and the fragments nest too deep."""
    comptime TOO_LARGE = SelectionLimitError(1)
    """Too many fragments are followed."""
    comptime FRAGMENT_CYCLE = SelectionLimitError(2)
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
        if self == Self.TOO_DEEP:
            writer.write(
                "fields and fragments nest more than ",
                MAX_SELECTION_DEPTH,
                " levels deep",
            )
        elif self == Self.TOO_LARGE:
            writer.write(
                "fragments are followed more than ",
                MAX_FRAGMENTS_FOLLOWED,
                " times",
            )
        else:
            writer.write("fragments form a cycle")


struct SelectionLimits(Copyable, Movable):
    """The levels and the fragments that a walk has followed."""

    var depth: Int
    """The levels that are open."""
    var fragments_followed: Int
    """The fragments followed so far."""
    var error: Optional[SelectionLimitError]
    """The first limit that the operation went over. The walk follows
    nothing after that."""

    def __init__(out self):
        """Start with nothing followed."""
        self.depth = 0
        self.fragments_followed = 0
        self.error = None

    def enter(mut self) -> Bool:
        """Go one level down. Call `leave` after a True result.

        Returns:
            False when the operation is over a limit.
        """
        if self.error:
            return False
        if self.depth >= MAX_SELECTION_DEPTH:
            self.error = SelectionLimitError.TOO_DEEP
            return False
        self.depth += 1
        return True

    def leave(mut self):
        """Go one level up."""
        self.depth -= 1

    def follow_fragment(mut self) -> Bool:
        """Count a fragment that the walk is about to follow.

        Returns:
            False when the operation is over a limit.
        """
        if self.error:
            return False
        self.fragments_followed += 1
        if self.fragments_followed > MAX_FRAGMENTS_FOLLOWED:
            self.error = SelectionLimitError.TOO_LARGE
            return False
        return True

    def check(self) raises SelectionLimitError:
        """Report the limit that the operation went over, as upstream
        `result`.

        Raises:
            SelectionLimitError: The first limit that was passed.
        """
        if self.error:
            raise self.error.value()
