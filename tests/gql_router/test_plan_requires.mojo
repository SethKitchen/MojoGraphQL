# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/requires.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import requirement_key_from_another_fetch_no_entity_call
from _fixtures import requirement_key_from_another_fetch
from _fixtures import requires_from_fetched_subgraph
from _fixtures import requires_in_unenterable_subgraph
from _fixtures import requires_or_plain
from _fixtures import requires_reentry_key_from_elsewhere
from _fixtures import requires_reentry_key_two_keys
from _fixtures import requires_reentry_key_split
from _fixtures import two_same_service_calls
from _fixtures import simplest_requires
from _fixtures import requires_local_sibling
from _fixtures import simple_requires
from _fixtures import two_fields_same_subgraph_same_requirement
from _fixtures import simple_requires_with_child
from _fixtures import keys_mashup
from _fixtures import deep_requires
from _fixtures import nested_key_requires_reentry
from _fixtures import chained_requires_after_hop
from _fixtures import requires_from_two_subgraphs
from _fixtures import requires_after_two_hops
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_two_same_service_calls_with_args_conflicts() raises:
    assert_equal(
        _plan(
            two_same_service_calls.sdl(),
            """
        query {
          products {
            isExpensive # price(withDiscount: false)
            reducedPrice # price(withDiscount: true)
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"inventory\") {
      {
        products {
          __typename
          upc
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"products\") {
        {
          ... on Product {
            __typename
            upc
          }
        } =>
        {
          ... on Product {
            price(withDiscount: true)
            _internal_qp_alias_0: price(withDiscount: false)
          }
        }
      },
    },
    BatchFetch(service: \"inventory\") {
      {
        _e0 {
          paths: [
            \"products.@\"
          ]
          {
            ... on Product {
              __typename
              price: _internal_qp_alias_0
              upc
            }
          }
        }
        _e1 {
          paths: [
            \"products.@\"
          ]
          {
            ... on Product {
              __typename
              price
              upc
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            reducedPrice
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            isExpensive
          }
        }
      }
    },
  },
},""",
    )


def test_two_same_service_calls() raises:
    assert_equal(
        _plan(
            two_same_service_calls.sdl(),
            """
        query {
          products {
            isExpensive
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"inventory\") {
      {
        products {
          __typename
          upc
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"products\") {
        {
          ... on Product {
            __typename
            upc
          }
        } =>
        {
          ... on Product {
            price(withDiscount: true)
          }
        }
      },
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            upc
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
  },
},""",
    )


def test_simplest_requires() raises:
    assert_equal(
        _plan(
            simplest_requires.sdl(),
            """
        query {
          products {
            isExpensive
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
          price
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            upc
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
  },
},""",
    )


def test_simplest_requires_with_local_sibling() raises:
    assert_equal(
        _plan(
            requires_local_sibling.sdl(),
            """
        query {
          products {
            isExpensive
            isAvailable
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
          price
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            upc
          }
        } =>
        {
          ... on Product {
            isExpensive
            isAvailable
          }
        }
      },
    },
  },
},""",
    )


def test_simple_requires() raises:
    assert_equal(
        _plan(
            simple_requires.sdl(),
            """
        query {
          products {
            shippingEstimate
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
          price
          weight
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            weight
            upc
          }
        } =>
        {
          ... on Product {
            shippingEstimate
          }
        }
      },
    },
  },
},""",
    )


def test_two_fields_same_subgraph_same_requirement() raises:
    assert_equal(
        _plan(
            two_fields_same_subgraph_same_requirement.sdl(),
            """
        query {
          products {
            shippingEstimate
            shippingEstimate2
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
          price
          weight
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            weight
            upc
          }
        } =>
        {
          ... on Product {
            shippingEstimate
            shippingEstimate2
          }
        }
      },
    },
  },
},""",
    )


def test_simple_requires_with_child() raises:
    assert_equal(
        _plan(
            simple_requires_with_child.sdl(),
            """
        query {
          products {
            shippingEstimate {
              price
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          upc
          price
          weight
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            price
            weight
            upc
          }
        } =>
        {
          ... on Product {
            shippingEstimate {
              price
            }
          }
        }
      },
    },
  },
},""",
    )


def test_keys_mashup() raises:
    assert_equal(
        _plan(
            keys_mashup.sdl(),
            """
        query {
          b {
            id
            a {
              id
              name
              nameInB
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        b {
          id
          a {
            __typename
            id
            compositeId {
              two
              three
            }
          }
        }
      }
    },
    Flatten(path: \"b.a.@\") {
      Fetch(service: \"a\") {
        {
          ... on A {
            __typename
            id
          }
        } =>
        {
          ... on A {
            name
          }
        }
      },
    },
    Flatten(path: \"b.a.@\") {
      Fetch(service: \"b\") {
        {
          ... on A {
            __typename
            name
            id
            compositeId {
              two
              three
            }
          }
        } =>
        {
          ... on A {
            nameInB
          }
        }
      },
    },
  },
},""",
    )


def test_deep_requires() raises:
    assert_equal(
        _plan(
            deep_requires.sdl(),
            """
        query {
          feed {
            author {
              id
            }
          }
        }""",
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        feed {
          __typename
          id
        }
      }
    },
    Flatten(path: \"feed.@\") {
      Fetch(service: \"b\") {
        {
          ... on Post {
            __typename
            id
          }
        } =>
        {
          ... on Post {
            comments(limit: 3) {
              __typename
              id
            }
          }
        }
      },
    },
    Flatten(path: \"feed.@.comments.@\") {
      Fetch(service: \"a\") {
        {
          ... on Comment {
            __typename
            id
          }
        } =>
        {
          ... on Comment {
            authorId
          }
        }
      },
    },
    Flatten(path: \"feed.@\") {
      Fetch(service: \"b\") {
        {
          ... on Post {
            __typename
            comments {
              authorId
            }
            id
          }
        } =>
        {
          ... on Post {
            author {
              id
            }
          }
        }
      },
    },
  },
},""",
    )


def test_requires_reentry_selects_entity_typename() raises:
    assert_equal(
        _plan(
            nested_key_requires_reentry.sdl(),
            """
        query {
          productSearchResult(partialCriteria: \"partialCriteria\") {
            bestOffer {
              price
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"subgraph-a\") {
      {
        productSearchResult(partialCriteria: \"partialCriteria\") {
          __typename
          searchCriteria {
            __typename
            partialCriteria
          }
        }
      }
    },
    Flatten(path: \"productSearchResult.searchCriteria\") {
      Fetch(service: \"subgraph-b\") {
        {
          ... on ProductSearchCriteria {
            __typename
            partialCriteria
          }
        } =>
        {
          ... on ProductSearchCriteria {
            fullCriteria
          }
        }
      },
    },
    Flatten(path: \"productSearchResult\") {
      Fetch(service: \"subgraph-a\") {
        {
          ... on ProductSearchResultResponse {
            __typename
            searchCriteria {
              fullCriteria
              partialCriteria
            }
          }
        } =>
        {
          ... on ProductSearchResultResponse {
            bestOffer {
              price
            }
          }
        }
      },
    },
  },
},""",
    )


def test_chained_requires_after_entity_hop() raises:
    assert_equal(
        _plan(
            chained_requires_after_hop.sdl(),
            """
        {
          user {
            orders {
              name
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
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
        {
          ... on User {
            orders {
              __typename
              id
              sku
            }
          }
        }
      },
    },
    Flatten(path: \"user.orders.@\") {
      Fetch(service: \"grading\") {
        {
          ... on Order {
            __typename
            sku
            id
          }
        } =>
        {
          ... on Order {
            grade
          }
        }
      },
    },
    Flatten(path: \"user.orders.@\") {
      Fetch(service: \"catalog\") {
        {
          ... on Order {
            __typename
            grade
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


def test_requires_from_two_subgraphs_after_entity_hop() raises:
    assert_equal(
        _plan(
            requires_from_two_subgraphs.sdl(),
            """
        {
          user {
            orders {
              name
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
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
        {
          ... on User {
            orders {
              __typename
              id
              sku
            }
          }
        }
      },
    },
    Flatten(path: \"user.orders.@\") {
      Fetch(service: \"warehouse\") {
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
    Flatten(path: \"user.orders.@\") {
      Fetch(service: \"catalog\") {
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


def test_requires_after_two_entity_hops() raises:
    assert_equal(
        _plan(
            requires_after_two_hops.sdl(),
            """
        {
          user {
            cart {
              orders {
                name
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        user {
          __typename
          id
        }
      }
    },
    Flatten(path: \"user\") {
      Fetch(service: \"b\") {
        {
          ... on User {
            __typename
            id
          }
        } =>
        {
          ... on User {
            cart {
              __typename
              id
            }
          }
        }
      },
    },
    Flatten(path: \"user.cart\") {
      Fetch(service: \"c\") {
        {
          ... on Cart {
            __typename
            id
          }
        } =>
        {
          ... on Cart {
            orders {
              __typename
              id
              sku
            }
          }
        }
      },
    },
    Flatten(path: \"user.cart.orders.@\") {
      Fetch(service: \"catalog\") {
        {
          ... on Order {
            __typename
            sku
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


def test_requires_reenters_with_a_key_from_more_than_one_subgraph() raises:
    assert_equal(
        _plan(
            requires_reentry_key_split.sdl(),
            """{ product { carrier shippingEstimate } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        product {
          __typename
          id
        }
      }
    },
    Parallel {
      Flatten(path: \"product\") {
        Fetch(service: \"regions\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              region
            }
          }
        },
      },
      Flatten(path: \"product\") {
        Fetch(service: \"catalog\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              sku
            }
          }
        },
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            sku
          }
        } =>
        {
          ... on Product {
            weight
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"shipping\") {
        {
          ... on Product {
            __typename
            id
            sku
            region
            weight
          }
        } =>
        {
          ... on Product {
            carrier
            shippingEstimate
          }
        }
      },
    },
  },
},""",
    )


def test_requires_reenters_with_a_key_its_source_has() raises:
    assert_equal(
        _plan(
            requires_reentry_key_two_keys.sdl(),
            """{ product { shippingEstimate } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        product {
          __typename
          upc
        }
      }
    },
    Flatten(path: \"product\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            upc
          }
        } =>
        {
          ... on Product {
            weight
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"shipping\") {
        {
          ... on Product {
            __typename
            weight
            upc
          }
        } =>
        {
          ... on Product {
            shippingEstimate
          }
        }
      },
    },
  },
},""",
    )


def test_requires_reenters_with_a_key_its_source_lacks() raises:
    assert_equal(
        _plan(
            requires_reentry_key_from_elsewhere.sdl(),
            """{ product { shippingEstimate } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        product {
          __typename
          id
        }
      }
    },
    Flatten(path: \"product\") {
      Fetch(service: \"catalog\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            sku
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            sku
          }
        } =>
        {
          ... on Product {
            weight
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"shipping\") {
        {
          ... on Product {
            __typename
            id
            sku
            weight
          }
        } =>
        {
          ... on Product {
            shippingEstimate
          }
        }
      },
    },
  },
},""",
    )


def test_requires_reenters_with_a_key_its_source_lacks_from_a_call_of_its_own() raises:
    assert_equal(
        _plan(
            requires_reentry_key_from_elsewhere.sdl(),
            """{ product { carrier shippingEstimate } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        product {
          __typename
          id
        }
      }
    },
    Flatten(path: \"product\") {
      Fetch(service: \"catalog\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            sku
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            sku
          }
        } =>
        {
          ... on Product {
            weight
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"shipping\") {
        {
          ... on Product {
            __typename
            id
            sku
            weight
          }
        } =>
        {
          ... on Product {
            carrier
            shippingEstimate
          }
        }
      },
    },
  },
},""",
    )


def test_leaf_skips_requires_when_another_subgraph_has_it_plain() raises:
    assert_equal(
        _plan(
            requires_or_plain.sdl(),
            """
        query {
          products {
            shipping
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        products {
          __typename
          id
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"c\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            shipping
          }
        }
      },
    },
  },
},""",
    )


def test_requires_field_in_a_subgraph_without_a_resolvable_key() raises:
    assert_equal(
        _plan(
            requires_in_unenterable_subgraph.sdl(),
            """{ orders { id total shippingCost } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"orders\") {
      {
        orders {
          __typename
          id
        }
      }
    },
    Flatten(path: \"orders.@\") {
      Fetch(service: \"shipping\") {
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
    Flatten(path: \"orders.@\") {
      Fetch(service: \"pricing\") {
        {
          ... on Order {
            __typename
            id
            weight
          }
        } =>
        {
          ... on Order {
            total
            shippingCost
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            requires_in_unenterable_subgraph.sdl(),
            """{ orders { id shippingCost } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"orders\") {
      {
        orders {
          __typename
          id
        }
      }
    },
    Flatten(path: \"orders.@\") {
      Fetch(service: \"shipping\") {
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
    Flatten(path: \"orders.@\") {
      Fetch(service: \"pricing\") {
        {
          ... on Order {
            __typename
            weight
            id
          }
        } =>
        {
          ... on Order {
            shippingCost
          }
        }
      },
    },
  },
},""",
    )


def test_requires_from_subgraph_the_object_comes_from() raises:
    assert_equal(
        _plan(
            requires_from_fetched_subgraph.sdl(),
            """
        {
          t {
            t1
            u {
              u4
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"root\") {
      {
        t {
          __typename
          id
        }
      }
    },
    Flatten(path: \"t\") {
      Fetch(service: \"a\") {
        {
          ... on T {
            __typename
            id
          }
        } =>
        {
          ... on T {
            u {
              __typename
              id
              u3
            }
            t1
          }
        }
      },
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"b\") {
        {
          ... on U {
            __typename
            u3
            id
          }
        } =>
        {
          ... on U {
            u4
          }
        }
      },
    },
  },
},""",
    )


def test_requires_reenters_with_a_key_its_source_lacks_next_to_a_conditional_field() raises:
    assert_equal(
        _plan(
            requires_reentry_key_from_elsewhere.sdl(),
            """query ($a: Boolean!) { product { carrier @include(if: $a) shippingEstimate } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        product {
          __typename
          id
        }
      }
    },
    Flatten(path: \"product\") {
      Fetch(service: \"catalog\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            sku
          }
        }
      },
    },
    Flatten(path: \"product\") {
      Fetch(service: \"inventory\") {
        {
          ... on Product {
            __typename
            sku
          }
        } =>
        {
          ... on Product {
            weight
          }
        }
      },
    },
    BatchFetch(service: \"shipping\") {
      {
        _e0 {
          paths: [
            \"product\"
          ]
          {
            ... on Product {
              __typename
              weight
              id
              sku
            }
          }
        }
        _e1(if: $a) {
          paths: [
            \"product\"
          ]
          {
            ... on Product {
              __typename
              id
              sku
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            shippingEstimate
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            carrier
          }
        }
      }
    },
  },
},""",
    )


def test_requires_waits_for_the_fetch_with_its_key() raises:
    assert_equal(
        _plan(
            requirement_key_from_another_fetch.sdl(),
            """{ products { reviewCount sellerRating seller { reviewsUrl username } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          id
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"accounts\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            sellerRating
            seller {
              __typename
              id
              username
            }
          }
        }
      },
    },
    BatchFetch(service: \"reviews\") {
      {
        _e0 {
          paths: [
            \"products.@.seller\"
          ]
          {
            ... on User {
              __typename
              username
              id
            }
          }
        }
        _e1 {
          paths: [
            \"products.@\"
          ]
          {
            ... on Product {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            reviewsUrl
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            reviewCount
          }
        }
      }
    },
  },
},""",
    )


def test_requires_waits_for_the_fetch_with_its_key_from_the_same_subgraph() raises:
    assert_equal(
        _plan(
            requirement_key_from_another_fetch_no_entity_call.sdl(),
            """{ products { reviewCount sellerRating seller { reviewsUrl username } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        products {
          __typename
          id
        }
      }
    },
    Parallel {
      Flatten(path: \"products.@\") {
        Fetch(service: \"accounts\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              sellerRating
              seller {
                username
              }
            }
          }
        },
      },
      Flatten(path: \"products.@\") {
        Fetch(service: \"reviews\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              reviewCount
              seller {
                __typename
                id
              }
            }
          }
        },
      },
    },
    Flatten(path: \"products.@.seller\") {
      Fetch(service: \"reviews\") {
        {
          ... on User {
            __typename
            username
            id
          }
        } =>
        {
          ... on User {
            reviewsUrl
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
