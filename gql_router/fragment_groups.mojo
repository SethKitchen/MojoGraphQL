# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Fragments that are planned once for several object types.

Port of Hive Router `0.6.2`
`query_planner/planner/walker/fragment_groups.rs`.

A selection on an interface becomes a fragment for each object type, and
the planner would plan the same fields again below each one. For types that
it plans the same way, the fields that every fragment selects go in one
fragment, which is planned once for all of them. The other fields stay in
the fragments of each type: `... on Book { title }` for `Book` and `Movie`,
`... on Book { author }` and `... on Movie { director }`.

**Differences from upstream.** Upstream finds a fragment of several types by
its address in a copy of the operation. This port finds it by its item in
the planner's `Store`.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.federation_spec import OperationKind
from gql_router.selection_set import items_equal
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState
from gql_router.type_groups import TypeGroups


struct GroupedOperation(Movable):
    """An operation with its fragments split, as the result of upstream
    `group_fragments`."""

    var selection_set: Int
    """The root selection set."""
    var types: Dict[Int, Int]
    """The type set of each fragment that is planned for several types, by
    item, as upstream `FragmentGroups`."""

    def __init__(out self, selection_set: Int):
        """Start with an operation that is not split.

        Args:
            selection_set: The root selection set.
        """
        self.selection_set = selection_set
        self.types = Dict[Int, Int]()


@fieldwise_init
struct _Cluster(Copyable, Movable):
    """Fragments that are planned together, as upstream `Cluster`."""

    var members: List[Int]
    """The fragments, first to last."""
    var shared: List[Int]
    """The fields that all of them select, as items of the first one."""


def group_fragments(
    mut store: Store,
    state: SupergraphState,
    groups: TypeGroups,
    kind: OperationKind,
    selection_set: Int,
) raises -> GroupedOperation:
    """Split the fragments of an operation that are planned together, as
    upstream `group_fragments`.

    Args:
        store: The store with the selections. The new selections are added.
        state: The supergraph.
        groups: The types that the planner plans the same way.
        kind: The operation kind.
        selection_set: The root selection set. It does not change.

    Returns:
        The operation, with the same selection set when nothing is split.

    Raises:
        Error: When the supergraph has no root type for the operation.
    """
    var out = GroupedOperation(selection_set)
    if groups.is_empty():
        return out^
    var split = _split(
        store,
        state,
        groups,
        selection_set,
        state.root_type_name(kind),
        List[Int](),
        out.types,
    )
    if split != NONE:
        out.selection_set = split
    return out^


def _split(
    mut store: Store,
    state: SupergraphState,
    groups: TypeGroups,
    set: Int,
    type_name: Int,
    subgraphs: List[Int],
    mut types: Dict[Int, Int],
) -> Int:
    """Return a selection set on a type with its fragments split, as upstream
    `Splitter::selection_set`, or `NONE` when nothing in it is. The objects
    come from `subgraphs`."""
    var clusters = _clusters(store, state, groups, set, subgraphs)
    var parts = List[Int]()
    for item in store.children(set):  # pragma: no branch
        # The set has at least one item.
        var found = NONE
        for index in range(len(clusters)):
            if item in clusters[index].members:
                found = index
        if found == NONE:
            parts.append(item)
            continue
        ref cluster = clusters[found]
        if cluster.members[0] == item:
            var shared = store.copy_one(item)
            var names = List[Int]()
            for member in cluster.members:  # pragma: no branch
                # A cluster has at least two members.
                names.append(store.items[member].name)
            for field in cluster.shared:  # pragma: no branch
                # A cluster shares at least one field.
                store.append(shared, store.copy_item(field))
            types[shared] = store.type_set(names)
            parts.append(shared)
        var rest = store.copy_one(item)
        for field in store.children(item):  # pragma: no branch
            # Each member has the shared fields.
            if not _selects(store, cluster.shared, field):
                store.append(rest, store.copy_item(field))
        if not store.is_empty(rest):
            parts.append(rest)
    # Then below each part. A part with nothing split below it is copied once,
    # by the first level that changes.
    var is_split = len(clusters) > 0
    var below = List[Int]()
    for part in parts:  # pragma: no branch
        # The set has at least one item.
        var selections = _split_below(
            store, state, groups, part, type_name, subgraphs, types
        )
        is_split = is_split or selections != NONE
        below.append(selections)
    if not is_split:
        return NONE
    var out = store.new_set()
    for index in range(len(parts)):  # pragma: no branch
        # A set with a split has a part.
        var part = parts[index]
        # A part that this function made is in no set yet, and its item is the
        # key in `types`, so it is not copied.
        if below[index] != NONE:
            if part not in types:
                part = store.copy_one(part)
            store.set_children(part, store.children(below[index]))
        elif part not in types:
            part = store.copy_item(part)
        store.append(out, part)
    return out


