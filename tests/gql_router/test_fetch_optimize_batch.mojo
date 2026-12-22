# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the pass that batches entity calls by type condition.

`test_fetch_optimize.mojo` ports the tests of Hive Router `0.6.2`
`query_planner/planner/fetch/optimize/batch_multi_type.rs`.
The tests here check the other rules of that file on the `fetch_shapes`
supergraph and on fetch graphs built by hand.
"""

from _fetch_steps import entity_step, noop_root, path, root_step, selections
from _fixtures import fetch_shapes
from gql_language.parser import parse
from gql_router.ast import NONE, Cond
from gql_router.federation_spec import OperationKind
from gql_router.fetch_optimize_batch import (
    batch_multi_type,
    can_be_batched_with,
    merge_batched_response_paths,
    possible_types_at,
)
from gql_router.fetch_step import FetchGraph, FetchStepData
from gql_router.store import Store
from gql_router.supergraph_state import new_supergraph_state
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def test_possible_types_at() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var query = store.sym("Query")
    var nested = path(store, ["media", "@", "|Book", "shelf", "nope", "name"])
    assert_equal(len(possible_types_at(store, state, query, nested, 1)), 3)
    assert_equal(len(possible_types_at(store, state, query, nested, 2)), 3)
    assert_equal(len(possible_types_at(store, state, query, nested, 3)), 1)
    # A field that does not exist, and all below it, has no known type.
    assert_equal(len(possible_types_at(store, state, query, nested, 4)), 0)
    assert_equal(len(possible_types_at(store, state, query, nested, 5)), 0)
    # There is no such slot.
    assert_equal(len(possible_types_at(store, state, query, nested, 9)), 0)
    var root = path(store, [])
    assert_equal(len(possible_types_at(store, state, query, root, 1)), 0)
    # The types of a condition do not agree on the type of the field.
    var split = path(store, ["|Query|Book", "media"])
    assert_equal(len(possible_types_at(store, state, query, split, 1)), 0)
    var scalar = path(store, ["kind"])
    assert_equal(len(possible_types_at(store, state, query, scalar, 1)), 0)


def test_merge_batched_response_paths() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var me = path(store, ["a", "@", "|Book"])
    # The paths differ outside type conditions.
    var far = merge_batched_response_paths(
        store, me, path(store, ["b", "@", "|Movie"]), state, store.sym("Query")
    )
    assert_true(far == me)
    # With no possible types known, the joined type condition stays.
    var joined = merge_batched_response_paths(
        store, me, path(store, ["a", "@", "|Movie"]), state, store.sym("Query")
    )
    assert_equal(joined.text(store), "a.@.|[Book|Movie]")
    # Only one path has a type condition, or both have empty ones.
    var one = merge_batched_response_paths(
        store, me, path(store, ["a", "@"]), state, store.sym("Query")
    )
    assert_equal(one.text(store), "a.@")
    var empty = merge_batched_response_paths(
        store,
        path(store, ["a", "|"]),
        path(store, ["a", "|"]),
        state,
        store.sym("Query"),
    )
    assert_equal(empty.text(store), "a")
    # Two type conditions in a row keep the condition of the first one.
    var x = Cond(store.sym("x"), NONE)
    var stacked = merge_batched_response_paths(
        store,
        path(store, ["a", "|Book", "|Book"], x),
        path(store, ["a", "|Movie"], x),
        state,
        store.sym("Query"),
    )
    assert_equal(stacked.text(store), "a.|[Book|Movie] @skip(if: $x)")


def _entity(
    mut store: Store, service: String, names: List[String]
) raises -> FetchStepData:
    return entity_step(
        store,
        service,
        path(store, names),
        selections(store, ["Book"], ["{ __typename id }"]),
        selections(store, ["Book"], ["{ title }"]),
    )


def test_can_be_batched_with() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var book = _entity(store, "s", ["a", "@", "|Book"])
    assert_true(
        can_be_batched_with(
            store, state, book, _entity(store, "s", ["a", "@", "|Film"])
        )
    )
    assert_false(can_be_batched_with(store, state, book, root_step(store, "s")))
    assert_false(
        can_be_batched_with(
            store, state, root_step(store, "s"), root_step(store, "s")
        )
    )
    # The type conditions are at other places.
    assert_false(
        can_be_batched_with(
            store,
            state,
            _entity(store, "s", ["a", "|Book", "@"]),
            _entity(store, "s", ["|Book", "a", "@"]),
        )
    )
    # Two type conditions in a row.
    assert_false(
        can_be_batched_with(
            store,
            state,
            _entity(store, "s", ["a", "|Book", "|Book"]),
            _entity(store, "s", ["a", "|Film", "|Film"]),
        )
    )


def test_steps_that_ask_a_shared_type_for_other_fields_are_not_batched() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var left = _entity(store, "s", ["a", "@", "|Book"])
    var types: List[List[String]] = [["Book", "Movie"], ["Media"], ["Media"]]
    var fields: List[List[String]] = [
        ["{ title }", "{ length }"],
        ["{ id }"],
        ["{ title }"],
    ]
    for index in range(len(types)):
        var right = _entity(store, "s", ["a", "@", "|Movie"])
        right.output = selections(store, types[index], fields[index])
        # A book is a `Media` too, and would get the `id` that only the other
        # side asks for.
        assert_equal(can_be_batched_with(store, state, left, right), index != 1)


def test_batch_multi_type_needs_the_root_type() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var graph = FetchGraph(OperationKind.MUTATION)
    _ = noop_root(graph)
    var message = String()
    try:
        batch_multi_type(store, state, graph)
    except e:
        message = String(e)
    assert_equal(
        message,
        "Internal Error: Root type not found for operation kind: 'mutation'",
    )


def _batched(condition_name: String, expected: String) raises -> List[Bool]:
    """Batch four calls, where the last one also depends on the second one.
    Check the path of the first call, and return which calls are left."""
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var x = Cond.none()
    if condition_name:
        x = Cond(store.sym(condition_name), NONE)
    var steps = List[Int]()
    for name in ["Book", "Film", "Song", "Album"]:
        var step = entity_step(
            store,
            "s",
            path(store, ["a", "@", "|" + name]),
            selections(store, [name], ["{ __typename id }"]),
            selections(store, [name], ["{ title }"]),
            x,
        )
        steps.append(graph.add_step(step^))
    # The children of the root come newest first.
    var at = len(steps) - 1
    while at >= 0:
        _ = graph.connect(root, steps[at])
        at -= 1
    # The last call also depends on the second one.
    _ = graph.connect(steps[1], steps[3])
    batch_multi_type(store, state, graph)
    ref batched = graph.steps[steps[0]]
    assert_equal(batched.response_path.text(store), expected)
    # A condition moves into the output of each type.
    assert_false(batched.condition.is_some())
    var left = List[Bool]()
    for step in steps:
        left.append(graph.contains_step(step))
    return left^


def test_batch_multi_type_skips_merged_and_related_pairs() raises:
    assert_true(
        _batched("", "a.@.|[Book|Film|Song]") == [True, False, False, True]
    )


def test_batch_multi_type_does_not_widen_a_conditional_call() raises:
    # The condition of the first two calls is in their output after the
    # merge, so the merged call runs when the song has no input. The song and
    # the album still have the same condition.
    assert_true(_batched("x", "a.@.|[Book|Film]") == [True, False, True, False])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
