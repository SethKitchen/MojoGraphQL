# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""When a fetch runs, from the `@include` and `@skip` on its fields.

Port of Hive Router `0.6.2`
`src/query_planner/planner/plan_nodes/conditions.rs`.

A `ConditionGroup` is an AND of variables. A list of groups is an OR. The
planner gives a fetch the groups that make it useful, and the executor does
not send a fetch when no group holds.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.store import Store


struct ConditionGroup(Copyable, Equatable, Movable):
    """Variables that all have to say yes, as upstream `ConditionGroup`:
    each `include_if` is `true` and no `skip_if` is. An empty group always
    holds."""

    var include_if: List[Int]
    """The variables that must be true, as symbols, sorted by name."""
    var skip_if: List[Int]
    """The variables that must not be true, as symbols, sorted by name."""

    def __init__(out self):
        """Make the group that always holds."""
        self.include_if = List[Int]()
        self.skip_if = List[Int]()

    def add(mut self, store: Store, skip: Int, include: Int) -> Bool:
        """Add the conditions of a fragment, a field or a path segment.

        Args:
            store: The store with the names.
            skip: The variable of `@skip`, or `NONE`.
            include: The variable of `@include`, or `NONE`.

        Returns:
            False when a variable would have to be both true and false.
        """
        if include != NONE:
            _insert(store, self.include_if, include)
        if skip != NONE:
            _insert(store, self.skip_if, skip)
        for name in self.include_if:
            if name in self.skip_if:
                return False
        return True

    def is_empty(self) -> Bool:
        """Return True if the group always holds.

        Returns:
            Whether there is no variable.
        """
        return len(self.include_if) == 0 and len(self.skip_if) == 0

    def size(self) -> Int:
        """Return the number of variables.

        Returns:
            The number.
        """
        return len(self.include_if) + len(self.skip_if)

    def covers(self, other: Self) -> Bool:
        """Return True if the group holds whenever another one does.

        Args:
            other: The other group.

        Returns:
            Whether the other group asks for each variable of this one.
        """
        for name in self.include_if:
            if name not in other.include_if:
                return False
        for name in self.skip_if:
            if name not in other.skip_if:
                return False
        return True

    def text(self, store: Store) -> String:
        """Return the group as upstream `Display`.

        Args:
            store: The store with the names.

        Returns:
            Text such as `$a && !$b`.
        """
        var out = String()
        for name in self.include_if:
            if out.byte_length() > 0:
                out += " && "
            out += "$"
            out += store.name(name)
        for name in self.skip_if:
            if out.byte_length() > 0:
                out += " && "
            out += "!$"
            out += store.name(name)
        return out^


def _insert(store: Store, mut names: List[Int], name: Int):
    """Add a name to a list sorted by name, once."""
    var at = 0
    while at < len(names) and names[at] != name:
        if store.name(names[at]) > store.name(name):
            names.insert(at, name)
            return
        at += 1
    if at == len(names):
        names.append(name)


def _compare_names(store: Store, a: List[Int], b: List[Int]) -> Int:
    """Compare two lists as Rust compares `Vec<String>`."""
    for index in range(min(len(a), len(b))):
        if a[index] != b[index]:
            return -1 if store.name(a[index]) < store.name(b[index]) else 1
    return len(a) - len(b)


def _is_before(store: Store, a: ConditionGroup, b: ConditionGroup) -> Bool:
    """Return True if a group sorts before another one."""
    var order = _compare_names(store, a.include_if, b.include_if)
    if order != 0:
        return order < 0
    return _compare_names(store, a.skip_if, b.skip_if) < 0


def _asked_for_when(
    store: Store,
    set: Int,
    around: ConditionGroup,
    mut out: List[ConditionGroup],
) -> Bool:
    """Add the groups that ask for an item of a set. Return True when an
    item has no condition of its own, so the set is always asked for."""
    var item = store.items[set].first
    while item != NONE:
        ref found = store.items[item]
        var group = around.copy()
        # `@include(if: $a) @skip(if: $a)` is never asked for.
        if group.add(store, found.skip, found.include):
            if found.kind == ItemKind.FRAGMENT:
                if _asked_for_when(store, item, group, out):
                    return True
            elif group.is_empty():
                return True
            else:
                out.append(group^)
        item = found.next
    return False


