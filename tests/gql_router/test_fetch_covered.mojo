# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The steps for `@requires` that fetch nothing new, ported from the tests of
Hive Router `0.6.2` `query_planner/planner/fetch/fetch_graph.rs`."""

from _fetch_steps import entity_step, noop_root, path, root_step, selections
from _fixtures import group_key_resolvable
from gql_language.parser import parse
from gql_router.ast import NONE, Cond
from gql_router.federation_spec import OperationKind
from gql_router.fetch_covered import (
    _abstract_typename,
    _input_is_ready,
    drop_covered_requirement_steps,
)
from gql_router.fetch_step import (
    FetchGraph,
    FetchStepData,
    FetchStepFlags,
    FetchStepSelections,
)
from gql_router.normalize import selection_set_from_text
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState, new_supergraph_state
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _media_step(
    mut store: Store,
    service: String,
    types: List[String],
    input: String,
    output: String,
) raises -> FetchStepData:
    """Return an entity call at `media.@|[types]`, with one input and one
    output for each type."""
    var inputs = List[String]()
    var outputs = List[String]()
    for _ in types:
        inputs.append(input)
        outputs.append(output)
    var condition = String()
    for name in types:
        condition += "|" + name
    var at = path(store, ["media", "@", condition])
    var read = selections(store, types, inputs)
    var asked = selections(store, types, outputs)
    return entity_step(store, service, at^, read^, asked^)


def test_input_is_ready_only_with_the_key_of_every_type() raises:
    # A step for `Book` and `Movie` reads the key of each one under its own
    # type: the key of `Book` in a step before it does not make the key of
    # `Movie` ready, not even with the same `id` field.
    var store = Store()
    var supergraph = new_supergraph_state(
        store, parse(group_key_resolvable.sdl())
    )
    var outputs: List[String] = [
        "{ media { ... on Book { __typename id } } }",
        (
            "{ media { ... on Book { __typename id }"
            " ... on Movie { __typename id } } }"
        ),
    ]
    for index in range(2):
        var graph = FetchGraph(OperationKind.QUERY)
        var parent = graph.add_step(root_step(store, "a", outputs[index]))
        var child = graph.add_step(
            _media_step(
                store,
                "b",
                ["Book", "Movie"],
                "{ __typename id }",
                "{ title }",
            )
        )
        _ = graph.connect(parent, child)
        assert_equal(
            _input_is_ready(store, supergraph, graph, child), index == 1
        )


def test_input_is_ready_only_from_a_step_that_runs_whenever_it_does() raises:
    # One under `@skip(if: $s)` covers a step under the same, not one without
    # it. One without any covers both.
    var store = Store()
    var supergraph = new_supergraph_state(
        store, parse(group_key_resolvable.sdl())
    )
    var skip = Cond(store.sym("s"), NONE)
    for parent_is_gated in [False, True]:
        for child_is_gated in [False, True]:
            var graph = FetchGraph(OperationKind.QUERY)
            var parent = graph.add_step(
                root_step(
                    store, "a", "{ media { ... on Book { __typename id } } }"
                )
            )
            var child = graph.add_step(
                _media_step(
                    store, "b", ["Book"], "{ __typename id }", "{ title }"
                )
            )
            if parent_is_gated:
                graph.steps[parent].gated_by = [skip]
            if child_is_gated:
                graph.steps[child].gated_by = [skip]
            _ = graph.connect(parent, child)
            assert_equal(
                _input_is_ready(store, supergraph, graph, child),
                child_is_gated or not parent_is_gated,
            )


struct _Covered(Movable):
    """A requirement step, a step that returns the same field, and a step that
    waits for the requirement."""

    var store: Store
    """The store."""
    var supergraph: SupergraphState
    """The supergraph."""
    var graph: FetchGraph
    """The graph."""
    var with_key: Int
    """The step that returns the key."""
    var cover: Int
    """The step that returns the same field, but not the key."""
    var requirement: Int
    """The step for the required field."""
    var requires: Int
    """The step that reads the key and the required field."""

    def __init__(out self) raises:
        self.store = Store()
        self.supergraph = new_supergraph_state(
            self.store, parse(group_key_resolvable.sdl())
        )
        self.graph = FetchGraph(OperationKind.QUERY)
        var root = noop_root(self.graph)
        self.with_key = self.graph.add_step(
            root_step(
                self.store,
                "a",
                "{ media { ... on Book { __typename id } } }",
            )
        )
        self.cover = self.graph.add_step(
            root_step(self.store, "c", "{ media { ... on Book { title } } }")
        )
        var step = _media_step(
            self.store, "b", ["Book"], "{ __typename id }", "{ title }"
        )
        step.id = 7
        step.flags = FetchStepFlags.FETCHES_REQUIREMENTS
        self.requirement = self.graph.add_step(step^)
        var last = _media_step(
            self.store,
            "d",
            ["Book"],
            "{ __typename id title }",
            "{ summary }",
        )
        last.context_producers = [7]
        self.requires = self.graph.add_step(last^)
        _ = self.graph.connect(root, self.with_key)
        _ = self.graph.connect(root, self.cover)
        _ = self.graph.connect(self.with_key, self.requirement)
        _ = self.graph.connect(self.requirement, self.requires)

    def drops(mut self, batched: Dict[Int, Bool] = {}) -> Bool:
        """Run the pass, and return whether the requirement step is gone."""
        drop_covered_requirement_steps(
            self.store, self.supergraph, self.graph, batched
        )
        return not self.graph.contains_step(self.requirement)


def test_dropped_requirement_fetch_keeps_the_parent_with_the_key() raises:
    # The pass drops a requirement fetch that another step already makes, and
    # the step after it waits for that one instead. That one does not return
    # the key, so the step also waits for the parent of the dropped fetch.
    var made = _Covered()
    made.graph.steps[made.cover].id = 5
    assert_true(made.drops())
    var parents = made.graph.parent_steps(made.requires)
    assert_true(made.cover in parents, "waits for the cover")
    assert_true(made.with_key in parents, "keeps waiting for the key")
    # A context value now comes from the cover.
    assert_equal(made.graph.steps[made.requires].context_producers, [5])


def test_a_step_that_can_miss_the_value_does_not_cover() raises:
    var gated = _Covered()
    gated.graph.steps[gated.cover].gated_by = [Cond(gated.store.sym("s"), NONE)]
    assert_false(gated.drops())
    var rewritten = _Covered()
    rewritten.graph.steps[rewritten.cover].has_output_rewrites = True
    assert_false(rewritten.drops())
    var other_field = _Covered()
    other_field.graph.steps[other_field.cover].mutation_field_position = 1
    assert_false(other_field.drops())
    # The cover must start no later than the requirement.
    var late = _Covered()
    _ = late.graph.connect(late.requirement, late.cover)
    assert_false(late.drops())


def test_only_a_plain_requirement_step_is_dropped() raises:
    var batched = _Covered()
    var steps: Dict[Int, Bool] = {batched.requirement: True}
    assert_false(batched.drops(steps))
    var rewritten = _Covered()
    rewritten.graph.steps[rewritten.requirement].has_output_rewrites = True
    assert_false(rewritten.drops())
    var other = _Covered()
    other.graph.steps[other.requirement].flags = FetchStepFlags.EMPTY
    assert_false(other.drops())
    var empty = _Covered()
    empty.graph.steps[empty.requirement].output = FetchStepSelections.new(
        empty.store, empty.store.sym("Book")
    )
    assert_false(empty.drops())


def test_an_abstract_typename_comes_from_one_subgraph() raises:
    # The subgraph of an interface object answers `__typename` with the name
    # of the interface, so another subgraph cannot answer for it.
    for service in ["b", "c"]:
        var made = _Covered()
        made.graph.steps[made.cover] = root_step(
            made.store, service, "{ media { title __typename } }"
        )
        var step = _media_step(
            made.store, "b", ["Media"], "{ __typename id }", "{ __typename }"
        )
        step.response_path = path(made.store, ["media", "@"])
        step.flags = FetchStepFlags.FETCHES_REQUIREMENTS
        made.graph.steps[made.requirement] = step^
        assert_equal(made.drops(), service == "b")


def test_an_abstract_typename_in_a_fragment() raises:
    var store = Store()
    var supergraph = new_supergraph_state(
        store, parse(group_key_resolvable.sdl())
    )
    var book = store.sym("Book")
    for abstract in [False, True]:
        var set = selection_set_from_text(
            store,
            "{ id ... on "
            + ("Media" if abstract else "Book")
            + " { __typename } }",
        )
        assert_equal(_abstract_typename(store, supergraph, book, set), abstract)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
