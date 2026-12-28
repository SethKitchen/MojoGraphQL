# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""What the fetch graph optimizer passes share.

Port of Hive Router `0.6.2`
`query_planner/planner/fetch/optimize/utils.rs`, and
`get_pair_of_steps_mut` of `planner/fetch/fetch_graph.rs`.

**Differences from upstream.** Upstream merges two steps through two
mutable references. This port copies both steps out of the graph, changes
the copies, and puts the target back. The selection sets live in the
`Store`, so a copy shares them with the original.
"""

from gql_router.ast import NONE, Cond
from gql_router.federation_spec import OperationKind
from gql_router.fetch_step import (
    FetchGraph,
    FetchRewrite,
    FetchStepData,
    FetchStepFlags,
    FetchStepKind,
    keep_common_conditions,
    scope_fetch_conditions_before_merge,
)
from gql_router.merge_path import MergePath, SegmentKind
from gql_router.selection_set import (
    find_by_path,
    items_are_subset_of,
)
from gql_router.selection_tools import read_as_written
from gql_router.store import Store


struct MergedSteps(Movable):
    """Where merged-away steps went, kept for a whole pass, as upstream
    `MergedSteps`."""

    var merged: Dict[Int, Int]
    """The step each merged step went into."""

    def __init__(out self):
        """Start with no merge."""
        self.merged = Dict[Int, Int]()

    def resolve(self, step: Int) -> Int:
        """Return the step a step went into, following the whole chain.

        Args:
            step: A step.

        Returns:
            The step still in the graph.
        """
        var current = step
        while True:
            var into = self.merged.get(current)
            if not into:
                return current
            current = into.value()

    def record(mut self, merged: Int, into: Int):
        """Record that one step went into another.

        Args:
            merged: The step merged away.
            into: The step it went into.
        """
        self.merged[merged] = into


def edge_count(graph: FetchGraph) -> Int:
    """Return the number of edges, as `petgraph` `edge_count`.

    Args:
        graph: The fetch graph.

    Returns:
        The number of edges.
    """
    return len(graph.edges) - len(graph.free_edges)


def check_pair(graph: FetchGraph, index1: Int, index2: Int) raises:
    """Check two steps as upstream `get_pair_of_steps_mut`.

    Args:
        graph: The fetch graph.
        index1: A step.
        index2: Another step.

    Raises:
        Error: When the indexes are equal, or a step is missing.
    """
    if index1 == index2:
        raise Error("Expected different indexes: " + String(index1))
    if not graph.contains_step(index1):
        raise Error(
            "Missing FetchStep: " + String(index1) + " when checking existence"
        )
    if not graph.contains_step(index2):
        raise Error(
            "Missing FetchStep: " + String(index2) + " when checking existence"
        )


def require_step(graph: FetchGraph, index: Int) raises:
    """Check that a step exists, as upstream `get_step_data` does.

    Args:
        graph: The fetch graph.
        index: The step.

    Raises:
        Error: When there is no such step.
    """
    if not graph.contains_step(index):
        raise Error(
            "Missing FetchStep: " + String(index) + " when getting step data"
        )


def root_index_of(graph: FetchGraph) raises -> Int:
    """Return the root step.

    Args:
        graph: The fetch graph.

    Returns:
        The root index.

    Raises:
        Error: When the graph has no root index.
    """
    if graph.root_index == NONE:
        raise Error("Expected to have one root step, but found: 0")
    return graph.root_index


def _field_levels_between(step: FetchStepData, other: FetchStepData) -> Int:
    """Return how many fields deeper the objects of another step are."""
    var levels = 0
    for segment in other.response_path.segments:
        if segment.kind == SegmentKind.FIELD:
            levels += 1
    for segment in step.response_path.segments:
        if segment.kind == SegmentKind.FIELD:
            levels -= 1
    return max(levels, 0)


def can_merge_context(step: FetchStepData, other: FetchStepData) -> Bool:
    """Return True if the `@fromContext` parts of two steps allow a merge, as
    upstream `can_merge_context`.

    A step cannot take the step that fetches its context values. The context
    values of the other step must come from an ancestor of this step's
    objects.

    Args:
        step: The step that would stay.
        other: The step that would leave.

    Returns:
        Whether the merge keeps the context values.
    """
    if other.id in step.context_producers or step.id in other.context_producers:
        return False
    if not step.has_context_rewrites and not other.has_context_rewrites:
        return True
    if not step.is_entity_call():
        return False
    var levels = _field_levels_between(step, other)
    for rewrite in other.context_rewrites:
        var parents = 0
        while rewrite.path[parents].is_parent():
            parents += 1
        if parents < levels:
            return False
    return True


def merge_context_metadata(mut step: FetchStepData, mut other: FetchStepData):
    """Move the `@fromContext` part of a step to the step that takes it, as
    upstream `merge_context_metadata`.

    Args:
        step: The step that stays.
        other: The step that leaves.
    """
    # The merged step runs for both, so only the conditions of both hold.
    keep_common_conditions(step.gated_by, other.gated_by)
    if other.has_context_rewrites:
        var levels = _field_levels_between(step, other)
        for rewrite in other.context_rewrites:
            var rebased = rewrite.copy()
            rebased.path = List(rewrite.path[levels:])
            # A variable that both steps read is read once.
            if rebased not in step.context_rewrites:
                step.context_rewrites.append(rebased^)
        step.has_context_rewrites = True
        other.context_rewrites.clear()
        other.has_context_rewrites = False
    for theirs in other.context_variable_definitions:
        var is_known = False
        for ours in step.context_variable_definitions:
            if ours.name == theirs.name:
                is_known = True
        if not is_known:
            step.context_variable_definitions.append(theirs.copy())
    other.context_variable_definitions.clear()
    for producer in other.context_producers:
        if producer not in step.context_producers:
            step.context_producers.append(producer)
    other.context_producers.clear()


def replace_context_producer(
    mut fetch_graph: FetchGraph, source_id: Int, target_id: Int
):
    """Point the steps that wait for a merged step at the step that took it.

    Args:
        fetch_graph: The fetch graph.
        source_id: The id of the merged step.
        target_id: The id of the step that took it.
    """
    if not fetch_graph.uses_context:
        return
    for index in fetch_graph.step_indices():  # pragma: no branch
        # The graph has at least its root step.
        ref producers = fetch_graph.steps[index].context_producers
        var at = 0
        var has_target = target_id in producers
        while at < len(producers):
            if producers[at] == source_id:
                if has_target:
                    _ = producers.pop(at)
                else:
                    producers[at] = target_id
                break
            at += 1


def merge_context_producers(
    mut store: Store, mut fetch_graph: FetchGraph
) raises:
    """Merge a step that fetches context values into an ancestor that already
    has its representations, as upstream `merge_context_producers`.

    Args:
        store: The store.
        fetch_graph: The fetch graph.

    Raises:
        Error: When a merge fails.
    """
    if fetch_graph.operation_kind != OperationKind.QUERY:
        return
    while True:
        var indices = fetch_graph.step_indices()
        var producer_ids = List[Int]()
        for index in indices:  # pragma: no branch
            # The graph has at least its root step.
            producer_ids.extend(
                fetch_graph.steps[index].context_producers.copy()
            )
        if len(producer_ids) == 0:
            return
        var pair = _find_context_producer(
            store, fetch_graph, indices, producer_ids
        )
        if pair[0] == NONE:
            return
        # The target already has every representation field, so the fetches
        # between the two are not needed first.
        for edge in fetch_graph.parents_of(pair[1]):  # pragma: no branch
            # The producer has one parent.
            _ = fetch_graph.remove_edge(edge)
        perform_fetch_step_merge(store, pair[0], pair[1], fetch_graph, False)


def _find_context_producer(
    store: Store,
    fetch_graph: FetchGraph,
    indices: List[Int],
    producer_ids: List[Int],
) -> Tuple[Int, Int]:
    """Return the first (target, producer) pair to merge, or `NONE`s."""
    for source_index in indices:  # pragma: no branch
        # The graph has at least its root step.
        ref source = fetch_graph.steps[source_index]
        if source.id not in producer_ids:
            continue
        if (
            len(fetch_graph.parents_of(source_index)) != 1
            or not source.is_entity_call()
            or source.has_context_rewrites
            or source.has_input_rewrites
        ):
            continue
        for target_index in indices:  # pragma: no branch
            # The graph has at least its root step.
            if source_index == target_index:
                continue
            ref target = fetch_graph.steps[target_index]
            if (
                target.service_name == source.service_name
                and not target.has_context_rewrites
                and can_absorb_nested_entity_call(store, target, source)
                and not has_arguments_conflicts_with(store, target, source)
                and fetch_graph.is_descendant_of(source_index, target_index)
            ):
                return (target_index, source_index)
    return (NONE, NONE)


def _outer_gates(step: FetchStepData) -> List[Cond]:
    """Return the conditions that a step needs a step above for, as upstream
    `outer_gates`: the call has its own condition and the conditions of its
    path."""
    var on_path = step.response_path.conditions()
    var gates = List[Cond]()
    for gate in step.gated_by:
        if gate != step.condition and gate not in on_path:
            gates.append(gate)
    return gates^


def _gates_not_shared_with(
    step: FetchStepData, other: FetchStepData
) -> List[Cond]:
    """Return the outer conditions of a step that another step does not have,
    as upstream `gates_not_shared_with`."""
    var gates = List[Cond]()
    for gate in _outer_gates(step):
        if gate not in other.gated_by:
            gates.append(gate)
    return gates^


def can_share_a_request(step: FetchStepData, other: FetchStepData) -> Bool:
    """Return True if two steps could be one request, as upstream
    `can_share_a_request`.

    Args:
        step: The step.
        other: The other step.

    Returns:
        Whether their `@fromContext` values allow it.
    """
    return can_merge_context(step, other)


def _merge_source_condition_into_non_entity_target(
    mut store: Store,
    target: FetchStepData,
    mut source: FetchStepData,
    in_conditional_fragment: Bool,
) raises -> Bool:
    """Keep the condition of an entity call on its own branch when it
    merges into a root fetch, as upstream
    `merge_source_condition_into_non_entity_target`."""
    if not source.condition.is_some():
        return False
    if target.is_entity_call():
        return False
    var condition = source.condition
    var input = source.input.copy_into(store)
    var index = 0
    while index < len(input.sets):
        read_as_written(store, input.sets[index])
        index += 1
    source.output.migrate(store, input, MergePath())
    var redundant = in_conditional_fragment
    var length = len(source.response_path.segments)
    if length > 0:
        var last = source.response_path.segments[length - 1]
        if (
            last.kind == SegmentKind.TYPE_CONDITION
            or last.kind == SegmentKind.FIELD
        ) and last.cond.is_some():
            redundant = redundant or last.cond == condition
    if not redundant:
        source.output.wrap_with_condition(store, condition)
    return True


def inputs_hold_when_merged(
    store: Store, step: FetchStepData, other: FetchStepData
) -> Bool:
    """Return True if two entity calls can be one call that never sends an
    object with a missing field, as upstream `inputs_hold_when_merged`.

    The `@requires` fields of a call are only fetched when its `@include` and
    `@skip` hold. When the merged call runs without them, the object has a
    missing field, and the fields of the other call are lost too.

    Args:
        store: The store.
        step: The first call.
        other: The second call.

    Returns:
        Whether the input of each call is there each time the merged call
        runs.
    """
    return not _conditions_differ(step, other) or (
        _input_present_when_merged_with(store, step, other)
        and _input_present_when_merged_with(store, other, step)
    )


def _merge_adds_input_condition(
    store: Store, step: FetchStepData, other: FetchStepData
) -> Bool:
    """Return True if the merged call has input that is not always there, as
    upstream `merge_adds_input_condition`."""
    if not _conditions_differ(step, other):
        return False
    if not _is_unconditional(step) and not _is_unconditional(other):
        return True
    return not inputs_hold_when_merged(store, step, other)


def _conditions_differ(step: FetchStepData, other: FetchStepData) -> Bool:
    """Return True if two calls run under different conditions, on the call,
    its path or its input, as upstream `conditions_differ`."""
    return (
        step.condition != other.condition
        or step.flags.contains(FetchStepFlags.CONDITIONAL_INPUT)
        or other.flags.contains(FetchStepFlags.CONDITIONAL_INPUT)
        or step.response_path.conditions() != other.response_path.conditions()
        or len(_gates_not_shared_with(step, other)) > 0
        or len(_gates_not_shared_with(other, step)) > 0
    )


def _is_unconditional(step: FetchStepData) -> Bool:
    """Return True if a call always runs with all its input, as upstream
    `is_unconditional`."""
    return (
        not step.condition.is_some()
        and not step.flags.contains(FetchStepFlags.CONDITIONAL_INPUT)
        and len(step.response_path.conditions()) == 0
        and len(_outer_gates(step)) == 0
    )


def _input_present_when_merged_with(
    store: Store, step: FetchStepData, other: FetchStepData
) -> Bool:
    """Return True if the input of a call is there each time the merged call
    runs, as upstream `input_present_when_merged_with`.

    When this call does not always run, the other call has to send each of its
    types: at least its fields when the other call always runs, and exactly
    its fields when not."""
    if _is_unconditional(step):
        return True
    var is_exact = not _is_unconditional(other)
    for index in range(len(step.input.types)):  # pragma: no branch
        # An entity call has an input type.
        var type_name = step.input.types[index]
        var ours = step.input.sets[index]
        if not other.input.contains(store, type_name, ours):
            return False
        if is_exact and not items_are_subset_of(
            store, ours, other.input.selections_for_definition(type_name)
        ):
            return False
    return True


def perform_fetch_step_merge(
    mut store: Store,
    target_index: Int,
    source_index: Int,
    mut fetch_graph: FetchGraph,
    force_merge_inputs: Bool,
) raises:
    """Merge one step into another, as upstream `perform_fetch_step_merge`.

    The target takes the source's output, its input rewrites, and its
    input when the inputs line up. The source's children and parents move
    to the target, and the source leaves the graph.

    Args:
        store: The store.
        target_index: The step that stays.
        source_index: The step that goes.
        fetch_graph: The fetch graph.
        force_merge_inputs: Merge the inputs whatever their types.

    Raises:
        Error: When a step is missing, the steps write other types at one
            place, or the inputs have the same types at unrelated paths.
    """
    check_pair(fetch_graph, target_index, source_index)
    var target = fetch_graph.steps[target_index].copy()
    var source = fetch_graph.steps[source_index].copy()
    # The merged call keeps only the conditions of the steps above that both
    # sides have. So see first which ones each side has on its own.
    var target_gates = List[Cond]()
    var source_gates = List[Cond]()
    if target.is_entity_call() and source.is_entity_call():
        target_gates = _gates_not_shared_with(target, source)
        source_gates = _gates_not_shared_with(source, target)
    merge_context_metadata(target, source)
    # The merged call runs when one of the sides does, but the input of a side
    # is only fetched under the conditions of that side. A nested call reads
    # the output of the target, so it does not count.
    if (
        target.is_entity_call()
        and source.is_entity_call()
        and (force_merge_inputs or target.response_path == source.response_path)
        and _merge_adds_input_condition(store, target, source)
    ):
        target.flags = target.flags.with_flag(FetchStepFlags.CONDITIONAL_INPUT)
    # The fields of a conditional step that merged before are in a fragment with
    # that condition. The path of a step below it does not say so.
    var source_fetch_path = source.response_path.slice_from(
        len(target.response_path)
    )
    var in_conditional_fragment = False
    if source.condition.is_some() and not target.is_entity_call():
        var found = target.output.path_under_condition(
            store, source_fetch_path, source.condition
        )
        in_conditional_fragment = found != source_fetch_path
        source_fetch_path = found^
    var merged = _merge_source_condition_into_non_entity_target(
        store, target, source, in_conditional_fragment
    )
    if not merged:
        scope_fetch_conditions_before_merge(store, target, source)
    # The objects of the other side are there without these conditions, so the
    # conditions go on the fields of their own side, the outer one outside.
    for gate in reversed(target_gates):
        target.output.wrap_with_condition(store, gate)
    for gate in reversed(source_gates):
        source.output.wrap_with_condition(store, gate)

    if source_fetch_path.is_empty():
        var target_type = target.output.try_as_single()
        if target_type != NONE:
            var at = 0
            while at < len(source.output.types):
                var source_type = source.output.types[at]
                if source_type != target_type:
                    fetch_graph.steps[target_index] = target^
                    raise Error(
                        "Internal Error: can't merge the `"
                        + store.name(source_type)
                        + "` fields of step ["
                        + String(source_index)
                        + "] into the `"
                        + store.name(target_type)
                        + "` fields of step ["
                        + String(target_index)
                        + "]"
                    )
                at += 1
    # The fields of a mutation run in order, so nothing moves ahead.
    if (
        source_fetch_path.is_empty()
        and target.operation_kind == OperationKind.MUTATION
    ):
        target.output.migrate_mutation_root(store, source.output)
    else:
        target.output.migrate(store, source.output, source_fetch_path)

    if source.has_input_rewrites:
        var at = 0
        while at < len(source.input_rewrites):
            target.add_input_rewrite(source.input_rewrites[at].copy())
            at += 1
        source.input_rewrites = List[FetchRewrite]()
        source.has_input_rewrites = False

    if force_merge_inputs:
        target.input.migrate(store, source.input, MergePath())
    elif target.input.selecting_same_types(source.input):
        if target.response_path == source.response_path:
            target.input.migrate(store, source.input, MergePath())
        elif not source.response_path.starts_with(target.response_path):
            fetch_graph.steps[target_index] = target^
            raise Error(
                "Input types are equal but response_path are different!"
            )

    if target.is_entity_call():
        target.lift_shared_output_condition_to_fetch(store)
    fetch_graph.steps[target_index] = target^
    fetch_graph.steps[source_index] = source^

    replace_step(fetch_graph, source_index, target_index)


def replace_step(mut fetch_graph: FetchGraph, source: Int, into: Int):
    """Put a step in the place of another, as upstream `replace_step`: it takes
    the children, the parents and the context readers of the other step, which
    leaves the graph.

    Args:
        fetch_graph: The fetch graph.
        source: The step that goes.
        into: The step that takes its place.
    """
    var children = fetch_graph.child_steps(source)
    var parents = fetch_graph.parent_steps(source)
    for child in children:
        _ = fetch_graph.connect(into, child)
    for parent in parents:
        if parent != into:
            _ = fetch_graph.connect(parent, into)
    replace_context_producer(
        fetch_graph, fetch_graph.steps[source].id, fetch_graph.steps[into].id
    )
    _ = fetch_graph.remove_step(source)


def is_reachable_via_alternative_upstream_path(
    graph: FetchGraph, child_index: Int, target_ancestor_index: Int
) -> Bool:
    """Return True if an ancestor is reachable from a child by going up,
    other than through the direct edge between them, as upstream
    `is_reachable_via_alternative_upstream_path`.

    Args:
        graph: The fetch graph.
        child_index: The step to start from.
        target_ancestor_index: The ancestor to find.

    Returns:
        Whether another path leads up to the ancestor.
    """
    var queue = List[Int]()
    var edge = graph.first_in[child_index]
    while edge != NONE:
        var parent = graph.edges[edge].parent
        if parent != target_ancestor_index:
            queue.append(parent)
        edge = graph.edges[edge].next_in
    if len(queue) == 0:
        return False
    var visited = List[Bool](length=len(graph.alive), fill=False)
    for step in queue:  # pragma: no branch
        # The queue has at least one step.
        visited[step] = True
    var head = 0
    while head < len(queue):
        var current = queue[head]
        head += 1
        if current == target_ancestor_index:
            return True
        var parents = graph.parent_steps(current)
        var at = 0
        while at < len(parents):
            if not visited[parents[at]]:
                visited[parents[at]] = True
                queue.append(parents[at])
            at += 1
    return False


def has_arguments_conflicts_with(
    store: Store, step: FetchStepData, other: FetchStepData
) -> Bool:
    """Return True if two steps ask for a response key with other arguments,
    as upstream `has_arguments_conflicts_with`: in their inputs, or in their
    outputs when both fetch the same objects.

    Args:
        store: The store.
        step: A step.
        other: Another step.

    Returns:
        Whether a response key would get two values.
    """
    if (
        step.response_path == other.response_path
        and step.output.response_keys_conflict_with(store, other.output)
    ):
        return True
    return step.input.response_keys_conflict_with(store, other.input)


def can_absorb_nested_entity_call(
    store: Store, step: FetchStepData, other: FetchStepData
) -> Bool:
    """Return True if a step already holds the input of a nested entity
    call, as upstream `can_absorb_nested_entity_call`.

    Call it only when `step` is the only parent of `other`.

    Args:
        store: The store.
        step: The parent step.
        other: The nested entity call.

    Returns:
        Whether `other`'s fields can move into `step`'s output.
    """
    if not other.response_path.starts_with(step.response_path):
        return False
    var input_type = other.input.try_as_single()
    if input_type == NONE:
        return False
    # The only type of a selection always has a set.
    var input_selections = other.input.sets[0]
    var output_type = step.output.try_as_single()
    if output_type == NONE:
        return False
    var path = other.response_path.slice_from(len(step.response_path))
    var output = step.output.sets[0]
    var at_path = find_by_path(store, output, path)
    if at_path == NONE:
        return False
    return items_are_subset_of(store, at_path, input_selections)


def can_merge(
    store: Store,
    fetch_graph: FetchGraph,
    self_index: Int,
    other_index: Int,
) raises -> Bool:
    """Return True if one step can take another, as upstream
    `FetchStepData::can_merge`.

    Args:
        store: The store.
        fetch_graph: The fetch graph.
        self_index: The step that would stay.
        other_index: The step that would go.

    Returns:
        Whether the merge keeps the plan correct.

    Raises:
        Error: When a step is missing.
    """
    if self_index == other_index:
        return False
    ref step = fetch_graph.step(self_index)
    ref other = fetch_graph.step(other_index)
    if not can_share_a_request(step, other):
        return False
    if step.service_name != other.service_name:
        return False

    var other_parents = fetch_graph.parent_steps(other_index)
    var is_only_parent = (
        len(other_parents) == 1 and other_parents[0] == self_index
    )
    if (
        not is_only_parent
        and other.has_context_rewrites
        and self_index in other_parents
    ):
        # The other parents run before this step, so the child waits for
        # nothing more than this step.
        is_only_parent = True
        for parent in other_parents:  # pragma: no branch
            # `self_index` is one of the parents.
            if parent != self_index and not fetch_graph.is_descendant_of(
                self_index, parent
            ):
                is_only_parent = False
                break

    if (
        step.is_entity_call()
        and other.is_entity_call()
        and step.condition != other.condition
    ):
        var absorbs_conditional_child = (
            not step.condition.is_some()
            and is_only_parent
            and can_absorb_nested_entity_call(store, step, other)
        )
        var one_call_for_same_objects = (
            step.response_path == other.response_path
            and (not step.condition.is_some() or not other.condition.is_some())
        )
        if not absorbs_conditional_child and not one_call_for_same_objects:
            return False

    if step.kind == FetchStepKind.ENTITY and step.kind == other.kind:
        if step.response_path == other.response_path:
            if not step.output.selecting_same_types(other.output):
                return False
            if not inputs_hold_when_merged(store, step, other):
                return False
        elif not (
            is_only_parent and can_absorb_nested_entity_call(store, step, other)
        ):
            return False
    else:
        if not other.response_path.starts_with(step.response_path):
            return False

    if has_arguments_conflicts_with(store, step, other):
        return False

    if is_only_parent:
        return True

    var self_parents = fetch_graph.parent_steps(self_index)
    var index = 0
    while index < len(self_parents):
        var shared = False
        var at = 0
        while at < len(other_parents):
            if other_parents[at] == self_parents[index]:
                shared = True
                break
            at += 1
        if not shared:
            return False
        index += 1
    return True
