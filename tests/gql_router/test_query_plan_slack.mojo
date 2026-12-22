# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Entity calls that move to a later wave, ported from the tests of Hive
Router `0.6.2` `query_planner/planner/query_plan/slack.rs`.

The port has no entity reuse and no cancellation token, so the upstream tests
of those two are not here.
"""

from _fetch_steps import entity_step, noop_root, path, selections
from gql_router.ast import NONE, Cond
from gql_router.federation_spec import OperationKind
from gql_router.fetch_step import FetchGraph, FetchStepSelections
from gql_router.query_plan_slack import (
    _batch_group,
    _Schedule,
    _SchedulingInput,
    _topological_order,
    schedule_entity_batches,
)
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_true


@fieldwise_init
struct _Call(Copyable, Movable):
    """One entity call of a test graph."""

    var name: String
    """The name, such as `a1`."""
    var subgraph: String
    """The name without its number."""
    var step: Int
    """The step index."""
    var after: List[String]
    """The calls it waits for."""


struct _Calls(Movable):
    """A fetch graph made of named entity calls, as upstream `call_graph`.

    One call per line: `name after parent, parent`. The subgraph is the name
    without its number, so `a1` and `a2` are calls to `a`. A call without
    `after` runs right after the root. `if v` at the end puts the call under `@include(if: $v)`.
    """

    var store: Store
    """The store."""
    var graph: FetchGraph
    """The graph."""
    var calls: List[_Call]
    """The calls, in order."""

    def __init__(out self, text: String, kind: OperationKind) raises:
        self.store = Store()
        self.graph = FetchGraph(kind)
        self.calls = List[_Call]()
        var root = noop_root(self.graph)
        for raw in text.split("\n"):
            var line = String(raw.strip())
            if line == "":
                continue
            var condition = Cond.none()
            if " if " in line:
                var parts = line.split(" if ")
                condition = Cond(NONE, self.store.sym(parts[1]))
                var call = String(parts[0])
                line = call^
            var after = List[String]()
            if " after " in line:
                var parts = line.split(" after ")
                for parent in parts[1].split(", "):
                    after.append(String(parent))
                var call = String(parts[0])
                line = call^
            var subgraph = String(line.rstrip("0123456789"))
            var input = FetchStepSelections.new(self.store, self.store.sym("T"))
            var output = selections(self.store, ["T"], ["{ __typename }"])
            var data = entity_step(
                self.store,
                subgraph,
                path(self.store, []),
                input^,
                output^,
                condition,
            )
            var step = self.graph.add_step(data^)
            if len(after) == 0:
                _ = self.graph.connect(root, step)
            for parent in after:
                for call in self.calls:
                    if call.name == parent:
                        _ = self.graph.connect(call.step, step)
            self.calls.append(_Call(line, subgraph, step, after^))

    def requests(self, waves: List[Int]) -> String:
        """Return one line per request, in the order they can start: the calls
        to one subgraph in one wave, and the calls it waits for, as upstream
        `format_requests`."""
        var lines = List[String]()
        var last = 0
        for wave in waves:
            last = max(last, wave)
        for wave in range(last + 1):
            var done = List[String]()
            for first in self.calls:
                if waves[first.step] != wave or first.subgraph in done:
                    continue
                done.append(first.subgraph)
                var names = List[String]()
                var after = List[String]()
                for call in self.calls:
                    if (
                        waves[call.step] != wave
                        or call.subgraph != first.subgraph
                    ):
                        continue
                    names.append(call.name)
                    for parent in call.after:
                        if parent not in after:
                            after.append(parent)
                var line = String(" ").join(names)
                if len(after) > 0:
                    line += " after " + String(" ").join(after)
                lines.append(line)
        return String("\n").join(lines)

    def baseline(self) -> List[Int]:
        """Return the earliest wave of each step."""
        var input = _SchedulingInput(self.store, self.graph)
        return _Schedule(input, self.graph).earliest.copy()


def _schedule(
    text: String, kind: OperationKind = OperationKind.QUERY
) raises -> String:
    """Schedule the calls and show the requests they end up in."""
    var calls = _Calls(text, kind)
    var waves = schedule_entity_batches(calls.store, calls.graph)
    if len(waves) == 0:
        waves = calls.baseline()
    return calls.requests(waves)


def _assert_falls_back(text: String, moved: String, result: String) raises:
    """Check the requests after the moves, and that the calls end up in the
    waves they started in, as upstream `fallback_schedules`."""
    var calls = _Calls(text, OperationKind.QUERY)
    var input = _SchedulingInput(calls.store, calls.graph)
    var baseline = _Schedule(input, calls.graph)
    var schedule = baseline.copy()
    for group in input.batch_order(baseline):
        _batch_group(input, calls.graph, input.movable[group], schedule)
    assert_equal(
        String(input.batch_cost_estimate(schedule))
        + "\n"
        + calls.requests(schedule.earliest),
        moved,
    )
    assert_equal(len(schedule_entity_batches(calls.store, calls.graph)), 0)
    assert_equal(
        String(input.batch_cost_estimate(baseline))
        + "\n"
        + calls.requests(baseline.earliest),
        result,
    )


# Upstream counts each subgraph here. This port counts only the subgraphs with
# two calls or more, because the other ones cost the same in both schedules.
def test_falls_back_when_batch_cost_doesnt_drop() raises:
    _assert_falls_back(
        """
        c1
        x
        a1 after c1
        a2 after x
        a3 after x
        b1 after c1
        b2 after x
        b3 after x
        c2 after x
        d after a2
        """,
        (
            "4\nx\nc1 c2 after x\na2 a3 after x\na1 after c1\n"
            "b1 b2 b3 after c1 x\nd after a2"
        ),
        (
            "4\nc1\nx\na1 a2 a3 after c1 x\nb1 b2 b3 after c1 x\n"
            "c2 after x\nd after a2"
        ),
    )


def test_falls_back_when_batch_cost_increases() raises:
    _assert_falls_back(
        """
        c1
        x
        a1 after c1
        a2 after x
        a3 after x
        b1 after c1
        b2 after x
        b3 after x
        c2 after x
        c3 after x
        c4 after x
        d1 after a2
        d2 after b2
        """,
        (
            "6\nx\nc1 c2 c3 c4 after x\na2 a3 after x\nb2 b3 after x\n"
            "a1 after c1\nb1 after c1\nd1 d2 after a2 b2"
        ),
        (
            "5\nc1\nx\na1 a2 a3 after c1 x\nb1 b2 b3 after c1 x\n"
            "c2 c3 c4 after x\nd1 d2 after a2 b2"
        ),
    )


def test_keeps_the_waves_when_moves_save_no_request() raises:
    _assert_falls_back(
        """
        c1
        x
        a1 after c1
        a2 after x
        a3 after x
        c2 after x
        d after a2
        """,
        "3\nx\nc1 c2 after x\na2 a3 after x\na1 after c1\nd after a2",
        "3\nc1\nx\na1 a2 a3 after c1 x\nc2 after x\nd after a2",
    )


def test_a_call_that_cant_move_doesnt_decide_which_subgraph_goes_first() raises:
    assert_equal(
        _schedule(
            """
        c0
        d0 after c0
        d1 after d0
        d2
        c1 after c0
        c2 after d2
        """
        ),
        "c0\nd0 d2 after c0\nd1 after d0\nc1 c2 after c0 d2",
    )


def test_a_call_that_waits_for_one_step_in_two_ways() raises:
    # `c1` waits for `a1`, and for `b1` that waits for `a1`. The order has it
    # one time.
    var calls = _Calls(
        """
        a1
        b1 after a1
        c1 after a1
        """,
        OperationKind.QUERY,
    )
    for call in calls.calls:
        if call.name == "b1":
            _ = calls.graph.connect(call.step, calls.calls[2].step)
    assert_equal(
        _topological_order(calls.graph),
        [calls.calls[0].step, calls.calls[1].step, calls.calls[2].step],
    )


def test_calls_of_a_mutation_dont_move() raises:
    var calls = String("a1\nx\na2 after x")
    assert_equal(_schedule(calls), "x\na1 a2 after x")
    assert_equal(_schedule(calls, OperationKind.MUTATION), "a1\nx\na2 after x")


def test_a_call_does_not_move_to_a_wave_that_may_not_be_there() raises:
    # Without `$v`, `a2` does not run, and a move of `a1` to its wave would
    # make the plan longer.
    assert_equal(_schedule("a1\nx\na2 after x if v"), "a1\nx\na2 after x")
    # A call that runs only when the later wave does can move there.
    assert_equal(_schedule("a1 if v\nx\na2 after x if v"), "x\na1 a2 after x")


def test_a_call_with_a_context_or_a_step_that_never_runs_stays() raises:
    var calls = _Calls("a1\nx\na2 after x", OperationKind.QUERY)
    calls.graph.steps[calls.calls[0].step].context_producers = [1]
    assert_equal(len(schedule_entity_batches(calls.store, calls.graph)), 0)
    calls.graph.steps[calls.calls[0].step].context_producers = []
    calls.graph.steps[calls.calls[0].step].has_context_rewrites = True
    assert_equal(len(schedule_entity_batches(calls.store, calls.graph)), 0)
    calls.graph.steps[calls.calls[0].step].has_context_rewrites = False
    assert_true(len(schedule_entity_batches(calls.store, calls.graph)) > 0)
    # `a2` never runs, so its wave does not count.
    var never = calls.store.sym("v")
    calls.graph.steps[calls.calls[2].step].condition = Cond(never, never)
    assert_equal(len(schedule_entity_batches(calls.store, calls.graph)), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
