# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The limit on the selections of a document during normalization.

Ported from `v2/pkg/astnormalization/limits.go` of graphql-go-tools v2
v2.38.0. Each spread of a fragment copies the selections of the fragment, so
a small document can become very large. The limit stops the normalization
of such a document.

Differences from upstream:

- An error raises `Error` with the message of the upstream external error.
  The extension code `NORMALIZATION_LIMIT_EXCEEDED` and the status code 400
  of upstream are not in it.
"""

from gql_language.ast import Document


@fieldwise_init
struct Limits(Copyable, Equatable, ImplicitlyCopyable, Movable):
    """The limits of a normalization: upstream `Limits`."""

    var max_selections: Int
    """The most selections that a document can have: the fields, the
    fragment spreads and the inline fragments of the source, the copies and
    the placeholders. A selection that a stage removes still counts. 0 sets
    no limit."""

    def __init__(out self):
        """Make limits that limit nothing."""
        self.max_selections = 0


struct SelectionBudget(Movable):
    """Counts the selections of a document as it grows.

    The nodes of a `Document` are never removed from its list, so each check
    reads only the nodes that are new since the last check.
    """

    var limits: Limits
    """The limits."""
    var selections: Int
    """The selections counted so far."""
    var next: Int
    """The first node that is not counted yet."""

    def __init__(out self, limits: Limits):
        """Start a count.

        Args:
            limits: The limits.
        """
        self.limits = limits
        self.selections = 0
        self.next = 0

    def check(mut self, document: Document) raises:
        """Count the new selections, and refuse a document with too many:
        `checkSelections`.

        Args:
            document: The operation document.

        Raises:
            Error: `normalization limit "max_selections" of <limit>
                exceeded`.
        """
        if self.limits.max_selections <= 0:
            return
        while self.next < len(document.nodes):
            if document.kind(self.next).is_selection():
                self.selections += 1
            self.next += 1
        if self.selections > self.limits.max_selections:
            raise Error(
                'normalization limit "max_selections" of ',
                self.limits.max_selections,
                " exceeded",
            )