def any_of(
    store: Store, var groups: List[ConditionGroup]
) -> List[ConditionGroup]:
    """Leave out each group that a smaller one covers, and sort the rest:
    `$a || ($a && $b)` is `$a`.

    Args:
        store: The store with the names.
        groups: The groups, none of them empty.

    Returns:
        The groups that stay.
    """
    var kept = List[ConditionGroup]()
    var size = 1
    var left = len(groups)
    while left > 0:
        for group in groups:  # pragma: no branch
            # There is a group that is left.
            if group.size() != size:
                continue
            left -= 1
            var is_covered = False
            for smaller in kept:
                if smaller.covers(group):
                    is_covered = True
                    break
            if not is_covered:
                kept.append(group.copy())
        size += 1
    for index in range(1, len(kept)):
        var at = index
        while at > 0 and _is_before(store, kept[at], kept[at - 1]):
            kept.swap_elements(at, at - 1)
            at -= 1
    return kept^


def run_if(
    store: Store, around: ConditionGroup, sets: List[Int]
) -> Optional[List[ConditionGroup]]:
    """Return when a group holds and a field of some sets is asked for.

    Args:
        store: The store with the selections.
        around: The conditions around the sets.
        sets: The sets.

    Returns:
        The groups, one of which has to hold. The list is empty when the
        sets are never asked for. There is no list when they always are.
    """
    var groups = List[ConditionGroup]()
    for set in sets:
        if _asked_for_when(store, set, ConditionGroup(), groups):
            if around.is_empty():
                return None
            return Optional[List[ConditionGroup]]([around.copy()])
    var out = List[ConditionGroup]()
    for group in groups:
        var joined = around.copy()
        var can_hold = True
        for name in group.include_if:
            can_hold = joined.add(store, NONE, name) and can_hold
        for name in group.skip_if:
            can_hold = joined.add(store, name, NONE) and can_hold
        if can_hold:
            out.append(joined^)
    return any_of(store, out^)


def display_run_if(store: Store, groups: List[ConditionGroup]) -> String:
    """Return `$a || ($b && !$c)`, as upstream `display_run_if`.

    Args:
        store: The store with the names.
        groups: The groups, at least one.

    Returns:
        The text.
    """
    var out = String()
    for group in groups:  # pragma: no branch
        # There is at least one group.
        if out.byte_length() > 0:
            out += " || "
        if len(groups) > 1 and group.size() > 1:
            out += "("
            out += group.text(store)
            out += ")"
        else:
            out += group.text(store)
    return out^


struct RunsWhen(Copyable, Equatable, Movable):
    """When a fetch runs, from the `@include` and `@skip` around it and on its
    fields, as upstream `RunsWhen`."""

    var is_never: Bool
    """Whether the fetch never runs."""
    var groups: List[ConditionGroup]
    """The fetch runs when one of these holds. When the list is empty, the
    fetch always runs, or never."""

    def __init__(out self, groups: Optional[List[ConditionGroup]]):
        """Read the answer of `run_if`.

        Args:
            groups: `None` for always, and an empty list for never.
        """
        self.is_never = False
        self.groups = List[ConditionGroup]()
        if groups:
            self.groups = groups.value().copy()
            self.is_never = len(self.groups) == 0

    def implies(self, other: Self) -> Bool:
        """Return True if another fetch runs each time this one does.

        Args:
            other: When the other fetch runs.

        Returns:
            Whether each group of this one is covered by a group of the other.
        """
        if self.is_never:
            return True
        if other.is_never:
            return False
        if len(other.groups) == 0:
            return True
        # A fetch that always runs has no group to cover.
        if len(self.groups) == 0:
            return False
        for group in self.groups:  # pragma: no branch
            # This one has a group.
            var is_covered = False
            for holds in other.groups:  # pragma: no branch
                # The other one has a group.
                if holds.covers(group):
                    is_covered = True
                    break
            if not is_covered:
                return False
        return True
