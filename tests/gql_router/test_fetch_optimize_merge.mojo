# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the merge passes of the fetch graph optimizer.

Hive Router `0.6.2` `query_planner/planner/fetch/
optimize/` (`merge_passthrough_child.rs`, `merge_children_with_parents.rs`,
`merge_siblings.rs`, `merge_without_delaying_children.rs`, `deduplicate_and_prune_fetch_steps.rs`
and `turn_mutations_into_sequence.rs`) has no tests of its own; its query
plan tests cover it. Each test here checks one rule on a fetch graph built
by hand.
"""

from _fetch_steps import entity_step, noop_root, path, root_step, selections
from gql_router.ast import NONE, Cond
from gql_router.federation_spec import OperationKind
from gql_router.fetch_optimize_merge import (
    can_merge_passthrough_child,
    deduplicate_and_prune_fetch_steps,
    drop_passthrough_steps,
    merge_children_with_parents,
    merge_siblings,
    perform_passthrough_child_merge,
    turn_mutations_into_sequence,
)
from gql_router.fetch_step import FetchGraph, FetchStepFlags
from gql_router.selection_set import set_text
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def test_passthrough_child_needs_this_one_parent() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var parent = graph.add_step(
        root_step(store, "s", "{ a { __typename id } }")
    )
    var other = graph.add_step(root_step(store, "s", "{ b }"))
    var child = graph.add_step(
        entity_step(
            store,
            "s",
            path(store, ["a"]),
            selections(store, ["Book"], ["{ __typename id }"]),
            selections(store, ["Book"], ["{ __typename id }"]),
        )
    )
    _ = graph.connect(root, parent)
    _ = graph.connect(root, other)
    _ = graph.connect(other, child)
    assert_false(can_merge_passthrough_child(store, graph, child, child))
    assert_false(can_merge_passthrough_child(store, graph, parent, child))
    # A merge also gives the child's other parents to the parent.
    _ = graph.connect(parent, child)
    perform_passthrough_child_merge(store, parent, child, graph)
    assert_false(graph.contains_step(child))
    assert_true(graph.find_edge(other, parent) != NONE)


def test_a_conditional_passthrough_child_of_several_types() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var steps = List[Int]()
    for condition in [Cond.none(), Cond(store.sym("x"), NONE)]:
        var keys: List[String] = ["{ __typename id }", "{ __typename id }"]
        steps.append(
            graph.add_step(
                entity_step(
                    store,
                    "s",
                    path(store, ["a"]),
                    selections(store, ["Book", "Movie"], keys),
                    selections(store, ["Book", "Movie"], keys),
                    condition,
                )
            )
        )
    _ = graph.connect(root, steps[0])
    _ = graph.connect(steps[0], steps[1])
    perform_passthrough_child_merge(store, steps[0], steps[1], graph)
    assert_false(graph.contains_step(steps[1]))
    ref output = graph.steps[steps[0]].output
    assert_equal(len(output.types), 2)
    for set in output.sets:
        assert_equal(set_text(store, set), "{__typename id}")


def _drops_passthrough(change: Int) raises -> Bool:
    """Return whether a step with two parents, which only returns its input,
    goes. A change from 1 on gives it another use."""
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var left = graph.add_step(root_step(store, "a"))
    var right = graph.add_step(root_step(store, "b"))
    var key = selections(store, ["Book"], ["{ __typename id }"])
    var middle = entity_step(
        store, "s", path(store, ["a"]), key.copy(), key.copy()
    )
    middle.id = 7
    var last = entity_step(store, "t", path(store, ["a"]), key.copy(), key^)
    if change == 1:
        middle.has_input_rewrites = True
    elif change == 2:
        middle.has_output_rewrites = True
    elif change == 3:
        middle.has_context_rewrites = True
    elif change == 4:
        middle.context_producers = [3]
    elif change == 5:
        middle.flags = FetchStepFlags.USED_FOR_TYPE_CONDITION
    elif change == 6:
        last.context_producers = [7]
    var middle_index = graph.add_step(middle^)
    var last_index = graph.add_step(last^)
    _ = graph.connect(root, left)
    _ = graph.connect(root, right)
    _ = graph.connect(left, middle_index)
    _ = graph.connect(right, middle_index)
    _ = graph.connect(middle_index, last_index)
    drop_passthrough_steps(store, graph)
    var is_gone = not graph.contains_step(middle_index)
    assert_equal(graph.find_edge(left, last_index) != NONE, is_gone)
    assert_equal(graph.find_edge(right, last_index) != NONE, is_gone)
    return is_gone


def test_only_a_plain_passthrough_step_is_dropped() raises:
    assert_true(_drops_passthrough(0))
    for change in range(1, 7):
        assert_false(_drops_passthrough(change), String(change))


def test_siblings_merge_in_mutation_order() raises:
    # The children come in the order 2, 1, 0. The fields of position 1 and 2
    # go to the same subgraph, so the later one goes into the earlier one.
    var store = Store()
    var graph = FetchGraph(OperationKind.MUTATION)
    var root = noop_root(graph)
    var steps = List[Int]()
    for position in range(3):
        steps.append(
            graph.add_step(
                root_step(
                    store,
                    "a" if position == 0 else "b",
                    "{ f" + String(position) + " }",
                    position=position,
                )
            )
        )
        _ = graph.connect(root, steps[position])
    assert_equal(graph.child_steps(root)[0], steps[2])
    merge_siblings(store, graph)
    assert_true(graph.contains_step(steps[0]))
    assert_true(graph.contains_step(steps[1]))
    assert_false(graph.contains_step(steps[2]))
    assert_equal(graph.steps[steps[1]].output.text(store), "{f1 f2}")


def test_children_merge_checks_each_pair_again() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var parent = graph.add_step(root_step(store, "s", "{ a }"))
    var first = root_step(store, "s", "{ b }")
    first.input = selections(store, ["Query"], ["{ f(a: 1) }"])
    var second = root_step(store, "s", "{ c }")
    second.input = selections(store, ["Query"], ["{ f(a: 2) }"])
    var first_index = graph.add_step(first^)
    var second_index = graph.add_step(second^)
    _ = graph.connect(root, parent)
    _ = graph.connect(parent, second_index)
    _ = graph.connect(parent, first_index)
    merge_children_with_parents(store, graph)
    # The first child's input now conflicts with the second one's.
    assert_false(graph.contains_step(first_index))
    assert_true(graph.contains_step(second_index))


def test_sibling_merge_checks_each_pair_again() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var a = root_step(store, "s", "{ a }")
    a.input = selections(store, ["Query"], ["{ f(a: 1) }"])
    var b = root_step(store, "s", "{ b }")
    b.input = selections(store, ["Query"], ["{ g }"])
    var c = root_step(store, "s", "{ c }")
    c.input = selections(store, ["Query"], ["{ f(a: 2) }"])
    var a_index = graph.add_step(a^)
    var b_index = graph.add_step(b^)
    var c_index = graph.add_step(c^)
    _ = graph.connect(root, c_index)
    _ = graph.connect(root, b_index)
    _ = graph.connect(root, a_index)
    merge_siblings(store, graph)
    assert_false(graph.contains_step(b_index))
    assert_true(graph.contains_step(c_index))


def test_prune_removes_an_empty_leaf() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.QUERY)
    var root = noop_root(graph)
    var full = graph.add_step(root_step(store, "s", "{ a }"))
    var empty = root_step(store, "s")
    empty.output = selections(store, ["Query"], ["{ a }"])
    store.clear(empty.output.sets[0])
    var empty_index = graph.add_step(empty^)
    _ = graph.connect(root, full)
    _ = graph.connect(root, empty_index)
    # A step with fields but no parent and no child goes too.
    var orphan = graph.add_step(root_step(store, "s", "{ b }"))
    deduplicate_and_prune_fetch_steps(store, graph)
    assert_false(graph.contains_step(orphan))
    assert_true(graph.contains_step(full))
    assert_false(graph.contains_step(empty_index))


def test_mutation_without_a_field_position_raises() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.MUTATION)
    var root = noop_root(graph)
    _ = graph.connect(root, graph.add_step(root_step(store, "a")))
    var message = String()
    try:
        turn_mutations_into_sequence(graph)
    except e:
        message = String(e)
    assert_equal(
        message, "Expected a FetchStep with Mutation to have its order defined"
    )


def test_mutation_groups() raises:
    var store = Store()
    var graph = FetchGraph(OperationKind.MUTATION)
    var root = noop_root(graph)
    var first = graph.add_step(root_step(store, "a", position=0))
    var mixed_b = graph.add_step(root_step(store, "b", position=1))
    var mixed_c = graph.add_step(root_step(store, "c", position=1))
    var third = graph.add_step(root_step(store, "c", position=2))
    var fourth = graph.add_step(root_step(store, "c", position=3))
    var fourth_too = graph.add_step(root_step(store, "c", "{ b }", position=3))
    var shared = graph.add_step(root_step(store, "d"))
    # The root's children come newest first: positions 0, 1, 1, 2, 3.
    _ = graph.connect(root, fourth_too)
    _ = graph.connect(root, fourth)
    _ = graph.connect(root, third)
    _ = graph.connect(root, mixed_c)
    _ = graph.connect(root, mixed_b)
    _ = graph.connect(root, first)
    # The only leaf after the first field is reached from the next group
    # too, so the next group does not wait for it.
    _ = graph.connect(first, shared)
    _ = graph.connect(mixed_b, shared)
    turn_mutations_into_sequence(graph)
    assert_true(graph.find_edge(root, mixed_b) != NONE)
    # The fields of one subgraph run one after another.
    assert_true(graph.find_edge(third, fourth) != NONE)
    assert_equal(graph.find_edge(root, fourth), NONE)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
