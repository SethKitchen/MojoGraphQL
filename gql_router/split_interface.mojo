# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The fields of an interface without a key, asked for on each of its objects.

Port of Hive Router `0.6.2` `split_interface_fields` and its helpers of
`src/query_planner/planner/mod.rs`.

`products { dimensions { weight } }` on `Product` becomes
`products { ... on Book { dimensions { weight } } ... on Magazine
{ dimensions { weight } } }`. The objects have keys, so the walk can go to
another subgraph through them.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.federation_spec import OperationKind
from gql_router.store import Store
from gql_router.supergraph_state import DefinitionKind, SupergraphState


def split_interface_fields(
    mut store: Store,
    supergraph: SupergraphState,
    kind: OperationKind,
    selection_set: Int,
    stuck_type: Int,
    stuck_field: Int,
) raises -> Int:
    """Return a copy of a root selection set with one interface field split, as
    upstream `split_interface_fields`.

    The field is the stuck field, or the nearest field above it that is on an
    interface without a key.

    Args:
        store: The store.
        supergraph: The supergraph.
        kind: The operation kind.
        selection_set: The root selection set.
        stuck_type: The type that the walk was at, as a symbol.
        stuck_field: The field that the walk found no path to, as a symbol.

    Returns:
        The new set, or `NONE` when there is no such field left.

    Raises:
        Error: When the supergraph has no root type for the operation.
    """
    var copy = store.copy_set(selection_set)
    if _split_in(
        store,
        supergraph,
        supergraph.root_type_name(kind),
        copy,
        stuck_type,
        stuck_field,
    ):
        return copy
    return NONE


def _split_in(
    mut store: Store,
    supergraph: SupergraphState,
    type_name: Int,
    set: Int,
    stuck_type: Int,
    stuck_field: Int,
) -> Bool:
    """Split the fields of one set, as upstream `split_in`."""
    var implementations = _keyless_implementations(store, supergraph, type_name)
    var changed = False
    var items = List[Int]()
    for item in store.children(set):
        var name = store.items[item].name
        if store.items[item].kind == ItemKind.FRAGMENT:
            changed = (
                _split_in(
                    store, supergraph, name, item, stuck_type, stuck_field
                )
                or changed
            )
            items.append(item)
            continue
        # Only the nearest field above the stuck one is split. The next try
        # splits the one above it when that was not enough.
        var field_type = supergraph.field_return_type_name(
            store, type_name, name
        )
        if field_type != NONE and _split_in(
            store, supergraph, field_type, item, stuck_type, stuck_field
        ):
            changed = True
        elif (
            len(implementations) > 0
            and store.name(name) != "__typename"
            and _selects(
                store, supergraph, type_name, item, stuck_type, stuck_field
            )
        ):
            changed = True
            for implementation in implementations:
                var fragment = store.add_item(ItemKind.FRAGMENT, implementation)
                store.append(fragment, store.copy_item(item))
                items.append(fragment)
            continue
        items.append(item)
    if changed:
        store.set_children(set, items)
    return changed


def _keyless_implementations(
    store: Store, supergraph: SupergraphState, type_name: Int
) -> List[Int]:
    """Return the objects of an interface that has no key and is nowhere an
    interface object, sorted by name. Another type has none: it has entity
    calls of its own."""
    var out = List[Int]()
    var index = supergraph.definition(type_name)
    if index == NONE:
        return out^
    ref definition = supergraph.definitions[index]
    if definition.kind != DefinitionKind.INTERFACE:
        return out^
    for join_type in definition.join_types:
        if join_type.key or join_type.is_interface_object:
            return out^
    out = supergraph.possible_types(type_name)
    for index in range(1, len(out)):
        var at = index
        while at > 0 and store.less(out[at], out[at - 1]):
            out.swap_elements(at, at - 1)
            at -= 1
    return out^


def _selects(
    store: Store,
    supergraph: SupergraphState,
    type_name: Int,
    item: Int,
    stuck_type: Int,
    stuck_field: Int,
) -> Bool:
    """Return True if an item is the stuck field, or has it somewhere below, as
    upstream `selects`. The field must be on the type that the walk was at, or
    on a type that shares objects with it."""
    var found = store.items[item]
    var below = found.name
    if found.kind == ItemKind.FIELD:
        if found.name == stuck_field and _same_object(
            supergraph, type_name, stuck_type
        ):
            return True
        below = supergraph.field_return_type_name(store, type_name, found.name)
        if below == NONE:
            return False
    for child in store.children(item):
        if _selects(store, supergraph, below, child, stuck_type, stuck_field):
            return True
    return False


def _same_object(supergraph: SupergraphState, a: Int, b: Int) -> Bool:
    """Return True if objects of one type can be objects of another one."""
    return (
        a == b
        or b in supergraph.possible_types(a)
        or a in supergraph.possible_types(b)
    )
