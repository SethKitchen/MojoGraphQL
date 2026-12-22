# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`src/query_planner/tests/include_skip.rs`. Each test plans an operation and compares
the plan with the upstream `Display` snapshot.
"""

from _fixtures import skipped_branch_requires
from _fixtures import products_list_first_only_in_list
from _fixtures import simple_interface_object
from _fixtures import issue_1309
from _fixtures import requires_partly_provided_after_hop
from _fixtures import abstract_types
from _fixtures import issue_190
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_abstract_field_selected_again_under_a_condition_asks_for_its_typename() raises:
    assert_equal(
        _plan(
            issue_190.sdl(),
            """
        query($a: Boolean!, $b: Boolean!, $c: Boolean!) {
          recommender @include(if: $c) {
            results @include(if: $b) { id }
            results { id }
            results @include(if: $a) { ... on Product { id } }
          }
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"recommender\", if: $c) {
    query ($a:Boolean!,$b:Boolean!,$c:Boolean!) {
      recommender @include(if: $c) {
        results @include(if: $b) {
          id
        }
        results {
          __typename
          id
        }
        results @include(if: $a) {
          __typename
          ... on Product {
            id
          }
        }
      }
    }
  },
},""",
    )


def test_abstract_field_selected_again_under_a_condition_in_an_entity_call_asks_for_its_typename() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        query($a: Boolean!) {
          books {
            reviews { product { id } }
            reviews @include(if: $a) { product { ... on Book { id } } }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"books\") {
      {
        books {
          __typename
          id
        }
      }
    },
    Flatten(path: \"books.@\") {
      Fetch(service: \"reviews\") {
        {
          ... on Book {
            __typename
            id
          }
        } =>
        ($a:Boolean!) {
          ... on Book {
            ... on Book @include(if: $a) {
              reviews {
                product {
                  __typename
                  ... on Book {
                    id
                  }
                }
              }
            }
            reviews {
              product {
                __typename
                id
              }
            }
          }
        }
      },
    },
  },
},""",
    )