def _split_below(
    mut store: Store,
    state: SupergraphState,
    groups: TypeGroups,
    item: Int,
    type_name: Int,
    subgraphs: List[Int],
    mut types: Dict[Int, Int],
) -> Int:
    """Return the selections of an item on a type with their fragments split,
    as upstream `Splitter::below`, or `NONE` when nothing in them is."""
    var name = store.items[item].name
    if store.is_empty(item):
        return NONE
    if store.items[item].kind == ItemKind.FRAGMENT:
        return _split(store, state, groups, item, name, subgraphs, types)
    var index = state.field(type_name, name)
    if index == NONE:
        # `__schema` and `__type` are not fields of the supergraph.
        return NONE
    var definition = state.definition(type_name)
    ref field = state.definitions[definition].fields[index]
    # The subgraphs that resolve the field have the objects that it returns. A
    # subgraph with an `external` field counts too: with `@provides`, the
    # objects come from there.
    var resolving = List[Int]()
    for join in field.join_field:
        if join.graph_id != NONE:
            resolving.append(join.graph_id)
    if len(field.join_field) == 0:
        resolving = state.definitions[definition].subgraphs(store)
    return _split(
        store, state, groups, item, field.field_type.name, resolving, types
    )


def _selects(store: Store, items: List[Int], wanted: Int) -> Bool:
    """Return True if a list has an item equal to another one."""
    for item in items:
        if items_equal(store, item, wanted):
            return True
    return False


def _clusters(
    store: Store,
    state: SupergraphState,
    groups: TypeGroups,
    set: Int,
    subgraphs: List[Int],
) -> List[_Cluster]:
    """Return the fragments of a set that are planned together, as upstream
    `Splitter::clusters`."""
    var out = List[_Cluster]()
    var fragments = List[Int]()
    for item in store.children(set):  # pragma: no branch
        # The set has at least one item.
        if store.items[item].kind == ItemKind.FRAGMENT and groups.has_type(
            store.items[item].name
        ):
            fragments.append(item)
    if len(fragments) < 2 or len(subgraphs) == 0:
        return out^
    var clusters = List[_Cluster]()
    for fragment in fragments:  # pragma: no branch
        # There are at least two fragments.
        var own = store.items[fragment]
        var fields = List[Int]()
        for item in store.children(fragment):
            if not _is_per_type(store, state, groups, own.name, item):
                fields.append(item)
        var has_joined = False
        for index in range(len(clusters)):
            var first = store.items[clusters[index].members[0]]
            if first.skip != own.skip or first.include != own.include:
                continue
            var shared = List[Int]()
            var names = List[Int]()
            for item in clusters[index].shared:
                if _selects(store, fields, item):
                    shared.append(item)
                    names.append(store.items[item].name)
            if (
                len(shared) == 0
                or not _add_requirements(groups, first.name, names)
                or not groups.interchangeable_for(
                    first.name, own.name, names, subgraphs
                )
            ):
                continue
            clusters[index].shared = shared^
            clusters[index].members.append(fragment)
            has_joined = True
            break
        if not has_joined:
            clusters.append(_Cluster([fragment], fields^))
    for cluster in clusters:  # pragma: no branch
        # The first fragment always starts a cluster.
        if len(cluster.members) > 1:
            out.append(cluster.copy())
    return out^


def _is_per_type(
    store: Store,
    state: SupergraphState,
    groups: TypeGroups,
    type_name: Int,
    item: Int,
) -> Bool:
    """Return True if an item is planned for each type on its own, as upstream
    `Splitter::per_type`: it is not a field of the type, or its `@requires` is
    not a plain list of fields."""
    if (
        store.items[item].kind != ItemKind.FIELD
        or state.field(type_name, store.items[item].name) == NONE
    ):
        return True
    var required = groups.required_by(type_name, store.items[item].name)
    return Bool(required) and not required.value().is_plain


def _add_requirements(
    groups: TypeGroups, type_name: Int, mut fields: List[Int]
) -> Bool:
    """Add the fields that the `@requires` of some fields need, all the way
    down, as upstream `Splitter::with_requirements`. Return False when one of
    them needs more than plain fields."""
    var next = 0
    while next < len(fields):
        var required = groups.required_by(type_name, fields[next])
        next += 1
        if not required:
            continue
        if not required.value().is_plain:
            return False
        for name in required.value().names:  # pragma: no branch
            # A plain field set has at least one field.
            if name not in fields:
                fields.append(name)
    return True
