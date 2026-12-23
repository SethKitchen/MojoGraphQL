# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""When a fetch runs, ported from the tests of Hive Router `0.6.2`
`query_planner/planner/plan_nodes/conditions.rs`."""

from gql_router.ast import NONE
from gql_router.normalize import selection_set_from_text
from gql_router.plan_conditions import (
    ConditionGroup,
    RunsWhen,
    any_of,
    display_run_if,
    run_if,
)
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _group(
    mut store: Store, include_if: List[String], skip_if: List[String]
) -> ConditionGroup:
    """Return a group from variable names, as upstream `group`."""
    var out = ConditionGroup()
    for name in include_if:
        _ = out.add(store, NONE, store.sym(name))
    for name in skip_if:
        _ = out.add(store, store.sym(name), NONE)
    return out^


def _run_if_text(
    mut store: Store, around: ConditionGroup, query: String
) raises -> String:
    """Return when a set runs, or `always` or `never`."""
    var found = run_if(store, around, [selection_set_from_text(store, query)])
    if not found:
        return "always"
    if len(found.value()) == 0:
        return "never"
    return display_run_if(store, found.value())


def test_nothing_asks_for_no_sets() raises:
    var store = Store()
    var found = run_if(store, ConditionGroup(), List[Int]())
    assert_true(Bool(found))
    assert_equal(len(found.value()), 0)


def test_a_smaller_group_covers_a_bigger_one() raises:
    var store = Store()
    var a = _group(store, ["a"], [])
    var both = _group(store, ["a", "b"], [])
    assert_true(any_of(store, [both.copy(), a.copy()]) == [a.copy()])
    assert_equal(len(any_of(store, [])), 0)
    assert_true(a.covers(both))
    assert_false(both.covers(a))
    assert_false(_group(store, [], ["a"]).covers(a))
    assert_true(ConditionGroup().covers(a))


def test_a_fetch_runs_when_any_of_its_fields_is_asked_for() raises:
    var store = Store()
    var output = String(
        "{ ... on T @include(if: $a) { x } ... on T @skip(if: $b)"
        " { ... on T @include(if: $c) { y } } }"
    )
    var none = ConditionGroup()
    assert_equal(_run_if_text(store, none, output), "$a || ($c && !$b)")
    # Under `@include(if: $a)`, the first one runs whenever the fetch can.
    var with_a = _group(store, ["a"], [])
    assert_equal(_run_if_text(store, with_a, output), "$a")
    # Under `@skip(if: $a)`, only the second one can.
    var without_a = _group(store, [], ["a"])
    assert_equal(_run_if_text(store, without_a, output), "$c && !$a && !$b")
    # A field with no condition always runs.
    var plain = String("{ x ... on T @include(if: $a) { y } }")
    assert_equal(_run_if_text(store, none, plain), "always")
    assert_equal(_run_if_text(store, with_a, plain), "$a")
    var nested = String("{ ... on T { x } }")
    assert_equal(_run_if_text(store, none, nested), "always")
    # `@include(if: $a) @skip(if: $a)` never does.
    assert_equal(
        _run_if_text(store, none, "{ x @include(if: $a) @skip(if: $a) }"),
        "never",
    )
    assert_equal(
        _run_if_text(store, without_a, "{ x @include(if: $a) }"), "never"
    )
    assert_equal(_run_if_text(store, with_a, "{ x @skip(if: $a) }"), "never")


def test_groups_are_sorted_by_name() raises:
    # Upstream sorts the variables of a group, and the groups.
    var store = Store()
    var groups = any_of(
        store,
        [
            _group(store, ["d"], ["f"]),
            _group(store, ["d"], ["e"]),
            _group(store, ["c", "b", "c"], []),
            _group(store, ["b"], ["z"]),
            _group(store, ["a"], []),
            _group(store, [], ["g"]),
        ],
    )
    assert_equal(
        display_run_if(store, groups),
        "!$g || $a || ($b && !$z) || ($b && $c) || ($d && !$e) || ($d && !$f)",
    )


def test_a_fetch_implies_another_one() raises:
    var store = Store()
    var always = RunsWhen(None)
    var never = RunsWhen(Optional(List[ConditionGroup]()))
    var with_a = RunsWhen(
        Optional[List[ConditionGroup]]([_group(store, ["a"], [])])
    )
    var with_a_or_b = RunsWhen(
        Optional[List[ConditionGroup]](
            [_group(store, ["a"], []), _group(store, ["b"], [])]
        )
    )
    assert_true(never.is_never)
    assert_false(always.is_never)
    assert_true(never.implies(with_a))
    assert_false(with_a.implies(never))
    assert_true(with_a.implies(always))
    assert_false(always.implies(with_a))
    assert_true(with_a.implies(with_a_or_b))
    assert_false(with_a_or_b.implies(with_a))
    assert_true(with_a_or_b == with_a_or_b.copy())
    assert_false(with_a == with_a_or_b)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
