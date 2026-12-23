# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The root fields of a mutation, once each and in order.

Port of Hive Router `0.6.2`
`src/query_planner/ast/normalization/mutation_fields.rs`.

A mutation runs each response key once, however many times the operation
selects it. The planner plans a mutation field for each root selection. So
this pass first splits a root fragment into a fragment for each field. Then it
puts the selections of one response key together, where GraphQL runs the field.
`_layout` decides where each key runs, and `_build` writes the fragments.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.store import Store

comptime _MAX_CONDITIONS = 1024
"""How many conditions the conditional copies of the mutation fields of one
operation can hold. Each earlier selection that must be off can split a copy
again, and with independent variables the copies multiply."""

comptime _MAX_COPIED_SELECTIONS = 10_000
"""How many selections the conditional copies of the mutation fields of one
operation can hold, with everything under each copied field."""


@fieldwise_init
struct _Literal(Equatable, ImplicitlyCopyable, Movable):
    """A variable and the value that a `@skip` or `@include` needs."""

    var variable: Int
    """The variable, as a symbol."""
    var on: Bool
    """The value."""

    def negated(self) -> _Literal:
        """Return the literal for the other value."""
        return _Literal(self.variable, not self.on)


@fieldwise_init
struct _Placed(Copyable, Movable):
    """The selections that go to one spot. With `is_branch`, they are copies
    under `conditions`, because one selection can be in more than one branch.
    Otherwise they move there, and they go nowhere else."""

    var is_branch: Bool
    """Whether the selections are copies under conditions."""
    var conditions: List[_Literal]
    """The conditions of a branch."""
    var selections: List[Int]
    """The positions of the root selections."""


struct _Layout(Movable):
    """For each spot, what goes there."""

    var at_spot: List[List[_Placed]]
    """What goes at each spot."""
    var placed: List[Bool]
    """Which selections go only where `at_spot` says."""

    def __init__(out self, length: Int):
        """Start a layout in which nothing moves."""
        self.at_spot = List[List[_Placed]](capacity=length)
        self.placed = List[Bool](capacity=length)
        for _ in range(length):  # pragma: no branch
            # A key is there more than once.
            self.at_spot.append(List[_Placed]())
            self.placed.append(False)


def order_root_fields(mut store: Store, set: Int, root_type: Int) raises:
    """Put the root selections of a mutation in the order in which GraphQL
    runs them, as upstream `order_root_fields`.

    Args:
        store: The store with the selections.
        set: The root selection set. It changes in place.
        root_type: The mutation type, as a symbol.

    Raises:
        Error: When a field is selected under too many different conditions
            to know where it runs.
    """
    var items = List[Int]()
    for item in store.children(set):
        for piece in _split_per_field(store, item):
            # A selection whose conditions contradict each other never runs,
            # and it has no spot to take.
            var literals = _conditions(store, piece)
            if not _contradicts(literals, literals):
                items.append(piece)
    var positions = Dict[Int, List[Int]]()
    for index in range(len(items)):
        positions.setdefault(_response_key(store, items[index]), []).append(
            index
        )
    if len(positions) == len(items):
        # Nearly always, every key is there once.
        store.set_children(set, items)
        return
    var layout = _layout(store, items, positions)
    store.set_children(set, _build(store, items, layout, root_type))


def _split_per_field(mut store: Store, item: Int) -> List[Int]:
    """Split a root fragment into a fragment for each field, each with the
    same condition, as upstream `split_root_fragment_per_field`."""
    if store.items[item].kind == ItemKind.FIELD:
        return [item]
    var children = store.children(item)
    if len(children) == 1 and store.items[children[0]].kind == ItemKind.FIELD:
        return [item]
    var out = List[Int]()
    for child in children:
        for piece in _split_per_field(store, child):
            var fragment = store.add_item(
                ItemKind.FRAGMENT, store.items[item].name
            )
            store.items[fragment].directives = store.items[item].directives
            store.items[fragment].skip = store.items[item].skip
            store.items[fragment].include = store.items[item].include
            store.set_children(fragment, [piece])
            out.append(fragment)
    return out^


def _response_key(store: Store, item: Int) -> Int:
    """Return the response key of a root selection, through the fragments
    around its field."""
    var current = item
    while store.items[current].kind == ItemKind.FRAGMENT:
        current = store.items[current].first
    return store.response_key(current)


def _conditions(store: Store, item: Int) -> List[_Literal]:
    """Return what must hold for a root selection to be on."""
    var out = List[_Literal]()
    if store.items[item].kind == ItemKind.FRAGMENT:
        out = _conditions(store, store.items[item].first)
    var include = _Literal(store.items[item].include, True)
    if include.variable != NONE and include not in out:
        out.append(include)
    var skip = _Literal(store.items[item].skip, False)
    if skip.variable != NONE and skip not in out:
        out.append(skip)
    return out^


def _contradicts(branch: List[_Literal], conditions: List[_Literal]) -> Bool:
    """Return True if a branch turns off a selection that needs the
    conditions."""
    for literal in conditions:
        if literal.negated() in branch:
            return True
    return False


def _selection_count(store: Store, item: Int) -> Int:
    """Return how many selections an item is, with everything under it."""
    var count = 1
    for child in store.children(item):
        count += _selection_count(store, child)
    return count


