# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the best combination of leaf paths.

Port of the test in Hive Router `0.6.2`
`src/query_planner/planner/best.rs`. The query plan tests in
`test_plan_*.mojo` cover the search. The other tests here cover the errors.
"""

from gql_router.ast import NONE, Cond
from gql_router.best import _added_by_merge, find_best_combination
from gql_router.federation_spec import OperationKind
from gql_router.graph import Graph
from gql_router.query_tree import (
    ContextRequirement,
    NodeContext,
    OperationPath,
    PlanSpace,
    TreeNode,
)
from gql_router.walker import ResolvedOperation
from std.testing import TestSuite, assert_equal, assert_raises


def _node(
    mut space: PlanSpace,
    graph: Graph,
    index: Int,
    var children: List[Int],
    var requirements: List[Int],
) -> Int:
    """Add a tree node with no edge."""
    return space.add_tree(
        graph,
        TreeNode(
            index,
            NONE,
            requirements^,
            children^,
            False,
            NONE,
            NONE,
            NONE,
            Cond.none(),
            NONE,
            NONE,
            0,
        ),
    )


def _leaf(mut space: PlanSpace, graph: Graph, index: Int) -> Int:
    return _node(space, graph, index, [], [])


def test_incremental_merge_cost_matches_full_tree_cost() raises:
    var space = PlanSpace()
    # The graph is only read for the cost of edges, and these nodes have none.
    var graph = Graph()
    var target_leaf = _leaf(space, graph, 2)
    var target_requirement = _leaf(space, graph, 3)
    var target_shared = _node(
        space, graph, 1, [target_leaf], [target_requirement]
    )
    var target = _node(space, graph, 0, [target_shared], [])

    var children: List[Int] = [_leaf(space, graph, 2), _leaf(space, graph, 4)]
    var requirements: List[Int] = [
        _leaf(space, graph, 3),
        _leaf(space, graph, 5),
    ]
    var source_shared = _node(space, graph, 1, children^, requirements^)
    var other = _leaf(space, graph, 6)
    var source = _node(space, graph, 0, [source_shared, other], [])
    # The source also has the part of a `@fromContext` argument.
    var value = _leaf(space, graph, 8)
    space.context_requirements.append(ContextRequirement(0, 0, 1, 1, 0, value))
    space.node_contexts.append(
        NodeContext([_leaf(space, graph, 7)], NONE, NONE, [0])
    )
    var node = space.trees[source].copy()
    node.context = 0
    source = space.add_tree(graph, node^)

    var current_cost = space.trees[target].cost
    var added_cost = _added_by_merge(space, graph, target, source)
    var merged = space.merge(graph, target, source)
    assert_equal(added_cost, space.trees[merged].cost - current_cost)


def test_no_leaf_fails() raises:
    var space = PlanSpace()
    var graph = Graph()
    with assert_raises(contains="Failed to build a plan"):
        _ = find_best_combination(
            space,
            graph,
            ResolvedOperation(
                OperationKind.QUERY,
                List[List[List[OperationPath]]](),
                List[Int](),
                List[List[List[List[OperationPath]]]](),
            ),
        )


def test_a_root_field_without_leaves_fails() raises:
    var space = PlanSpace()
    var graph = Graph()
    var groups = List[List[List[OperationPath]]]()
    groups.append(List[List[OperationPath]]())
    with assert_raises(contains="Failed to build a plan"):
        _ = find_best_combination(
            space,
            graph,
            ResolvedOperation(
                OperationKind.MUTATION,
                groups^,
                List[Int](),
                List[List[List[List[OperationPath]]]](),
            ),
        )


def test_a_leaf_without_paths_fails() raises:
    var space = PlanSpace()
    var graph = Graph()
    var leaves = List[List[OperationPath]]()
    leaves.append(List[OperationPath]())
    var groups = List[List[List[OperationPath]]]()
    groups.append(leaves^)
    with assert_raises(contains="Failed to build a plan"):
        _ = find_best_combination(
            space,
            graph,
            ResolvedOperation(
                OperationKind.QUERY,
                groups^,
                List[Int](),
                List[List[List[List[OperationPath]]]](),
            ),
        )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
