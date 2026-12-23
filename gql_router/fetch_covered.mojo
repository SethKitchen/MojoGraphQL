# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The steps for `@requires` that fetch nothing new.

Port of Hive Router `0.6.2` `drop_covered_requirement_steps`,
`covering_step` and `input_is_ready` of
`src/query_planner/planner/fetch/fetch_graph.rs`.

A step for required fields can turn out to fetch nothing new: another step
gets the same fields at the same place already, like the selection of the
client. Then each step that waits for it waits for the other step, and the
first step goes. The other step must start no later and run each time the
first one would, so nothing waits longer and no value is missing.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.fetch_optimize_utils import replace_context_producer
from gql_router.fetch_step import FetchGraph, FetchStepData, FetchStepFlags
from gql_router.merge_path import MergePath
from gql_router.selection_set import find_by_segments, items_are_subset_of
from gql_router.store import Store
from gql_router.supergraph_state import DefinitionKind, SupergraphState


def drop_covered_requirement_steps(
    mut store: Store,
    supergraph: SupergraphState,
    mut fetch_graph: FetchGraph,
    batched: Dict[Int, Bool],
):
    """Remove each step for required fields that another step covers, as
    upstream `drop_covered_requirement_steps`.

    Args:
        store: The store.
        supergraph: The supergraph.
        fetch_graph: The fetch graph, as the builder made it.
        batched: The steps with several types.
    """
    var candidates = List[Int]()
    for index in fetch_graph.step_indices():  # pragma: no branch
        # The graph has at least its root step.
        ref step = fetch_graph.steps[index]
        if (
            step.flags.contains(FetchStepFlags.FETCHES_REQUIREMENTS)
            and not step.has_output_rewrites
            and index not in batched
        ):
            candidates.append(index)
    if len(candidates) == 0:
        return
    # The steps by the length of their path: a candidate looks at shorter ones.
    var by_length = List[List[Int]]()
    for index in fetch_graph.step_indices():  # pragma: no branch
        # The graph has at least its root step.
        var length = len(fetch_graph.steps[index].response_path)
        while len(by_length) <= length:
            by_length.append(List[Int]())
        by_length[length].append(index)
    var depths = List[Int](length=len(fetch_graph.alive), fill=0)
    for candidate in candidates:  # pragma: no branch
        # There is a candidate.
        var cover = _covering_step(
            store, supergraph, fetch_graph, candidate, by_length, depths
        )
        if cover == NONE:
            continue
        replace_context_producer(
            fetch_graph,
            fetch_graph.steps[candidate].id,
            fetch_graph.steps[cover].id,
        )
        var children = fetch_graph.child_steps(candidate)
        var parents = fetch_graph.parent_steps(candidate)
        for child in children:
            _ = fetch_graph.connect(cover, child)
        _ = fetch_graph.remove_step(candidate)
        # A child can need more than the requirement from what the candidate
        # waited for, like the key of a `@requires` call.
        for child in children:
            if not _input_is_ready(store, supergraph, fetch_graph, child):
                for parent in parents:  # pragma: no branch
                    # A step for requirements waits for the step with its key.
                    _ = fetch_graph.connect(parent, child)
        # The steps after it can start earlier now. The depth of a step is only
        # known when the depth of its parents is.
        var head = 0
        while head < len(children):
            var index = children[head]
            head += 1
            if depths[index] != 0:
                depths[index] = 0
                children.extend(fetch_graph.child_steps(index))


def _covering_step(
    mut store: Store,
    supergraph: SupergraphState,
    fetch_graph: FetchGraph,
    candidate: Int,
    by_length: List[List[Int]],
    mut depths: List[Int],
) -> Int:
    """Return a step that returns all the output of a step at the same place,
    as upstream `covering_step`, or `NONE`."""
    ref step = fetch_graph.steps[candidate]
    var output = step.output.sets[0]
    if store.is_empty(output):
        return NONE
    # The subgraph of an interface object answers `__typename` with the name of
    # the interface, so an abstract `__typename` must come from one subgraph.
    var same_subgraph = _abstract_typename(
        store, supergraph, step.output.types[0], output
    )
    for length in reversed(
        range(len(step.response_path) + 1)
    ):  # pragma: no branch
        # The range starts at 0.
        for other in by_length[length]:
            if other == candidate or not fetch_graph.contains_step(other):
                continue
            ref other_step = fetch_graph.steps[other]
            if (
                (same_subgraph and other_step.service_name != step.service_name)
                or other_step.has_output_rewrites
                or other_step.mutation_field_position
                != step.mutation_field_position
                or not other_step.runs_whenever(step)
                or not step.response_path.starts_with(other_step.response_path)
                or _depth(fetch_graph, other, depths)
                > _depth(fetch_graph, candidate, depths)
            ):
                continue
            if _returns_at(store, other_step, step.response_path, output):
                return other
    return NONE


