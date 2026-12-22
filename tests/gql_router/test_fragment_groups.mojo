# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the fragments that are planned once for several object types.

The cases follow the comments of Hive Router `0.6.2`
`query_planner/planner/walker/fragment_groups.rs`. The plans that the split
gives are in the `test_plan_*` suites.
"""

from gql_router.fragment_groups import group_fragments
from gql_router.planner import Planner
from gql_router.selection_set import set_text
from std.testing import TestSuite, assert_equal

comptime _SDL = """
enum join__Graph {
  A @join__graph(name: "a", url: "")
  B @join__graph(name: "b", url: "")
}
type Query @join__type(graph: A) @join__type(graph: B) {
  products: [Product] @join__field(graph: A)
  items: [Product]
  shelf: Shelf @join__field(graph: A)
  price: Int @join__field(graph: A)
}
type Shelf @join__type(graph: A) {
  product: Product
}
interface Product @join__type(graph: A) @join__type(graph: B) {
  id: ID!
  title: String
  similar: [Product]
}
type Book implements Product
  @join__implements(graph: A, interface: "Product")
  @join__implements(graph: B, interface: "Product")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
{
  id: ID!
  title: String
  author: String
  similar: [Product]
  weight: Int @join__field(graph: A)
  size: Size @join__field(graph: A)
  shipping: Int @join__field(graph: B, requires: "weight")
  packing: Int @join__field(graph: B, requires: "shipping weight")
  boxes: Int @join__field(graph: B, requires: "size { width }")
  crates: Int @join__field(graph: B, requires: "boxes")
}
type Movie implements Product
  @join__implements(graph: A, interface: "Product")
  @join__implements(graph: B, interface: "Product")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
{
  id: ID!
  title: String
  director: String
  similar: [Product]
  weight: Int @join__field(graph: A)
  size: Size @join__field(graph: A)
  shipping: Int @join__field(graph: B, requires: "weight")
  packing: Int @join__field(graph: B, requires: "shipping weight")
  boxes: Int @join__field(graph: B, requires: "size { width }")
  crates: Int @join__field(graph: B, requires: "boxes")
}
type Song implements Product
  @join__implements(graph: A, interface: "Product")
  @join__implements(graph: B, interface: "Product")
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id")
{
  id: ID!
  title: String! @join__field(graph: A)
  similar: [Product]
}
type Size @join__type(graph: A) @join__type(graph: B) {
  width: Int
}
"""
"""Book and Movie are planned the same way for the fields they share. Song
has another title."""


def _group(query: String, sdl: String = _SDL) raises -> String:
    """Return the operation with its fragments split, and a line for each
    fragment that is planned for several types."""
    var planner = Planner(sdl)
    var operation = planner.normalize(query)
    var grouped = group_fragments(
        planner.store,
        planner.state,
        planner.type_groups,
        operation.kind,
        operation.selection_set,
    )
    var out = set_text(planner.store, grouped.selection_set)
    for entry in grouped.types.items():
        out += "\n"
        for name in planner.store.type_sets[entry.value]:
            out += String(planner.store.name(name)) + " "
        out += set_text(planner.store, entry.key)
    return out^


def test_shared_fields_go_in_one_fragment() raises:
    assert_equal(
        _group(
            "{ products { ... on Book { title author } ... on Movie { title"
            " director } } }"
        ),
        (
            "{products{...on Book{title} ...on Book{author} ...on"
            " Movie{director}}}\nBook Movie {title}"
        ),
    )


def test_a_fragment_with_only_shared_fields_goes_away() raises:
    assert_equal(
        _group("{ products { ... on Book { title } ... on Movie { title } } }"),
        "{products{...on Book{title}}}\nBook Movie {title}",
    )


def test_an_operation_with_nothing_to_split_stays() raises:
    for query in [
        # One fragment, no field in common, and other conditions.
        "{products{...on Book{title}}}",
        "{products{...on Book{author} ...on Movie{director}}}",
        # Song has another title.
        "{products{...on Book{title} ...on Song{title}}}",
        "{price}",
        "{shelf{product{...on Book{title}}}}",
        "{shelf{product{...on Song{similar{...on Book{title}}}}}}",
    ]:
        assert_equal(_group(query), query)


def test_fragments_with_other_conditions_stay_apart() raises:
    for query in [
        (
            "query ($a: Boolean!) {products{...on Book @skip(if: $a){title}"
            " ...on Movie{title}}}"
        ),
        (
            "query ($a: Boolean!) {products{...on Book @include(if: $a){title}"
            " ...on Movie{title}}}"
        ),
    ]:
        assert_equal(_group(query), query.split(") ")[1])
    assert_equal(
        _group(
            "query ($a: Boolean!) { products { ... on Book @skip(if: $a) {"
            " title } ... on Movie @skip(if: $a) { title } } }"
        ),
        "{products{...on Book @skip(if: $a){title}}}\nBook Movie {title}",
    )


def test_a_third_type_can_start_or_join_a_cluster() raises:
    assert_equal(
        _group(
            "{ products { ... on Song { id title } ... on Book { id title }"
            " ... on Movie { id title } } }"
        ),
        (
            "{products{...on Song{id title} ...on Book{id title}}}\nBook Movie"
            " {id title}"
        ),
    )


def test_the_requirements_of_a_field_must_be_alike() raises:
    assert_equal(
        _group(
            "{ products { ... on Book { packing } ... on Movie { packing } } }"
        ),
        "{products{...on Book{packing}}}\nBook Movie {packing}",
    )
    # A requirement with selections is planned for each type.
    for name in ["boxes", "crates"]:
        var query = (
            "{products{...on Book{" + name + "} ...on Movie{" + name + "}}}"
        )
        assert_equal(_group(query), query)


def test_a_split_below_a_shared_field() raises:
    assert_equal(
        _group(
            "{ price items { ... on Book { similar { ... on Book { title } ..."
            " on Movie { title director } } } ... on Movie { similar { ... on"
            " Book { title } ... on Movie { title director } } } } }"
        ),
        (
            "{price items{...on Book{similar{...on Book{title} ...on"
            " Movie{director}}}}}\nBook Movie {similar{...on Book{title} ...on"
            " Movie{director}}}\nBook Movie {title}"
        ),
    )


def test_a_split_below_a_fragment_that_stays() raises:
    assert_equal(
        _group(
            "{ shelf { product { ... on Song { similar { ... on Book { title }"
            " ... on Movie { title } } } } } }"
        ),
        (
            "{shelf{product{...on Song{similar{...on Book{title}}}}}}\nBook"
            " Movie {title}"
        ),
    )


def test_introspection_fields_have_no_fragments_to_split() raises:
    assert_equal(
        _group(
            "{ __schema { types { name } } products { ... on Book { title }"
            " ... on Movie { title } } }"
        ),
        (
            "{__schema{types{name}} products{...on Book{title}}}\nBook Movie"
            " {title}"
        ),
    )


def test_a_supergraph_with_no_groups() raises:
    var sdl = String(
        'enum join__Graph { A @join__graph(name: "a", url: "") }\ntype Query'
        " @join__type(graph: A) { price: Int }"
    )
    assert_equal(_group("{ price }", sdl), "{price}")


def test_a_join_field_without_a_subgraph_resolves_nothing() raises:
    assert_equal(
        _group(
            "{ items { ... on Book { title } ... on Movie { title } } }",
            String(_SDL).replace(
                "items: [Product]\n", "items: [Product] @join__field\n"
            ),
        ),
        "{items{...on Book{title} ...on Movie{title}}}",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