def _first_on_branches(
    before: List[List[_Literal]], own: List[_Literal], budget: Int
) -> Optional[List[List[_Literal]]]:
    """Return the ways in which a selection that needs `own` is the first one
    that is on, as upstream `first_on_branches`.

    No two ways can hold at the same time, so the field runs once. A way that
    already turns off an earlier selection does not change. Otherwise the way
    splits: the first other condition of that selection is off, or it is on
    and the second one is off, and so on.

    Returns:
        The ways, or nothing when a split makes them hold more than `budget`
        conditions. The caller counts the conditions of all the ways.
    """
    var branches: List[List[_Literal]] = [own.copy()]
    for earlier in before:
        var next = List[List[_Literal]]()
        var size = 0
        for branch in branches:
            if _contradicts(branch, earlier):
                size += len(branch)
                next.append(branch.copy())
                continue
            var prefix = branch.copy()
            for literal in earlier:  # pragma: no branch
                # A selection with no condition is the last one.
                if literal in prefix:
                    continue
                size += len(prefix) + 1
                if size > budget:
                    return None
                var split = prefix.copy()
                split.append(literal.negated())
                next.append(split^)
                prefix.append(literal)
        branches = next^
    return branches^


def _too_many(store: Store, key: Int) -> Error:
    """Return upstream `TooManyConditionalSelections`."""
    return Error(
        "Mutation field '"
        + store.name(key)
        + "' is selected under too many different @skip/@include conditions"
        " to know where it runs."
    )


def _layout(
    store: Store, items: List[Int], positions: Dict[Int, List[Int]]
) raises -> _Layout:
    """Return where the selections of each response key go, as upstream
    `layout`.

    A key runs at the spot of its first selection that is on. When only
    selections of the same key are between them, or the first one is always
    on, that spot is always the same one. Then they go there together.
    Otherwise the spot depends on the variables: in
    `create @include(if: $b) count create`, `create` runs before `count` with
    `$b`, and after it without. So the field goes to each spot where it can be
    first, under the condition that a selection there is on and every
    selection before it is off.
    """
    var layout = _Layout(len(items))
    var conditions_left = _MAX_CONDITIONS
    var selections_left = _MAX_COPIED_SELECTIONS
    for entry in positions.items():  # pragma: no branch
        # A key is there more than once.
        ref found = entry.value
        if len(found) == 1:
            continue
        var needs = List[List[_Literal]](capacity=len(found))
        var spots = List[Int](capacity=len(found))
        var spot = found[0]
        var one_spot = False
        var all_first = True
        for position in range(len(found)):  # pragma: no branch
            # There are at least two.
            var index = found[position]
            layout.placed[index] = True
            needs.append(_conditions(store, items[index]))
            if position > 0 and found[position - 1] != index - 1:
                spot = index
            spots.append(spot)
            if spot != found[0]:
                all_first = False
            elif len(needs[position]) == 0:
                one_spot = True
        if all_first or one_spot:
            layout.at_spot[found[0]].append(
                _Placed(False, List[_Literal](), found.copy())
            )
            continue
        for position in range(len(found)):  # pragma: no branch
            # There are at least two.
            var branches = _first_on_branches(
                List(needs[:position]), needs[position], conditions_left
            )
            if not branches:
                raise _too_many(store, entry.key)
            for branch in branches.value():
                # The later selections that this branch does not turn off
                # merge into it.
                var merged = List[Int]()
                var copied = 0
                for later in range(position, len(found)):  # pragma: no branch
                    # `position` is in the range.
                    if not _contradicts(branch, needs[later]):
                        merged.append(later)
                        copied += _selection_count(store, items[found[later]])
                conditions_left -= len(branch)
                selections_left -= copied
                if conditions_left < 0 or selections_left < 0:
                    raise _too_many(store, entry.key)
                # A condition that every copied selection needs is on the
                # selections already.
                var wrapper = List[_Literal]()
                for literal in branch:  # pragma: no branch
                    # The first selection has a condition, so each branch has
                    # one.
                    var known = True
                    for later in merged:  # pragma: no branch
                        # A branch never turns off its own selection.
                        if literal not in needs[later]:
                            known = False
                    if not known:
                        wrapper.append(literal)
                var selections = List[Int]()
                for later in merged:  # pragma: no branch
                    # A branch never turns off its own selection.
                    selections.append(found[later])
                layout.at_spot[spots[position]].append(
                    _Placed(True, wrapper^, selections^)
                )
            # A selection that is always on is first whenever the ones
            # before it are off.
            if len(needs[position]) == 0:
                break
    return layout^


def _build(
    mut store: Store, items: List[Int], layout: _Layout, root_type: Int
) -> List[Int]:
    """Return the root selections as `layout` says."""
    var out = List[Int]()
    for index in range(len(items)):  # pragma: no branch
        # A key is there more than once.
        if not layout.placed[index]:
            out.append(items[index])
        for placed in layout.at_spot[index]:
            var fragment = store.add_item(ItemKind.FRAGMENT, root_type)
            for selection in placed.selections:  # pragma: no branch
                # A place is for at least one selection.
                # A copy, because another branch can hold the selection too.
                var item = items[selection]
                if placed.is_branch:
                    item = store.copy_item(item)
                store.items[item].next = NONE
                store.append(fragment, item)
            for condition in reversed(placed.conditions):
                var wrapper = store.add_item(ItemKind.FRAGMENT, root_type)
                if condition.on:
                    store.items[wrapper].include = condition.variable
                else:
                    store.items[wrapper].skip = condition.variable
                store.append(wrapper, fragment)
                fragment = wrapper
            out.append(fragment)
    return out^