def _returns_at(
    store: Store, step: FetchStepData, path: MergePath, wanted: Int
) -> Bool:
    """Return True if a step returns a set at a path at or below its own, for
    one of its types, as upstream `returns_at`."""
    for set in step.output.sets:
        var found = find_by_segments(
            store, set, path.segments, len(step.response_path)
        )
        if found != NONE and items_are_subset_of(store, found, wanted):
            return True
    return False


def _input_is_ready(
    mut store: Store,
    supergraph: SupergraphState,
    fetch_graph: FetchGraph,
    step: Int,
) -> Bool:
    """Return True if the steps that a step waits for return each field of its
    input at its place, and run each time it does, as upstream
    `input_is_ready`."""
    ref data = fetch_graph.steps[step]
    var ancestors = List[Int]()
    var seen = List[Bool](length=len(fetch_graph.alive), fill=False)
    var stack: List[Int] = [step]
    while len(stack) > 0:
        for parent in fetch_graph.parent_steps(stack.pop()):
            if not seen[parent]:
                seen[parent] = True
                ancestors.append(parent)
                stack.append(parent)
    var last = len(data.response_path) - 1
    for index in range(len(data.input.types)):  # pragma: no branch
        # An entity call has an input type.
        var type_name = data.input.types[index]
        # A step with several types reads the input of each type under its own
        # type condition.
        var path = data.response_path.copy()
        if data.input.is_fetching_multiple_types():
            path = path.with_only_type_at(store, last, type_name)
        for item in store.children(data.input.sets[index]):  # pragma: no branch
            # A representation has at least a `__typename`.
            var wanted = store.new_set()
            store.append(wanted, store.copy_item(item))
            var same_subgraph = _abstract_typename(
                store, supergraph, type_name, wanted
            )
            var is_returned = False
            for ancestor in ancestors:  # pragma: no branch
                # The step waits at least for the step that covers.
                ref other = fetch_graph.steps[ancestor]
                if (
                    path.starts_with(other.response_path)
                    and (
                        not same_subgraph
                        or other.service_name == data.service_name
                    )
                    and other.runs_whenever(data)
                    and _returns_at(store, other, path, wanted)
                ):
                    is_returned = True
                    break
            if not is_returned:
                return False
    return True


def _depth(fetch_graph: FetchGraph, index: Int, mut depths: List[Int]) -> Int:
    """Return how many steps run one after another up to a step, and keep the
    answer."""
    if depths[index] == 0:
        var most = 0
        for parent in fetch_graph.parent_steps(index):
            most = max(most, _depth(fetch_graph, parent, depths))
        depths[index] = most + 1
    return depths[index]


def _abstract_typename(
    store: Store, supergraph: SupergraphState, type_name: Int, set: Int
) -> Bool:
    """Return True if a set asks for the `__typename` of a value that is not of
    an object type, as upstream `abstract_typename`."""
    var index = supergraph.definition(type_name)
    var item = store.items[set].first
    while item != NONE:
        var found = store.items[item]
        if found.kind == ItemKind.FRAGMENT:
            if _abstract_typename(store, supergraph, found.name, item):
                return True
        elif store.name(found.name) == "__typename":
            if supergraph.definitions[index].kind != DefinitionKind.OBJECT:
                return True
        elif found.first != NONE:
            var inner = supergraph.field_return_type_name(
                store, type_name, found.name
            )
            if inner == NONE or _abstract_typename(
                store, supergraph, inner, item
            ):
                return True
        item = found.next
    return False
