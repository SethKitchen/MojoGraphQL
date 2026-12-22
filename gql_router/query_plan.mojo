# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The query plan of a fetch graph.

Port of Hive Router `0.6.2`
`query_planner/planner/query_plan.rs`: the fetch steps run
in waves. A wave holds every step whose parents have run. One step is a
node of the sequence; more steps are a `Parallel` node.

**Differences from upstream.** There is no cancellation token: a plan
cannot be cancelled while it is built. Upstream panics on an in-degree
error; this port raises `Error` with the same text.
"""

from gql_router.ast import NONE
from gql_router.fetch_step import FetchGraph, QueryPlannerOptions
from gql_router.plan_nodes import (
    PlanNodeKind,
    QueryPlan,
    finish_drafts,
    plan_node_from_fetch_step,
)
from gql_router.query_plan_optimize import optimize_parallel_node
from gql_router.query_plan_slack import schedule_entity_batches
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState


struct InDegree(Movable):
    """The parents of each step that have not run yet, as upstream
    `InDegree`."""

    var state: List[Int]
    """The in-degree of each step slot, or `NONE` for a step the root
    does not reach."""

    def __init__(out self, fetch_graph: FetchGraph) raises:
        """Count the parents of each step the root reaches, without the
        root itself.

        Args:
            fetch_graph: The fetch graph.

        Raises:
            Error: `Root fetch is missing` when the graph has no root.
        """
        var root_index = fetch_graph.root_index
        if root_index == NONE:
            raise Error("Root fetch is missing")
        self.state = List[Int](length=len(fetch_graph.alive), fill=NONE)
        var order = fetch_graph.bfs_order(root_index)
        var index = 0
        while index < len(order):
            var step = order[index]
            index += 1
            var count = 0
            for parent in fetch_graph.parent_steps(step):
                if parent != root_index:
                    count += 1
            self.state[step] = count

    def mark_as_processed(mut self, fetch_graph: FetchGraph, index: Int) raises:
        """Count one parent less for each child of a step, as upstream
        `mark_as_processed`.

        Args:
            fetch_graph: The fetch graph.
            index: The step that ran.

        Raises:
            Error: When a child has no record, or no parent left.
        """
        for child in fetch_graph.child_steps(index):
            var current = self.state[child]
            if current == NONE:
                raise Error(
                    "Attempt to decrease an in-degree of a non-existing step"
                )
            if current == 0:
                raise Error("In-degree was 0")
            self.state[child] = current - 1

    def is_fulfilled(self, child_index: Int) raises -> Bool:
        """Return True if every parent of a step has run, as upstream
        `is_fulfilled`.

        Args:
            child_index: The step.

        Returns:
            Whether its in-degree is 0.

        Raises:
            Error: `In-degree record missing` for a step with no record.
        """
        if self.state[child_index] == NONE:
            raise Error("In-degree record missing")
        return self.state[child_index] == 0


def build_query_plan_from_fetch_graph(
    mut store: Store,
    fetch_graph: FetchGraph,
    state: SupergraphState,
    options: QueryPlannerOptions = QueryPlannerOptions.default(),
) raises -> QueryPlan:
    """Build the query plan of an optimized fetch graph, as upstream
    `build_query_plan_from_fetch_graph`.

    Args:
        store: The store with the selections.
        fetch_graph: The fetch graph.
        state: The supergraph.
        options: The planner options.

    Returns:
        The plan, with the entity calls of a wave in batches.

    Raises:
        Error: The upstream `QueryPlanError` texts, such as `Root fetch is
            missing`, `Failed to build a plan` and `Internal Error: Cycle
            detected`.
    """
    var root_index = fetch_graph.root_index
    if root_index == NONE:
        raise Error("Root fetch is missing")
    var in_degrees = InDegree(fetch_graph)
    # The steps of the next wave.
    var queue = List[Int]()
    var planned_nodes_count = 0
    for child_index in fetch_graph.child_steps(root_index):
        if in_degrees.is_fulfilled(child_index):
            queue.append(child_index)
        else:
            raise Error(
                "Internal Error: Root's child ("
                + String(child_index)
                + ") has more than one parent"
            )
    var plan = QueryPlan()
    var overall_plan_sequence = List[Int]()
    # The wave each step runs in, when some run later than their parents need.
    var assigned_waves = List[Int]()
    if options.merge_across_waves:
        assigned_waves = schedule_entity_batches(store, fetch_graph)
    # The steps that are ready but wait for a later wave, by wave.
    var later = List[List[Int]]()
    var waiting = 0
    var wave = 0
    while len(queue) > 0 or waiting > 0:
        if wave < len(later):
            waiting -= len(later[wave])
            queue.extend(later[wave].copy())
        var current_wave_nodes = List[Int]()
        var current = queue^
        queue = List[Int]()
        # The children come from the edges, and only a live step has edges,
        # so upstream's `Missing FetchStep` cannot happen here.
        for step_index in current:
            var node = plan_node_from_fetch_step(
                store, plan, fetch_graph.steps[step_index], state, options
            )
            if node:
                current_wave_nodes.append(node.value())
            planned_nodes_count += 1
            in_degrees.mark_as_processed(fetch_graph, step_index)
            for child_index in fetch_graph.child_steps(step_index):
                if child_index == root_index:
                    raise Error(
                        "Internal Error: Visited child step is a root step."
                        " It should not happen"
                    )
                if not in_degrees.is_fulfilled(child_index):
                    continue
                if (
                    len(assigned_waves) > 0
                    and assigned_waves[child_index] > wave + 1
                ):
                    while len(later) <= assigned_waves[child_index]:
                        later.append(List[Int]())
                    later[assigned_waves[child_index]].append(child_index)
                    waiting += 1
                else:
                    queue.append(child_index)
        wave += 1
        # The entity calls of a wave to one subgraph share a request.
        if len(current_wave_nodes) > 1:
            current_wave_nodes = optimize_parallel_node(
                store, plan, current_wave_nodes, state, options
            )
        # A wave is empty when none of its fetches would ever run.
        if len(current_wave_nodes) > 1:
            overall_plan_sequence.append(
                plan.add_list(PlanNodeKind.PARALLEL, current_wave_nodes^)
            )
        else:
            overall_plan_sequence.extend(current_wave_nodes^)
    var total_fetch_nodes = 0
    var indices = fetch_graph.step_indices()
    var at = 0
    while at < len(indices):
        if indices[at] != root_index:
            total_fetch_nodes += 1
        at += 1
    if planned_nodes_count != total_fetch_nodes:
        raise Error("Internal Error: Cycle detected")
    if len(overall_plan_sequence) == 0:
        if total_fetch_nodes == 0:
            raise Error("Failed to build a plan")
        # None of the fetches would ever run, so there is nothing to send.
        return plan^
    if len(overall_plan_sequence) == 1:
        plan.node = overall_plan_sequence[0]
    else:
        plan.node = plan.add_list(PlanNodeKind.SEQUENCE, overall_plan_sequence^)
    finish_drafts(store, plan, state, plan.node)
    return plan^
