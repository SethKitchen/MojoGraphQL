# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot test of the benchmark operation.

Ports `test_bench_operation` of Hive Router `0.6.2`
`query_planner/tests/mod.rs`. The test plans upstream
`bench/operation.graphql` against `bench/supergraph.graphql` and compares
the plan with the upstream `Display` snapshot.

The copy of an entity that is already in the response (`entity_reuse`) is not
ported, so `merge_across_waves_sends_fewer_requests` does not check it.

`preparing_a_plan_preserves_its_wire_form` of the same file is not ported:
it compares the `serde_json` form of a plan, and this port has no JSON form
of a plan.
"""

from _fixtures import bench_supergraph
from _plan_harness import _plan
from gql_router.fetch_step import QueryPlannerOptions
from std.testing import TestSuite, assert_equal, assert_true


def test_bench_operation() raises:
    assert_equal(
        _plan(bench_supergraph.sdl(), bench_supergraph.operation()),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: "products") {
        {
          topProducts {
            __typename
            upc
            name
            price
            weight
          }
        }
      },
      Fetch(service: "accounts") {
        {
          users {
            __typename
            id
            username
            name
          }
        }
      },
    },
    BatchFetch(service: "reviews") {
      {
        _e0 {
          paths: [
            "topProducts.@"
          ]
          {
            ... on Product {
              __typename
              upc
            }
          }
        }
        _e1 {
          paths: [
            "users.@"
          ]
          {
            ... on User {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            reviews {
              ...a
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            reviews {
              id
              body
              product {
                __typename
                upc
                reviews {
                  ...a
                }
              }
            }
          }
        }
      }
      fragment a on Review {
        id
        body
        author {
          __typename
          id
          username
          reviews {
            id
            body
            product {
              __typename
              upc
            }
          }
        }
      }
    },
    Parallel {
      BatchFetch(service: "products") {
        {
          _e0 {
            paths: [
              "topProducts.@.reviews.@.author.reviews.@.product"
              "users.@.reviews.@.product.reviews.@.author.reviews.@.product"
              "users.@.reviews.@.product"
            ]
            {
              ... on Product {
                __typename
                upc
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on Product {
              name
              price
              weight
            }
          }
        }
      },
      BatchFetch(service: "accounts") {
        {
          _e0 {
            paths: [
              "topProducts.@.reviews.@.author"
              "users.@.reviews.@.product.reviews.@.author"
            ]
            {
              ... on User {
                __typename
                id
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on User {
              name
            }
          }
        }
      },
    },
    BatchFetch(service: "inventory") {
      {
        _e0 {
          paths: [
            "topProducts.@.reviews.@.author.reviews.@.product"
            "users.@.reviews.@.product.reviews.@.author.reviews.@.product"
            "users.@.reviews.@.product"
            "topProducts.@"
          ]
          {
            ... on Product {
              __typename
              upc
              price
              weight
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            inStock
            shippingEstimate
          }
        }
      }
    },
  },
},""",
    )


def _requests_and_waves(merge_across_waves: Bool) raises -> Tuple[Int, Int]:
    """Count the requests of the plan, and the steps of its sequence."""
    var text = _plan(
        bench_supergraph.sdl(),
        bench_supergraph.operation(),
        options=QueryPlannerOptions(merge_across_waves=merge_across_waves),
    )
    var requests = 0
    var waves = 0
    for line in text.split("\n"):
        var start = line.lstrip(" ")
        if start.startswith("Fetch(") or start.startswith("BatchFetch("):
            requests += 1
        # A step of the top-level sequence ends with four spaces before.
        if line == "    },":
            waves += 1
    return (requests, waves)


def test_merge_across_waves_sends_fewer_requests() raises:
    var merged = _requests_and_waves(True)
    var plain = _requests_and_waves(False)
    assert_equal(merged[1], plain[1])
    assert_true(merged[0] < plain[0])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
