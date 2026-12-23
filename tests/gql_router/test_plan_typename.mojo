# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The `__typename` that the projection needs in a fetch.

Hive Router `0.6.2` `query_planner/planner/plan_nodes/typename.rs` has no
tests of its own; its query plan tests cover it. Each test here checks one
rule on a selection set.
"""

from _fixtures import fetch_shapes
from gql_language.parser import parse
from gql_router.normalize import selection_set_from_text
from gql_router.plan_typename import add_typename_for_projection
from gql_router.selection_set import set_text
from gql_router.store import Store
from gql_router.supergraph_state import new_supergraph_state
from std.testing import TestSuite, assert_equal


def _added(query: String) raises -> String:
    """Return a selection set of `Query` after the pass."""
    var store = Store()
    var state = new_supergraph_state(store, parse(fetch_shapes.sdl()))
    var set = selection_set_from_text(store, query)
    add_typename_for_projection(store, set, store.sym("Query"), state)
    return set_text(store, set)


def test_a_copy_that_is_always_there_gets_the_typename() raises:
    assert_equal(
        _added("{ media { id } media @include(if: $a) { __typename title } }"),
        "{media{__typename id} media @include(if: $a){__typename title}}",
    )
    # An object type has one name.
    assert_equal(
        _added("{ shelf { id } shelf @include(if: $a) { __typename id } }"),
        "{shelf{id} shelf @include(if: $a){__typename id}}",
    )


def test_a_type_that_is_not_known_counts_as_abstract() raises:
    # A field that does not exist, and the fields below it.
    assert_equal(
        _added(
            "{ gone { a { id } } gone @include(if: $a) { __typename"
            " a { __typename } } }"
        ),
        (
            "{gone{__typename a{__typename id}}"
            " gone @include(if: $a){__typename a{__typename}}}"
        ),
    )
    # A field of an enum.
    assert_equal(
        _added("{ kind { a { id } a @include(if: $a) { __typename } } }"),
        "{kind{a{__typename id} a @include(if: $a){__typename}}}",
    )
    # A type condition that is not in the supergraph.
    assert_equal(
        _added(
            "{ ... on Gone { a { id } a @include(if: $a) { __typename } } }"
        ),
        "{...on Gone{a{__typename id} a @include(if: $a){__typename}}}",
    )


def test_a_scalar_has_no_typename() raises:
    assert_equal(
        _added(
            "{ media { title { id } title @include(if: $a) { __typename } } }"
        ),
        "{media{title{id} title @include(if: $a){__typename}}}",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
