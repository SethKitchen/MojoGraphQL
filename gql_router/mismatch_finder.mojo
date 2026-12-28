# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Find fields that share a response key with fields of another shape.

Port of Hive Router `0.6.2`
`query_planner/ast/mismatch_finder.rs`.

At one level of a selection set, inline fragments included, two fields
with one response key must have the same response shape in the subgraph.
When they do not, the subgraph rejects the query, so the planner aliases
the second field.

**Differences from upstream.** Upstream panics on a type or a field that
the subgraph does not have. This port raises an `Error`.
"""

from gql_router.ast import NONE, Cond, ItemKind
from gql_router.federation_spec import TypeNode
from gql_router.fetch_step import FetchStepSelections
from gql_router.merge_path import MergePath, Segment
from gql_router.store import Store
from gql_router.subgraph_state import SubgraphState
from gql_router.supergraph_state import SupergraphState


@fieldwise_init
struct Mismatch(Copyable, Movable):
    """One field to alias: the step type and the path to the field."""

    var root_type: Int
    """The type of the step's selection set, as a symbol."""
    var path: MergePath
    """The path to the field, from that selection set."""
    var group: Int
    """The first mismatch of the same field: the fields of one group share an
    alias."""


@fieldwise_init
struct _Seen(Copyable, Movable):
    """A field with a response key, as upstream `Seen`."""

    var parent: Int
    """The parent type."""
    var field: Int
    """The field item."""
    var in_subgraph: Optional[TypeNode]
    """The type in the subgraph, when the subgraph lists the field."""
    var group: Int
    """The group of a field with an alias, or `NONE`."""

    def same_field(self, store: Store, other: Self) -> Bool:
        """Return True for the same field of the same type with the same
        arguments: one value in the response."""
        return (
            self.parent == other.parent
            and store.items[self.field].name == store.items[other.field].name
            and store.items[self.field].args == store.items[other.field].args
        )


def same_response_shape(
    supergraph: SupergraphState, left: TypeNode, right: TypeNode
) -> Bool:
    """Return GraphQL's "same response shape" of two types, as upstream
    `same_response_shape`.

    Args:
        supergraph: The supergraph.
        left: A type.
        right: Another type.

    Returns:
        Whether lists and non-nulls line up level by level, and the named
        types are equal or both composite.
    """
    if left.shape != right.shape:
        return False
    if left.name == right.name:
        return True
    var a = supergraph.definition(left.name)
    var b = supergraph.definition(right.name)
    return (
        a != NONE
        and b != NONE
        and supergraph.definitions[a].is_composite_type()
        and supergraph.definitions[b].is_composite_type()
    )


def find_mismatches_in_node(
    mut store: Store,
    supergraph: SupergraphState,
    subgraph: SubgraphState,
    selections: FetchStepSelections,
) raises -> List[Mismatch]:
    """Return the fields of a step to alias, as upstream
    `find_mismatches_in_node`.

    Args:
        store: The store.
        supergraph: The supergraph.
        subgraph: The step's subgraph.
        selections: The step's output.

    Returns:
        The mismatches, in visit order.

    Raises:
        Error: When the subgraph lacks a type of the selections, or a set has
            a fragment spread.
    """
    var out = List[Mismatch]()
    for index in range(len(selections.types)):
        var definition_name = selections.types[index]
        var entrypoint = subgraph.definition(definition_name)
        if entrypoint == NONE:
            raise Error(
                "Missing definition '"
                + store.name(definition_name)
                + "' in the subgraph"
            )
        _handle_selection_set(
            store,
            definition_name,
            supergraph,
            subgraph,
            entrypoint,
            selections.sets[index],
            MergePath(),
            out,
        )
    return out^