def test_condition_kept_on_every_type_of_a_batched_call_under_a_type_condition() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        query($a: Boolean!) {
          similar(id: \"x\") {
            reviews @include(if: $a) {
              product {
                delivery {
                  fastestDelivery
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        similar(id: \"x\") {
          __typename
          id
        }
      }
    },
    Flatten(path: \"similar.@\") {
      Fetch(service: \"reviews\", if: $a) {
        {
          ... on Book {
            __typename
            id
          }
          ... on Magazine {
            __typename
            id
          }
        } =>
        {
          ... on Book {
            reviews {
              ...a
            }
          }
          ... on Magazine {
            reviews {
              ...a
            }
          }
        }
        fragment a on Review {
          product {
            __typename
            id
          }
        }
      },
    },
    Flatten(path: \"similar.@.reviews.@.product\") {
      Fetch(service: \"products\", if: $a) {
        {
          ... on Book {
            __typename
            id
          }
          ... on Magazine {
            __typename
            id
          }
        } =>
        {
          ... on Book {
            dimensions {
              ...a
            }
          }
          ... on Magazine {
            dimensions {
              ...a
            }
          }
        }
        fragment a on ProductDimension {
          weight
          size
        }
      },
    },
    Flatten(path: \"similar.@.reviews.@.product\") {
      Fetch(service: \"inventory\", if: $a) {
        {
          ... on Book {
            __typename
            dimensions {
              size
              weight
            }
            id
          }
          ... on Magazine {
            __typename
            dimensions {
              size
              weight
            }
            id
          }
        } =>
        {
          ... on Book {
            delivery {
              ...a
            }
          }
          ... on Magazine {
            delivery {
              ...a
            }
          }
        }
        fragment a on DeliveryEstimates {
          fastestDelivery
        }
      },
    },
  },
},""",
    )


def test_condition_kept_when_another_branch_fetches_the_same_field() raises:
    assert_equal(
        _plan(
            requires_partly_provided_after_hop.sdl(),
            """
        query($a: Boolean!, $b: Boolean!, $c: Boolean!) {
          user {
            orders @include(if: $a) {
              ... on Order @include(if: $b) {
                name
              }
            }
            ... @skip(if: $c) {
              orders {
                weight
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"users\") {
      query ($c:Boolean!) {
        user {
          __typename
          id
          ... on User @skip(if: $c) {
            __typename
            id
          }
        }
      }
    },
    BatchFetch(service: \"orders\") {
      {
        _e0(if: !$c) {
          paths: [
            \"user|[User]\"
          ]
          {
            ... on User {
              __typename
              id
            }
          }
        }
        _e1(if: $a) {
          paths: [
            \"user\"
          ]
          {
            ... on User {
              __typename
              id
            }
          }
        }
      }
      ($b:Boolean!) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            orders {
              __typename
              id
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            orders {
              ... on Order @include(if: $b) {
                __typename
                id
                sku
              }
            }
          }
        }
      }
    },
    BatchFetch(service: \"catalog\") {
      {
        _e0(if: !$c) {
          paths: [
            \"user|[User].orders.@\"
          ]
          {
            ... on Order {
              __typename
              id
            }
          }
        }
        _e1(if: $a && $b) {
          paths: [
            \"user.orders.@|[Order]\"
          ]
          {
            ... on Order {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Order {
            ...a
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Order {
            ...a
          }
        }
      }
      fragment a on Order {
        weight
      }
    },
    Flatten(path: \"user.orders.@|[Order]\") {
      Fetch(service: \"orders\", if: $a && $b) {
        {
          ... on Order {
            __typename
            sku
            weight
            id
          }
        } =>
        {
          ... on Order {
            name
          }
        }
      },
    },
  },
},""",
    )


def test_condition_on_a_fragment_of_the_same_type_goes_to_its_fragments() raises:
    assert_equal(
        _plan(
            issue_1309.sdl(),
            """
        query($x: Boolean!) {
          listings {
            pet {
              ... on Animal @include(if: $x) {
                ... on Dog {
                  tricks
                }
              }
              ... on Dog {
                name
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"search\") {
      {
        listings {
          pet {
            __typename
            ... on Dog {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"listings.@.pet|[Dog]\") {
      Fetch(service: \"catalog\") {
        {
          ... on Dog {
            __typename
            id
          }
        } =>
        ($x:Boolean!) {
          ... on Dog {
            name
            ... on Dog @include(if: $x) {
              tricks
            }
          }
        }
      },
    },
  },
},""",
    )


def test_condition_with_no_spot_on_the_path_still_wraps_the_fetch() raises:
    assert_equal(
        _plan(
            simple_interface_object.sdl(),
            """
        query ($a: Boolean!, $b: Boolean!, $c: Boolean!, $d: Boolean!) {
          anotherUsers @skip(if: $a) {
            ... @skip(if: $b) {
              ... @skip(if: $c) @include(if: $d) {
                __typename
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\", if: !$a) {
      query ($a:Boolean!) {
        anotherUsers @skip(if: $a) {
          __typename
          id
        }
      }
    },
    Flatten(path: \"anotherUsers.@\") {
      Fetch(service: \"a\", if: !$a && !$b) {
        {
          ... on NodeWithName {
            __typename
            id
          }
        } =>
        ($c:Boolean!,$d:Boolean!) {
          ... on NodeWithName {
            __typename
            ... on User {
              ... on User @skip(if: $c) @include(if: $d) {
                __typename
              }
            }
          }
        }
      },
    },
  },
},""",
    )


def test_entity_call_under_nested_fragments_needs_every_condition() raises:
    assert_equal(
        _plan(
            issue_1309.sdl(),
            """
        query($x: Boolean!, $z: Boolean!) {
          listings {
            pet {
              ... on Dog @include(if: $x) {
                ... on Dog @include(if: $z) {
                  tricks
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"search\") {
      query ($x:Boolean!,$z:Boolean!) {
        listings {
          pet {
            __typename
            ... on Dog @include(if: $x) {
              ... on Dog @include(if: $z) {
                __typename
                id
              }
            }
          }
        }
      }
    },
    Flatten(path: \"listings.@.pet|[Dog]|[Dog]\") {
      Fetch(service: \"catalog\", if: $x && $z) {
        {
          ... on Dog {
            __typename
            id
          }
        } =>
        {
          ... on Dog {
            tricks
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            issue_1309.sdl(),
            """
        query($x: Boolean!, $y: Boolean!, $z: Boolean!) {
          listings {
            pet {
              ... on Dog @include(if: $x) {
                ... on Dog @skip(if: $y) {
                  ... on Dog @include(if: $z) {
                    name
                  }
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"search\") {
      query ($x:Boolean!,$y:Boolean!,$z:Boolean!) {
        listings {
          pet {
            __typename
            ... on Dog @include(if: $x) {
              ... on Dog @skip(if: $y) @include(if: $z) {
                __typename
                id
              }
            }
          }
        }
      }
    },
    Flatten(path: \"listings.@.pet|[Dog]|[Dog]\") {
      Fetch(service: \"catalog\", if: $x && $z && !$y) {
        {
          ... on Dog {
            __typename
            id
          }
        } =>
        {
          ... on Dog {
            name
          }
        }
      },
    },
  },
},""",
    )


def test_field_condition_kept_when_the_field_is_also_unconditional() raises:
    assert_equal(
        _plan(
            requires_partly_provided_after_hop.sdl(),
            """
        query($a: Boolean!, $b: Boolean!) {
          user {
            orders {
              id
            }
            orders @include(if: $a) {
              ... on Order @include(if: $b) {
                name
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"users\") {
      {
        user {
          __typename
          id
        }
      }
    },
    Flatten(path: \"user\") {
      Fetch(service: \"orders\") {
        {
          ... on User {
            __typename
            id
          }
        } =>
        ($a:Boolean!,$b:Boolean!) {
          ... on User {
            ... on User @include(if: $a) {
              orders {
                ... on Order @include(if: $b) {
                  __typename
                  id
                  sku
                }
              }
            }
            orders {
              id
            }
          }
        }
      },
    },
    Flatten(path: \"user.orders.@|[Order]\") {
      Fetch(service: \"catalog\", if: $a && $b) {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            weight
          }
        }
      },
    },
    Flatten(path: \"user.orders.@|[Order]\") {
      Fetch(service: \"orders\", if: $a && $b) {
        {
          ... on Order {
            __typename
            sku
            weight
            id
          }
        } =>
        {
          ... on Order {
            name
          }
        }
      },
    },
  },
},""",
    )


def test_spread_condition_kept_around_same_type_fragment_with_its_own() raises:
    assert_equal(
        _plan(
            issue_1309.sdl(),
            """
        query($x: Boolean!, $y: Boolean!) {
          listings {
            pet {
              ...F @include(if: $x)
            }
          }
        }

        fragment F on Dog {
          ... on Dog @skip(if: $y) {
            tricks
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"search\") {
      query ($x:Boolean!,$y:Boolean!) {
        listings {
          pet {
            __typename
            ... on Dog @include(if: $x) {
              ... on Dog @skip(if: $y) {
                __typename
                id
              }
            }
          }
        }
      }
    },
    Flatten(path: \"listings.@.pet|[Dog]|[Dog]\") {
      Fetch(service: \"catalog\", if: $x && !$y) {
        {
          ... on Dog {
            __typename
            id
          }
        } =>
        {
          ... on Dog {
            tricks
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            issue_1309.sdl(),
            """
        query($x: Boolean!, $y: Boolean!) {
          listings {
            pet {
              ... on Dog @include(if: $x) {
                name @skip(if: $y)
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"search\") {
      query ($x:Boolean!) {
        listings {
          pet {
            __typename
            ... on Dog @include(if: $x) {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"listings.@.pet|[Dog]\") {
      Fetch(service: \"catalog\", if: $x && !$y) {
        {
          ... on Dog {
            __typename
            id
          }
        } =>
        {
          ... on Dog {
            name
          }
        }
      },
    },
  },
},""",
    )


def test_merged_entity_call_keeps_the_condition_above_it() raises:
    assert_equal(
        _plan(
            products_list_first_only_in_list.sdl(),
            """
        query ($skip: Boolean!, $include: Boolean!) {
          topProducts {
            first { price { price } }
            first @skip(if: $skip) { price @include(if: $include) { a: price } }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        topProducts {
          __typename
          products {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"topProducts.products.@\") {
      Fetch(service: \"link\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            pid
          }
        }
      },
    },
    Flatten(path: \"topProducts\") {
      Fetch(service: \"list\") {
        {
          ... on ProductList {
            __typename
            products {
              id
              pid
            }
          }
        } =>
        ($skip:Boolean!) {
          ... on ProductList {
            ... on ProductList @skip(if: $skip) {
              first {
                ...a
              }
            }
            first {
              ...a
            }
          }
        }
        fragment a on Product {
          __typename
          id
          pid
        }
      },
    },
    Flatten(path: \"topProducts.first\") {
      Fetch(service: \"products\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            category {
              tag
              id
            }
          }
        }
      },
    },
    Flatten(path: \"topProducts.first\") {
      Fetch(service: \"price\") {
        {
          ... on Product {
            __typename
            id
            pid
            category {
              id
              tag
            }
          }
        } =>
        ($include:Boolean!,$skip:Boolean!) {
          ... on Product {
            price {
              price
            }
            ... on Product @skip(if: $skip) {
              ... on Product @include(if: $include) {
                price {
                  a: price
                }
              }
            }
          }
        }
      },
    },
  },
},""",
    )


def test_merged_entity_call_reads_only_what_both_sides_have() raises:
    assert_equal(
        _plan(
            skipped_branch_requires.sdl(),
            """
        query ($skip: Boolean!, $include: Boolean!) {
          t {
            u { x @include(if: $include) }
            u @skip(if: $skip) { y @include(if: $include) }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        t {
          __typename
          id
        }
      }
    },
    Flatten(path: \"t\") {
      Fetch(service: \"l\") {
        {
          ... on T {
            __typename
            id
          }
        } =>
        ($skip:Boolean!) {
          ... on T {
            ... on T @skip(if: $skip) {
              u {
                ...a
              }
            }
            u {
              ...a
            }
          }
        }
        fragment a on U {
          __typename
          id
        }
      },
    },
    Parallel {
      Flatten(path: \"t.u\") {
        Fetch(service: \"b\", if: $include) {
          {
            ... on U {
              __typename
              id
            }
          } =>
          {
            ... on U {
              x
            }
          }
        },
      },
      Flatten(path: \"t.u\") {
        Fetch(service: \"c\", if: $include && !$skip) {
          {
            ... on U {
              __typename
              id
            }
          } =>
          {
            ... on U {
              w
            }
          }
        },
      },
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"b\", if: $include && !$skip) {
        {
          ... on U {
            __typename
            w
            id
          }
        } =>
        {
          ... on U {
            y
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
