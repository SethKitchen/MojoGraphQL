# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The split of an interface field, ported from the test of Hive Router
`0.6.2` `query_planner/planner/mod.rs`."""

from _fixtures import interface_value_type_explosion
from gql_language.parser import parse
from gql_router.ast import NONE
from gql_router.federation_spec import OperationKind
from gql_router.normalize import selection_set_from_text
from gql_router.selection_set import set_text
from gql_router.split_interface import split_interface_fields
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState, new_supergraph_state
from std.testing import TestSuite, assert_equal


def _split(
    mut store: Store,
    supergraph: SupergraphState,
    query: String,
    stuck_type: String,
    stuck_field: String = "weight",
) raises -> String:
    """Return the split set, or an empty text."""
    var set = split_interface_fields(
        store,
        supergraph,
        OperationKind.QUERY,
        selection_set_from_text(store, query),
        store.sym(stuck_type),
        store.sym(stuck_field),
    )
    return String() if set == NONE else set_text(store, set)


def test_split_only_for_the_stuck_field_on_its_type() raises:
    var store = Store()
    var supergraph = new_supergraph_state(
        store, parse(interface_value_type_explosion.sdl())
    )
    var query = String("{ products { dimensions { weight } } }")
    var split = String(
        "{products{...on Book{dimensions{weight}}"
        " ...on Magazine{dimensions{weight}}}}"
    )
    assert_equal(_split(store, supergraph, query, "ProductDimension"), split)
    # A field of the same name on another type is not it.
    assert_equal(_split(store, supergraph, query, "Book"), "")
    # The stuck field itself, on the interface or on one of its objects.
    for stuck in ["Product", "Book"]:
        assert_equal(
            _split(
                store,
                supergraph,
                "{ products { __typename dimensions { weight } } }",
                stuck,
                "dimensions",
            ),
            (
                "{products{__typename ...on Book{dimensions{weight}}"
                " ...on Magazine{dimensions{weight}}}}"
            ),
        )
    # A fragment on the interface is split inside.
    assert_equal(
        _split(
            store,
            supergraph,
            "{ products { ... on Product { dimensions { weight } } } }",
            "ProductDimension",
        ),
        (
            "{products{...on Product{...on Book{dimensions{weight}}"
            " ...on Magazine{dimensions{weight}}}}}"
        ),
    )
    # An unknown field leads nowhere.
    assert_equal(
        _split(
            store,
            supergraph,
            "{ products { missing { weight } } missing { weight } }",
            "ProductDimension",
        ),
        "",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