def _handle_selection_set(
    mut store: Store,
    root_type: Int,
    supergraph: SupergraphState,
    subgraph: SubgraphState,
    parent_def: Int,
    set: Int,
    var parent_path: MergePath,
    mut out: List[Mismatch],
) raises:
    """Visit one level of a set, its inline fragments flattened."""
    # The first field of each response key, and the fields with an alias.
    var level = List[_Seen]()
    var queue_defs: List[Int] = [parent_def]
    var queue_paths = List[MergePath]()
    queue_paths.append(parent_path^)
    var queue_sets: List[Int] = [set]
    var head = 0
    while head < len(queue_defs):
        var type_def = queue_defs[head]
        var path = MergePath(List[Segment]())
        swap(path, queue_paths[head])
        var group = queue_sets[head]
        head += 1
        var item = store.items[group].first
        while item != NONE:
            var found = store.items[item]
            if found.kind == ItemKind.FIELD:
                if store.name(found.name).startswith("__"):
                    item = found.next
                    continue
                var segment = Segment.field(
                    found.name,
                    found.alias,
                    found.args,
                    Cond(found.skip, found.include),
                )
                var next_type = _handle_field(
                    store,
                    root_type,
                    supergraph,
                    subgraph,
                    type_def,
                    item,
                    path,
                    segment,
                    level,
                    out,
                )
                if next_type != NONE:
                    var next_def = subgraph.definition(next_type)
                    if next_def != NONE:
                        _handle_selection_set(
                            store,
                            root_type,
                            supergraph,
                            subgraph,
                            next_def,
                            item,
                            path.push(segment),
                            out,
                        )
            elif found.kind == ItemKind.SPREAD:
                raise Error("fragment spread is not expected at this stage")
            else:
                # An inline fragment: a set has no `ROOT` child.
                # A type that the subgraph does not have has nothing to check.
                var fragment_def = subgraph.definition(found.name)
                if fragment_def == NONE:
                    item = found.next
                    continue
                queue_defs.append(fragment_def)
                queue_paths.append(
                    path.push(
                        Segment.type_condition(
                            store.single_type_set(found.name),
                            Cond(found.skip, found.include),
                        )
                    )
                )
                queue_sets.append(item)
            item = found.next


def _handle_field(
    store: Store,
    root_type: Int,
    supergraph: SupergraphState,
    subgraph: SubgraphState,
    parent_def: Int,
    field: Int,
    path: MergePath,
    segment: Segment,
    mut level: List[_Seen],
    mut out: List[Mismatch],
) raises -> Int:
    """Check one field against the fields seen with its response key, and
    return the type to visit below it, or `NONE`."""
    ref definition = subgraph.definitions[parent_def]
    var name = store.items[field].name
    var index = definition.field(name)
    var in_subgraph: Optional[TypeNode] = None
    var field_type: TypeNode
    if index != NONE:
        ref subgraph_field = definition.fields[index]
        field_type = subgraph_field.field_type.copy()
        if subgraph_field.join_field:
            ref join_field = subgraph_field.join_field.value()
            if join_field.type_in_graph:
                field_type = join_field.type_in_graph.value().copy()
        in_subgraph = field_type.copy()
    else:
        # A supergraph can leave out the `external: true` entry of a provided
        # field. Its type in the supergraph is good enough to walk into, but it
        # does not say what the subgraph declares. So the field matches only
        # the same field.
        var known = supergraph.field(definition.name, name)
        if known == NONE:
            return NONE
        var owner = supergraph.definition(definition.name)
        field_type = (
            supergraph.definitions[owner].fields[known].field_type.copy()
        )
    var this = _Seen(definition.name, field, in_subgraph^, NONE)
    var key = store.response_key(field)
    var first = NONE
    for at in range(len(level)):
        if (
            level[at].group == NONE
            and store.response_key(level[at].field) == key
        ):
            first = at
            break
    if first == NONE:
        level.append(this^)
    elif not (
        Bool(level[first].in_subgraph)
        and Bool(this.in_subgraph)
        and same_response_shape(
            supergraph,
            level[first].in_subgraph.value(),
            this.in_subgraph.value(),
        )
    ) and not level[first].same_field(store, this):
        var group = NONE
        for seen in level:  # pragma: no branch
            # The level has at least `first`.
            if (
                seen.group != NONE
                and store.response_key(seen.field) == key
                and seen.same_field(store, this)
            ):
                group = seen.group
                break
        if group == NONE:
            group = len(out)
            this.group = group
            level.append(this^)
        out.append(Mismatch(root_type, path.push(segment), group))
    if store.items[field].first == NONE:
        return NONE
    return field_type.inner_type()
