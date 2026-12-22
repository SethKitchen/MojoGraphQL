# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The `__typename` that the projection of a response needs.

Port of Hive Router `0.3.13` `src/query_planner/planner/plan_nodes/typename.rs`.

The projection reads `__typename` to know the type of an object. When an
operation asks for one object more than once, `__typename` can be in a copy
that an `@include` or a `@skip` turns off. The object then arrives with no
type, and its fields are lost. `add_typename_for_projection` puts `__typename`
in the copies that are always there.

The functions change the selection set in place, so give them a copy.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.store import Store
from gql_router.supergraph_state import DefinitionKind, SupergraphState


@fieldwise_init
struct _Occurrence(ImplicitlyCopyable, Movable):
    """One copy of an object: a field with selections, or a fragment."""

    var item: Int
    """The item with the selections."""
    var type_name: Int
    """The type of the object, or `NONE` when it is not known."""
    var always: Bool
    """Whether the copy is there each time its object is."""


def add_typename_for_projection(
    mut store: Store, set: Int, type_name: Int, state: SupergraphState
) raises:
    """Add `__typename` to the objects below a set, as upstream
    `add_typename_for_projection`. The set itself gets none.

    Args:
        store: The store.
        set: The selections of a root fetch.
        type_name: The root type, as a symbol.
        state: The supergraph.

    Raises:
        Error: Never; the lookups of `SupergraphState` have the signature.
    """
    _add_typename(store, [_Occurrence(set, type_name, True)], state)


def add_typename_for_projection_to_entities(
    mut store: Store, set: Int, state: SupergraphState
) raises:
    """Add `__typename` below each `... on Type` of an `_entities` field, as
    upstream `add_typename_for_projection_to_entities`.

    Args:
        store: The store.
        set: The selections of `_entities`: one fragment for each type.
        state: The supergraph.

    Raises:
        Error: Never; the lookups of `SupergraphState` have the signature.
    """
    for fragment in store.children(set):  # pragma: no branch
        # An entity call selects on at least one type.
        _add_typename(
            store,
            [_Occurrence(fragment, store.items[fragment].name, True)],
            state,
        )


def _add_typename(
    mut store: Store, objects: List[_Occurrence], state: SupergraphState
) raises:
    """Add `__typename` below the copies of one object, as upstream
    `add_typename`."""
    var fields = List[_Occurrence]()
    for object in objects:  # pragma: no branch
        # There is at least one copy.
        _collect(store, object, state, fields)
    # The copies of one object have the same response key. Fragments add no
    # key, because the projection merges what is below them.
    var done = List[Bool](length=len(fields), fill=False)
    for index in range(len(fields)):
        if done[index]:
            continue
        var key = store.response_key(fields[index].item)
        var copies: List[_Occurrence] = [fields[index]]
        for at in range(index + 1, len(fields)):
            if not done[at] and store.response_key(fields[at].item) == key:
                done[at] = True
                copies.append(fields[at])
        if len(copies) == 1:
            # A lone copy already has the `__typename` that is asked for.
            copies[0].always = True
        else:
            _share_typename(store, copies, state)
        _add_typename(store, copies, state)


def _share_typename(
    mut store: Store, copies: List[_Occurrence], state: SupergraphState
):
    """Put `__typename` in the copies that are always there when only a
    conditional copy has it. When no copy is always there, each one gets
    it."""
    var asked = False
    var any_always = False
    for copy in copies:  # pragma: no branch
        # There are at least two copies.
        any_always = any_always or copy.always
        if _is_abstract(state, copy.type_name) and _has_typename(
            store, copy.item
        ):
            if copy.always:
                return
            asked = True
    if not asked:
        return
    for copy in copies:  # pragma: no branch
        # There are at least two copies.
        if any_always and not copy.always:
            continue
        if not _has_typename(store, copy.item):
            store.prepend(
                copy.item,
                store.add_item(ItemKind.FIELD, store.sym("__typename")),
            )


def _collect(
    store: Store,
    object: _Occurrence,
    state: SupergraphState,
    mut fields: List[_Occurrence],
) raises:
    """Append the fields with selections of one copy, through its inline
    fragments, as upstream `collect`."""
    var item = store.items[object.item].first
    while item != NONE:
        ref found = store.items[item]
        var always = (
            object.always and found.include == NONE and (found.skip == NONE)
        )
        if found.kind == ItemKind.FRAGMENT:
            _collect(
                store, _Occurrence(item, found.name, always), state, fields
            )
        elif found.first != NONE:
            fields.append(
                _Occurrence(
                    item,
                    _output_type(state, object.type_name, found.name),
                    always,
                )
            )
        item = found.next


def _output_type(
    state: SupergraphState, type_name: Int, field: Int
) raises -> Int:
    """Return the named type of a field, or `NONE` when it is not known."""
    if type_name == NONE:
        return NONE
    var definition = state.definition(type_name)
    if (
        definition == NONE
        or not state.definitions[definition].is_composite_type()
    ):
        return NONE
    var index = state.field(type_name, field)
    if index == NONE:
        return NONE
    return state.definitions[definition].fields[index].field_type.name


def _is_abstract(state: SupergraphState, type_name: Int) -> Bool:
    """Return True for an interface, a union and a type that is not known.
    A `__typename` too many is better than a lost field."""
    if type_name == NONE:
        return True
    var definition = state.definition(type_name)
    if definition == NONE:
        return False
    var kind = state.definitions[definition].kind
    return kind == DefinitionKind.INTERFACE or kind == DefinitionKind.UNION


def _has_typename(store: Store, set: Int) -> Bool:
    """Return True if a set has a plain `__typename` with no condition."""
    var item = store.items[set].first
    while item != NONE:
        ref found = store.items[item]
        if (
            found.kind == ItemKind.FIELD
            and found.alias == NONE
            and found.include == NONE
            and found.skip == NONE
            and store.name(found.name) == "__typename"
        ):
            return True
        item = found.next
    return False
