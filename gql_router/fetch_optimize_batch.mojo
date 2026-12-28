# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The fetch graph optimizer pass that batches entity calls of many types.

Port of Hive Router `0.6.2`
`query_planner/planner/fetch/optimize/batch_multi_type.rs`.

Sibling entity calls to one subgraph whose response paths differ only by
type conditions merge into one call with a selection set per type.
"""

from gql_router.ast import NONE, Cond
from gql_router.fetch_optimize_utils import (
    MergedSteps,
    can_share_a_request,
    has_arguments_conflicts_with,
    inputs_hold_when_merged,
    perform_fetch_step_merge,
    root_index_of,
)
from gql_router.fetch_step import (
    FetchGraph,
    FetchStepData,
    FetchStepFlags,
    FetchStepSelections,
)
from gql_router.merge_path import MergePath, Segment, SegmentKind
from gql_router.selection_set import sets_equal
from gql_router.selection_tools import insert_sorted_once, sorted_union
from gql_router.store import Store
from gql_router.supergraph_state import DefinitionKind, SupergraphState


def _object_types(supergraph: SupergraphState, type_name: Int) -> List[Int]:
    """Return the object types a value of a type can be, or none for a type
    that is not composite."""
    var index = supergraph.definition(type_name)
    if index == NONE:
        return List[Int]()
    ref definition = supergraph.definitions[index]
    if definition.kind == DefinitionKind.OBJECT:
        return [type_name]
    if definition.kind == DefinitionKind.INTERFACE:
        return supergraph.interface_members(type_name)
    var members = List[Int]()
    for member in definition.union_members:
        members.append(member.member)
    return members^


def possible_types_at(
    store: Store,
    supergraph: SupergraphState,
    root_type: Int,
    path: MergePath,
    position: Int,
) -> List[Int]:
    """Return every object type the value at a slot of a path can be, as
    upstream `possible_types_at`.

    A slot is a field or a list, not a type condition.

    Args:
        store: The store.
        supergraph: The supergraph.
        root_type: The root type of the operation, as a symbol.
        path: The response path.
        position: The slot.

    Returns:
        The object types; none when the type is not known, or for an interface
        that nothing implements.
    """
    var current_type = root_type
    var type_condition = NONE
    var slot = 0
    for segment in path.segments:
        if segment.kind == SegmentKind.TYPE_CONDITION:
            type_condition = segment.types
            continue
        if segment.kind == SegmentKind.FIELD:
            if type_condition != NONE:
                # The field can return another type on each type of the
                # condition. Only a type that all of them agree on is known.
                ref names = store.type_sets[type_condition]
                current_type = supergraph.field_return_type_name(
                    store, names[0], segment.name
                )
                for index in range(1, len(names)):
                    if current_type != supergraph.field_return_type_name(
                        store, names[index], segment.name
                    ):
                        current_type = NONE
                        break
            elif current_type != NONE:
                current_type = supergraph.field_return_type_name(
                    store, current_type, segment.name
                )
            type_condition = NONE
        slot += 1
        if slot == position:
            if current_type == NONE:
                break
            return _object_types(supergraph, current_type)
    return List[Int]()


def _covers_possible_types(
    store: Store,
    supergraph: SupergraphState,
    root_type: Int,
    path: MergePath,
    position: Int,
    members: List[Int],
) -> Bool:
    """Return True if types are every type the objects at a slot can be, as
    upstream `covers_possible_types`."""
    var possible = possible_types_at(
        store, supergraph, root_type, path, position
    )
    for name in possible:
        if name not in members:
            return False
    return len(possible) > 0


def _consume_type_conditions(
    store: Store,
    path: MergePath,
    mut index: Int,
    mut members: List[Int],
    mut condition: Cond,
) -> Bool:
    """Read the type conditions at a slot; return whether there was one."""
    var had_type_condition = False
    while (
        index < len(path.segments)
        and path.segments[index].kind == SegmentKind.TYPE_CONDITION
    ):
        had_type_condition = True
        ref names = store.type_sets[path.segments[index].types]
        var at = 0
        while at < len(names):
            insert_sorted_once(store, members, names[at])
            at += 1
        if not condition.is_some():
            condition = path.segments[index].cond
        index += 1
    return had_type_condition


def merge_batched_response_paths(
    mut store: Store,
    me: MergePath,
    other: MergePath,
    supergraph: SupergraphState,
    root_type: Int,
) -> MergePath:
    """Return the response path of two batched entity calls, as upstream
    `merge_batched_response_paths`.

    At each slot the type conditions of both paths join. The type condition
    goes away when the joined types are every type the value can be and it
    has no condition.

    Args:
        store: The store.
        me: The path of the step that stays.
        other: The path of the step merged into it.
        supergraph: The supergraph.
        root_type: The root type of the operation, as a symbol.

    Returns:
        The merged path, or `me` when the paths differ outside type
        conditions.
    """
    if me.without_type_castings() != other.without_type_castings():
        return me.copy()
    var merged = List[Segment]()
    var me_index = 0
    var other_index = 0
    var position = 0
    while True:
        var me_members = List[Int]()
        var other_members = List[Int]()
        var condition = Cond.none()
        var unused = Cond.none()
        var me_had = _consume_type_conditions(
            store, me, me_index, me_members, condition
        )
        var other_had = _consume_type_conditions(
            store, other, other_index, other_members, unused
        )
        var changed = me_members != other_members
        var members = sorted_union(store, me_members, other_members)
        if me_had and other_had and len(members) > 0:
            if (
                not changed
                or condition.is_some()
                or not _covers_possible_types(
                    store, supergraph, root_type, me, position, members
                )
            ):
                merged.append(
                    Segment.type_condition(store.type_set(members), condition)
                )
        # Without type conditions the paths are equal, so after the type
        # conditions of a slot both end, or both have the same next step.
        # Upstream also checks that.
        if me_index >= len(me.segments):
            break
        merged.append(me.segments[me_index])
        me_index += 1
        other_index += 1
        position += 1
    return MergePath(merged^)


def _has_stacked_type_conditions(path: MergePath) -> Bool:
    """Return True if two type conditions follow each other."""
    for index in range(len(path.segments) - 1):
        if (
            path.segments[index].kind == SegmentKind.TYPE_CONDITION
            and path.segments[index + 1].kind == SegmentKind.TYPE_CONDITION
        ):
            return True
    return False


def _outputs_differ_for_a_shared_type(
    store: Store,
    supergraph: SupergraphState,
    left: FetchStepSelections,
    right: FetchStepSelections,
) -> Bool:
    """Return True if an object type gets other fields from one side than
    from the other, as upstream `outputs_differ_for_a_shared_type`. A type
    that only one side asks for is fine: the paths differ at one type
    condition only."""
    if left.types == right.types:
        var is_equal = True
        for index in range(len(left.sets)):  # pragma: no branch
            # An entity call has an output type.
            if not sets_equal(store, left.sets[index], right.sets[index]):
                is_equal = False
                break
        if is_equal:
            return False
    for a in range(len(left.types)):  # pragma: no branch
        # An entity call has an output type.
        for b in range(len(right.types)):  # pragma: no branch
            # An entity call has an output type.
            if _types_overlap(
                supergraph, left.types[a], right.types[b]
            ) and not sets_equal(store, left.sets[a], right.sets[b]):
                return True
    return False


def _types_overlap(supergraph: SupergraphState, a: Int, b: Int) -> Bool:
    """Return True if a value can have both types."""
    if a == b:
        return True
    var members = _object_types(supergraph, b)
    for name in _object_types(supergraph, a):
        if name in members:
            return True
    return False


def can_be_batched_with(
    store: Store,
    supergraph: SupergraphState,
    step: FetchStepData,
    other: FetchStepData,
) -> Bool:
    """Return True if two entity calls can go in one multi-type call, as
    upstream `can_be_batched_with`.

    Args:
        store: The store.
        supergraph: The supergraph.
        step: A step.
        other: Another step.

    Returns:
        Whether the steps call one subgraph at paths that differ only by
        the types of one type condition, with no conflict.
    """
    if not can_share_a_request(step, other):
        return False
    # The merged call declares every variable, and an object has a value only
    # for its own type, so a non-null context value needs its own call.
    for variable in step.context_variable_definitions:
        if variable.variable_type.is_non_null():
            return False
    for variable in other.context_variable_definitions:
        if variable.variable_type.is_non_null():
            return False
    if step.kind != other.kind:
        return False
    if step.service_name != other.service_name:
        return False
    # Both steps have the same kind.
    if not step.is_entity_call():
        return False
    if (
        step.response_path.without_type_castings()
        != other.response_path.without_type_castings()
    ):
        return False
    if len(step.response_path) != len(other.response_path):
        return False
    var length = len(step.response_path)
    var index = 0
    while index < length:
        var left = step.response_path.segments[index]
        var right = other.response_path.segments[index]
        if (left.kind == SegmentKind.TYPE_CONDITION) != (
            right.kind == SegmentKind.TYPE_CONDITION
        ):
            return False
        index += 1
    # From here on, both paths have their type conditions at the same
    # places, so upstream's checks of the other path's kinds always hold.
    index = 0
    while index < length:
        var left = step.response_path.segments[index]
        var right = other.response_path.segments[index]
        if left.kind == SegmentKind.TYPE_CONDITION and left.cond != right.cond:
            return False
        index += 1
    if _has_stacked_type_conditions(step.response_path):
        return False
    if not inputs_hold_when_merged(store, step, other):
        return False
    var slots_with_other_types = 0
    index = 0
    while index < length:
        var left = step.response_path.segments[index]
        var right = other.response_path.segments[index]
        if (
            left.kind == SegmentKind.TYPE_CONDITION
            and left.types != right.types
        ):
            slots_with_other_types += 1
        index += 1
    if slots_with_other_types > 1:
        return False
    if has_arguments_conflicts_with(store, step, other):
        return False
    if step.output.response_keys_conflict_with(store, other.output):
        return False
    # Merged, every entity at either path gets the fields of both.
    # `... on Product { a }` under `ComponentA` and `... on Product { b }`
    # under `ComponentB` would ask the products of `ComponentA` for `b` too.
    # `BatchFetch` still sends these in one request, with an alias each.
    if (
        step.response_path != other.response_path
        and _outputs_differ_for_a_shared_type(
            store, supergraph, step.output, other.output
        )
    ):
        return False
    var self_requires = step.flags.contains(FetchStepFlags.USED_FOR_REQUIRES)
    var other_requires = other.flags.contains(FetchStepFlags.USED_FOR_REQUIRES)
    if self_requires != other_requires:
        return False
    return True


def batch_multi_type(
    mut store: Store, supergraph: SupergraphState, mut fetch_graph: FetchGraph
) raises:
    """Batch sibling entity calls that differ only by type conditions, as
    upstream `batch_multi_type`.

    Args:
        store: The store.
        supergraph: The supergraph.
        fetch_graph: The fetch graph.

    Raises:
        Error: When there is no root type or root step, a step is missing,
            or a merge fails.
    """
    var root_type = _root_type(supergraph, fetch_graph)
    var root_index = root_index_of(fetch_graph)
    var queue: List[Int] = [root_index]
    var head = 0
    var merged_steps = MergedSteps()
    while head < len(queue):
        var parent_index = merged_steps.resolve(queue[head])
        head += 1
        var targets = List[Int]()
        for source_index in fetch_graph.child_steps(parent_index):
            queue.append(source_index)
            var merged = False
            for target_index in targets:
                # The walk of the graph goes last.
                if not can_be_batched_with(
                    store,
                    supergraph,
                    fetch_graph.steps[target_index],
                    fetch_graph.steps[source_index],
                ) or fetch_graph.is_ancestor_or_descendant(
                    target_index, source_index
                ):
                    continue
                _batch_pair(
                    store,
                    supergraph,
                    root_type,
                    fetch_graph,
                    target_index,
                    source_index,
                )
                merged_steps.record(source_index, target_index)
                merged = True
                break
            if not merged:
                targets.append(source_index)


def _batch_pair(
    mut store: Store,
    supergraph: SupergraphState,
    root_type: Int,
    mut fetch_graph: FetchGraph,
    child: Int,
    other_child: Int,
) raises:
    """Merge one batchable pair and fix the merged response path."""
    var original_me_path = fetch_graph.steps[child].response_path.copy()
    var original_other_path = fetch_graph.steps[
        other_child
    ].response_path.copy()
    var other_input_types = fetch_graph.steps[other_child].input.types.copy()
    var other_output_types = fetch_graph.steps[other_child].output.types.copy()
    # An entity call has an input type and an output type.
    var at = 0
    while at < len(other_input_types):
        fetch_graph.steps[child].input.declare_known_type(
            store, other_input_types[at]
        )
        at += 1
    at = 0
    while at < len(other_output_types):
        fetch_graph.steps[child].output.declare_known_type(
            store, other_output_types[at]
        )
        at += 1
    perform_fetch_step_merge(store, child, other_child, fetch_graph, True)
    var merged_path = merge_batched_response_paths(
        store, original_me_path, original_other_path, supergraph, root_type
    )
    fetch_graph.steps[child].response_path = merged_path^
    if not fetch_graph.steps[child].is_fetching_multiple_types():
        return
    fetch_graph.steps[child].move_condition_to_path_types(store)


def _root_type(
    supergraph: SupergraphState, fetch_graph: FetchGraph
) raises -> Int:
    """Return the root type of the operation."""
    try:
        return supergraph.root_type_name(fetch_graph.operation_kind)
    except e:
        raise Error("Internal Error: " + String(e))


def finish_batched_steps(
    mut store: Store,
    supergraph: SupergraphState,
    mut fetch_graph: FetchGraph,
    steps: List[Int],
) raises:
    """Finish the entity calls that took several types while the graph was
    built, as upstream `finish_batched_steps`, as if this pass batched them.

    Args:
        store: The store.
        supergraph: The supergraph.
        fetch_graph: The fetch graph.
        steps: The steps with several types.

    Raises:
        Error: When the supergraph has no root type for the operation.
    """
    var root_type = _root_type(supergraph, fetch_graph)
    for index in steps:
        ref step = fetch_graph.steps[index]
        var last = len(step.response_path) - 1
        var segment = step.response_path.segments[last]
        var members = store.type_sets[segment.types].copy()
        # A type with nothing to fetch: its fields went to other calls.
        var kept = List[Int]()
        for at in range(len(step.output.types)):  # pragma: no branch
            # An entity call has an output type.
            if not store.is_empty(step.output.sets[at]):
                kept.append(step.output.types[at])
        if 0 < len(kept) < len(step.output.types):
            var types = step.output.types.copy()
            members.clear()
            for type_name in types:  # pragma: no branch
                # There is more than one type.
                if type_name in kept:
                    members.append(type_name)
                else:
                    step.output.remove_definition(type_name)
                    step.input.remove_definition(type_name)
            step.response_path = step.response_path.with_segment_at(
                last,
                Segment.type_condition(store.type_set(members), segment.cond),
            )
        # The type condition at the end goes when it has every type there. The
        # others stay until the merges are done: the output of a step that
        # merges into its parent goes under each of their types.
        if len(members) > 1 and not segment.cond.is_some():
            var position = 0
            for at in range(last):  # pragma: no branch
                # A field is before the type condition.
                if (
                    step.response_path.segments[at].kind
                    != SegmentKind.TYPE_CONDITION
                ):
                    position += 1
            if _covers_possible_types(
                store,
                supergraph,
                root_type,
                step.response_path,
                position,
                members,
            ):
                step.response_path = step.response_path.without_last()
        if step.is_fetching_multiple_types():
            step.move_condition_to_path_types(store)


def strip_exhaustive_type_conditions(
    store: Store, supergraph: SupergraphState, mut fetch_graph: FetchGraph
) raises:
    """Drop each type condition that has every type the objects there can be,
    as upstream `strip_exhaustive_type_conditions`. Only a condition with
    several types and no `@include` or `@skip` goes.

    Args:
        store: The store.
        supergraph: The supergraph.
        fetch_graph: The fetch graph.

    Raises:
        Error: When the supergraph has no root type for the operation.
    """
    var root_type = _root_type(supergraph, fetch_graph)
    for index in fetch_graph.step_indices():  # pragma: no branch
        # The graph has at least its root step.
        ref path = fetch_graph.steps[index].response_path
        var kept = List[Segment](capacity=len(path))
        var position = 0
        for segment in path.segments:
            if segment.kind != SegmentKind.TYPE_CONDITION:
                position += 1
            elif (
                len(store.type_sets[segment.types]) > 1
                and not segment.cond.is_some()
                and _covers_possible_types(
                    store,
                    supergraph,
                    root_type,
                    path,
                    position,
                    store.type_sets[segment.types],
                )
            ):
                continue
            kept.append(segment)
        if len(kept) != len(path):
            fetch_graph.steps[index].response_path = MergePath(kept^)
