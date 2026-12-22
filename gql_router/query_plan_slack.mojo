# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Entity calls that move to a later wave, so that more of them share a request.

Port of Hive Router `0.6.2` `src/query_planner/planner/query_plan/slack.rs`.

A step runs in the first wave after its parents, but it can often run later
and the plan is no longer: up to the wave before its earliest child, or the
last wave. Entity calls to one subgraph in one wave become one request. So for
each subgraph, this module looks for calls whose windows meet, and puts them in
the earliest wave where they can all run. A call that would be alone stays
where it was. Calls that share a request already stay too, because a move would
only make them start later.

**Differences from upstream.** There is no cancellation token. When no subgraph
has two calls that can move, the module makes no schedule. The port has no
entity reuse, so no two calls have to stay apart for it.
"""

from gql_router.ast import NONE
from gql_router.federation_spec import OperationKind
from gql_router.fetch_step import FetchGraph
from gql_router.plan_conditions import RunsWhen
from gql_router.plan_nodes import step_runs_when
from gql_router.store import Store


def schedule_entity_batches(store: Store, fetch_graph: FetchGraph) -> List[Int]:
    """Return the wave of each step, by index, as upstream
    `schedule_entity_batches`.

    Args:
        store: The store with the selections.
        fetch_graph: The fetch graph.

    Returns:
        The waves, or an empty list when each step runs in its earliest wave.
    """
    var input = _SchedulingInput(store, fetch_graph)
    if len(input.movable) == 0:
        return List[Int]()
    var baseline = _Schedule(input, fetch_graph)
    var schedule = baseline.copy()
    for group in input.batch_order(baseline):  # pragma: no branch
        # There is a group that can move.
        _batch_group(input, fetch_graph, input.movable[group], schedule)
    # A move also moves what waits for it, and that can take the calls of other
    # subgraphs out of requests that they shared. When the moves do not save a
    # request in the end, the plan is better without them.
    if input.batch_cost_estimate(schedule) >= input.batch_cost_estimate(
        baseline
    ):
        return List[Int]()
    return schedule.earliest.copy()


def _batch_group(
    input: _SchedulingInput,
    fetch_graph: FetchGraph,
    steps: List[Int],
    mut schedule: _Schedule,
):
    """Move the calls to one subgraph to the waves where they share a request,
    as upstream `BatchCandidates::next_move` does with entity reuse off."""
    var consumed = List[Bool](length=len(steps), fill=False)
    while True:
        # The call that has to run first.
        var first = NONE
        for at in range(len(steps)):  # pragma: no branch
            # A group has at least two calls.
            if not consumed[at] and (
                first == NONE
                or (schedule.latest[steps[at]], steps[at])
                < (schedule.latest[steps[first]], steps[first])
            ):
                first = at
        if first == NONE:
            return
        # The calls left have a deadline at this one or later. So whether one
        # can run in that wave only depends on its earliest wave.
        var deadline = schedule.latest[steps[first]]
        var together = List[Int]()
        var wave = 0
        for at in range(len(steps)):  # pragma: no branch
            # A group has at least two calls.
            # A step can have a deadline before its earliest wave, when a move
            # pushed it past the wave it is pinned to.
            if at == first or (
                not consumed[at] and schedule.earliest[steps[at]] <= deadline
            ):
                consumed[at] = True
                together.append(steps[at])
                wave = max(wave, schedule.earliest[steps[at]])
        # There is nothing to gain when they all run in that wave already. This
        # is also so for a call that is alone.
        var moves = False
        for step in together:  # pragma: no branch
            # The first call is in it.
            if schedule.earliest[step] != wave:
                moves = True
                break
        if moves:
            for step in together:  # pragma: no branch
                # The first call is in it.
                schedule.pinned[step] = wave
            schedule.recompute_windows(input, fetch_graph)


struct _SchedulingInput(Movable):
    """The steps of a fetch graph, and the entity calls that can move, as
    upstream `SchedulingInput`."""

    var order: List[Int]
    """Every step but the root, the parents first."""
    var movable: List[List[Int]]
    """The calls that can move, by subgraph, for the ones
    with two calls or more. The calls are in `order`."""
    var class_of: List[Int]
    """By step, when the step runs: one class for each different `RunsWhen`,
    or `NONE` for a step that never runs."""
    var implied: List[List[Int]]
    """By class, the classes whose steps run each time its steps do, itself
    included."""

    def __init__(out self, store: Store, fetch_graph: FetchGraph):
        """Read a fetch graph."""
        self.order = _topological_order(fetch_graph)
        self.movable = List[List[Int]]()
        self.class_of = List[Int](length=len(fetch_graph.alive), fill=NONE)
        self.implied = List[List[Int]]()
        # Only the entity calls of a query move. Mutations keep their order,
        # and root fetches do not share requests.
        if fetch_graph.operation_kind != OperationKind.QUERY:
            return
        var groups = List[List[Int]]()
        for index in self.order:
            ref step = fetch_graph.steps[index]
            if (
                not step.is_entity_call()
                or len(step.context_producers) > 0
                or step.has_context_rewrites
            ):
                continue
            var is_known = False
            for at in range(len(groups)):
                ref other = fetch_graph.steps[groups[at][0]]
                if other.service_name == step.service_name:
                    groups[at].append(index)
                    is_known = True
                    break
            if not is_known:
                groups.append([index])
        # The ones with the most calls first. A group of one never moves.
        for group in groups:
            if len(group) < 2:
                continue
            var place = len(self.movable)
            while place > 0 and len(self.movable[place - 1]) < len(group):
                place -= 1
            self.movable.insert(place, group.copy())
        if len(self.movable) == 0:
            return
        var classes = List[RunsWhen]()
        for index in self.order:  # pragma: no branch
            # There is a group of calls.
            var runs_when = step_runs_when(store, fetch_graph.steps[index])
            if runs_when.is_never:
                continue
            var found = NONE
            for at in range(len(classes)):
                if classes[at] == runs_when:
                    found = at
                    break
            if found == NONE:
                found = len(classes)
                classes.append(runs_when^)
            self.class_of[index] = found
        for when in classes:
            var implied = List[Int]()
            for at in range(len(classes)):  # pragma: no branch
                # `when` is one of the classes.
                if when.implies(classes[at]):
                    implied.append(at)
            self.implied.append(implied^)

    def batch_cost_estimate(self, schedule: _Schedule) -> Int:
        """Return about how many requests the calls make: one for each subgraph
        and wave with calls."""
        var cost = 0
        for steps in self.movable:  # pragma: no branch
            # There is a group that can move.
            var waves = List[Int]()
            for step in steps:  # pragma: no branch
                # A group has at least two calls.
                if schedule.earliest[step] not in waves:
                    waves.append(schedule.earliest[step])
            cost += len(waves)
        return cost

    def batch_order(self, baseline: _Schedule) -> List[Int]:
        """Return the groups in the order to look at, as upstream
        `batch_order`: the one whose calls have to run first, then the one with
        the most calls. A call that cannot move does not count."""
        var out = List[Int]()
        var deadlines = List[Int]()
        for group in range(len(self.movable)):  # pragma: no branch
            # There is a group that can move.
            var deadline = Int.max
            for step in self.movable[group]:  # pragma: no branch
                # A group has at least two calls.
                if baseline.latest[step] > baseline.earliest[step]:
                    deadline = min(deadline, baseline.latest[step])
            # `movable` has the groups with the most calls first already.
            var place = len(out)
            while place > 0 and deadlines[place - 1] > deadline:
                place -= 1
            out.insert(place, group)
            deadlines.insert(place, deadline)
        return out^


struct _Schedule(Copyable, Movable):
    """When each step runs, by step index, as upstream `Schedule`."""

    var pinned: List[Int]
    """The wave that a step is moved to, or 0."""
    var earliest: List[Int]
    """The first wave that each step can run in."""
    var latest: List[Int]
    """The last wave that each step can run in without a longer plan."""

    def __init__(out self, input: _SchedulingInput, fetch_graph: FetchGraph):
        """Put each step in its earliest wave."""
        self.pinned = List[Int](length=len(fetch_graph.alive), fill=0)
        self.earliest = List[Int]()
        self.latest = List[Int]()
        self.recompute_windows(input, fetch_graph)

    def recompute_windows(
        mut self, input: _SchedulingInput, fetch_graph: FetchGraph
    ):
        """Compute the windows from the moves, as upstream
        `recompute_windows`."""
        var bound = len(fetch_graph.alive)
        self.earliest = List[Int](length=bound, fill=0)
        for index in input.order:  # pragma: no branch
            # There is a group of calls.
            var wave = self.pinned[index]
            for parent in fetch_graph.parent_steps(index):  # pragma: no branch
                # Each step but the root has a parent.
                if parent != fetch_graph.root_index:
                    wave = max(wave, self.earliest[parent] + 1)
            self.earliest[index] = wave
        # A step can go as late as the last wave of the steps that run each
        # time it does. A wave with only a step under `@include` or `@skip` may
        # not be there, and a call that moves into it would make the plan
        # longer when it is not.
        var class_last = List[Int](length=len(input.implied), fill=0)
        for index in input.order:  # pragma: no branch
            # There is a group of calls.
            var kind = input.class_of[index]
            if kind != NONE:
                class_last[kind] = max(class_last[kind], self.earliest[index])
        var last = 0
        for wave in class_last:
            last = max(last, wave)
        self.latest = List[Int](length=bound, fill=last)
        for index in reversed(input.order):  # pragma: no branch
            # There is a group of calls.
            var latest = self.earliest[index]
            if input.class_of[index] != NONE:
                for kind in input.implied[
                    input.class_of[index]
                ]:  # pragma: no branch
                    # A class implies itself.
                    latest = max(latest, class_last[kind])
            for child in fetch_graph.child_steps(index):
                latest = min(latest, max(self.latest[child] - 1, 0))
            if self.pinned[index] != 0:
                latest = min(latest, self.pinned[index])
            self.latest[index] = latest


def _topological_order(fetch_graph: FetchGraph) -> List[Int]:
    """Return every step but the root, the parents first, in the order of
    `petgraph` `toposort`."""
    var discovered = List[Bool](length=len(fetch_graph.alive), fill=False)
    var finished = List[Bool](length=len(fetch_graph.alive), fill=False)
    var out = List[Int]()
    for start in fetch_graph.step_indices():  # pragma: no branch
        # The graph has at least its root step.
        if discovered[start]:
            continue
        var stack: List[Int] = [start]
        while len(stack) > 0:
            var index = stack[len(stack) - 1]
            if not discovered[index]:
                discovered[index] = True
                for child in fetch_graph.child_steps(index):
                    if not discovered[child]:
                        stack.append(child)
            else:
                _ = stack.pop()
                if not finished[index]:
                    finished[index] = True
                    if index != fetch_graph.root_index:
                        out.append(index)
    out.reverse()
    return out^
