# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/mutations.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import mutations
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_mutations() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          addProduct(input: { name: \"new\", price: 599.99 }) {
            name
            price
            isExpensive
            isAvailable
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          name
          price
          id
        }
      }
    },
    Flatten(path: \"addProduct\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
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


def test_many_fields_two_same_graph() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          five: add(num: 5)
          ten: multiply(by: 2)
          twelve: add(num: 2)
          final: delete
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"c\") {
      mutation {
        five: add(num: 5)
      }
    },
    Fetch(service: \"a\") {
      mutation {
        ten: multiply(by: 2)
      }
    },
    Fetch(service: \"c\") {
      mutation {
        twelve: add(num: 2)
      }
    },
    Fetch(service: \"b\") {
      mutation {
        final: delete
      }
    },
  },
},""",
    )
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          five: add(num: 5)
          seven: add(num: 2)
          fourteen: multiply(by: 2)
          sixteen: add(num: 2)
          final: delete
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"c\") {
      mutation {
        five: add(num: 5)
        seven: add(num: 2)
      }
    },
    Fetch(service: \"a\") {
      mutation {
        fourteen: multiply(by: 2)
      }
    },
    Fetch(service: \"c\") {
      mutation {
        sixteen: add(num: 2)
      }
    },
    Fetch(service: \"b\") {
      mutation {
        final: delete
      }
    },
  },
},""",
    )


def test_three_fields_in_a_row_same_graph() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          one: add(num: 1)
          two: add(num: 2)
          three: add(num: 3)
          final: delete
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"c\") {
      mutation {
        one: add(num: 1)
        two: add(num: 2)
        three: add(num: 3)
      }
    },
    Fetch(service: \"b\") {
      mutation {
        final: delete
      }
    },
  },
},""",
    )


def test_next_field_waits_for_entity_fetch_of_previous_one() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          count: add(num: 1)
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
  },
},""",
    )


def test_next_field_waits_for_conditional_entity_fetch_of_previous_one() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($includeRemote: Boolean!) {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            ... on Product @include(if: $includeRemote) {
              isExpensive
            }
          }
          count: add(num: 1)
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation ($includeRemote:Boolean!) {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          ... on Product @include(if: $includeRemote) {
            __typename
            id
            price
          }
        }
      }
    },
    Flatten(path: \"create|[Product]\") {
      Fetch(service: \"b\", if: $includeRemote) {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
  },
},""",
    )


def test_neighbours_in_one_graph_share_a_fetch_when_first_needs_another_fetch() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          double: multiply(by: 2)
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
        double: multiply(by: 2)
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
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


def test_next_graph_waits_for_entity_fetch_of_the_group() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          double: multiply(by: 2)
          count: add(num: 1)
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"a\") {
      mutation {
        double: multiply(by: 2)
      }
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
  },
},""",
    )


def test_next_graph_waits_for_entity_fetch_of_a_later_field_in_the_group() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          double: multiply(by: 2)
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          count: add(num: 1)
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        double: multiply(by: 2)
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
  },
},""",
    )


def test_next_graph_waits_for_entity_fetch_to_the_same_graph() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          double: multiply(by: 2)
          final: delete
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"a\") {
      mutation {
        double: multiply(by: 2)
      }
    },
    Fetch(service: \"b\") {
      mutation {
        final: delete
      }
    },
  },
},""",
    )


def test_fields_of_one_graph_with_another_graph_between_stay_apart() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          one: add(num: 1)
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          two: add(num: 2)
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"c\") {
      mutation {
        one: add(num: 1)
      }
    },
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        two: add(num: 2)
      }
    },
  },
},""",
    )


def test_conditional_field_stays_in_its_group() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($x: Boolean!) {
          one: add(num: 1) @include(if: $x)
          two: add(num: 2)
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"c\") {
    mutation ($x:Boolean!) {
      one: add(num: 1) @include(if: $x)
      two: add(num: 2)
    }
  },
},""",
    )


def test_equal_nested_root_fragments_around_another_field_keep_their_order() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($wrap: Boolean!, $outer: Boolean!, $b: Boolean!) {
          ... on Mutation @include(if: $wrap) {
            ... on Mutation @include(if: $outer) {
              create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $b) { isExpensive }
            }
            count: add(num: 1)
            ... on Mutation @include(if: $outer) {
              create: addProduct(input: { name: \"new\", price: 1 }) { id }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $b && $outer && $wrap) {
      mutation ($b:Boolean!,$outer:Boolean!,$wrap:Boolean!) {
        ... on Mutation @include(if: $b) {
          ... on Mutation @include(if: $wrap) {
            ... on Mutation @include(if: $outer) {
              create: addProduct(input: {name: \"new\", price: 1}) {
                __typename
                id
                ... on Product @include(if: $b) {
                  __typename
                  price
                  id
                }
              }
            }
          }
        }
      }
    },
    Flatten(path: \"|[Mutation]|[Mutation]|[Mutation].create\") {
      Fetch(service: \"b\", if: $b && $outer && $wrap) {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\", if: $wrap) {
      mutation ($wrap:Boolean!) {
        ... on Mutation @include(if: $wrap) {
          count: add(num: 1)
        }
      }
    },
    Fetch(service: \"a\", if: $outer && $wrap && !$b) {
      mutation ($b:Boolean!,$outer:Boolean!,$wrap:Boolean!) {
        ... on Mutation @skip(if: $b) {
          ... on Mutation @include(if: $wrap) {
            ... on Mutation @include(if: $outer) {
              create: addProduct(input: {name: \"new\", price: 1}) {
                id
              }
            }
          }
        }
      }
    },
  },
},""",
    )


def test_equal_root_fragments_around_another_field_keep_their_order() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($outer: Boolean!, $b: Boolean!) {
          ... on Mutation @include(if: $outer) {
            create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $b) { isExpensive }
          }
          count: add(num: 1)
          ... on Mutation @include(if: $outer) {
            create: addProduct(input: { name: \"new\", price: 1 }) { id }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $b && $outer) {
      mutation ($b:Boolean!,$outer:Boolean!) {
        ... on Mutation @include(if: $b) {
          ... on Mutation @include(if: $outer) {
            create: addProduct(input: {name: \"new\", price: 1}) {
              __typename
              id
              ... on Product @include(if: $b) {
                __typename
                price
                id
              }
            }
          }
        }
      }
    },
    Flatten(path: \"|[Mutation]|[Mutation].create\") {
      Fetch(service: \"b\", if: $b && $outer) {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
    Fetch(service: \"a\", if: $outer && !$b) {
      mutation ($b:Boolean!,$outer:Boolean!) {
        ... on Mutation @skip(if: $b) {
          ... on Mutation @include(if: $outer) {
            create: addProduct(input: {name: \"new\", price: 1}) {
              id
            }
          }
        }
      }
    },
  },
},""",
    )


def test_equal_root_fragments_of_one_fetch_keep_their_order() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($on: Boolean!) {
          a: multiply(by: 1) @include(if: $on)
          b: multiply(by: 2)
          a: multiply(by: 1)
          c: multiply(by: 3) @include(if: $on)
          d: multiply(by: 4)
          c: multiply(by: 3)
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    mutation ($on:Boolean!) {
      ... on Mutation @include(if: $on) {
        ...a
      }
      b: multiply(by: 2)
      ... on Mutation @skip(if: $on) {
        ...a
      }
      ... on Mutation @include(if: $on) {
        ...b
      }
      d: multiply(by: 4)
      ... on Mutation @skip(if: $on) {
        ...b
      }
    }
    fragment a on Mutation {
      a: multiply(by: 1)
    }
    fragment b on Mutation {
      c: multiply(by: 3)
    }
  },
},""",
    )


def test_equal_root_fragments_of_one_fetch_path_into_the_second() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($on: Boolean!) {
          ... on Mutation @include(if: $on) { a: multiply(by: 1) }
          b: multiply(by: 2)
          ... on Mutation @include(if: $on) {
            create: addProduct(input: { name: \"new\", price: 1 }) { isExpensive }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation ($on:Boolean!) {
        ... on Mutation @include(if: $on) {
          a: multiply(by: 1)
        }
        b: multiply(by: 2)
        ... on Mutation @include(if: $on) {
          create: addProduct(input: {name: \"new\", price: 1}) {
            __typename
            id
            ... on Product @include(if: $on) {
              __typename
              price
              id
            }
          }
        }
      }
    },
    Flatten(path: \"|[Mutation].create\") {
      Fetch(service: \"b\", if: $on) {
        {
          ... on Product {
            __typename
            price
            id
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


def test_field_selected_in_two_conditional_fragments_runs_once() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($a: Boolean!, $b: Boolean!) {
          ... on Mutation @include(if: $a) {
            create: addProduct(input: { name: \"new\", price: 1 }) { isExpensive }
          }
          ... on Mutation @include(if: $b) {
            create: addProduct(input: { name: \"new\", price: 1 }) { id }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $a || $b) {
      mutation ($a:Boolean!,$b:Boolean!) {
        ... on Mutation @include(if: $a) {
          create: addProduct(input: {name: \"new\", price: 1}) {
            __typename
            id
            ... on Product @include(if: $a) {
              __typename
              price
              id
            }
          }
        }
        ... on Mutation @include(if: $b) {
          create: addProduct(input: {name: \"new\", price: 1}) {
            id
          }
        }
      }
    },
    Flatten(path: \"|[Mutation].create\") {
      Fetch(service: \"b\", if: $a) {
        {
          ... on Product {
            __typename
            price
            id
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


def test_field_selected_twice_in_a_conditional_fragment_runs_once() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($a: Boolean!, $b: Boolean!) {
          ... on Mutation @include(if: $a) {
            create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $b) { isExpensive }
            create: addProduct(input: { name: \"new\", price: 1 }) { id }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $a) {
      mutation ($a:Boolean!,$b:Boolean!) {
        ... on Mutation @include(if: $a) {
          create: addProduct(input: {name: \"new\", price: 1}) @include(if: $b) {
            __typename
            id
            price
          }
          create: addProduct(input: {name: \"new\", price: 1}) {
            id
          }
        }
      }
    },
    Flatten(path: \"|[Mutation].create\") {
      Fetch(service: \"b\", if: $a && $b) {
        {
          ... on Product {
            __typename
            price
            id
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


def test_field_selected_twice_with_another_between_runs_at_its_first_selection_that_is_on() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($b: Boolean!) {
          create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $b) { isExpensive }
          count: add(num: 1)
          create: addProduct(input: { name: \"new\", price: 1 }) { id }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $b) {
      mutation ($b:Boolean!) {
        ... on Mutation @include(if: $b) {
          create: addProduct(input: {name: \"new\", price: 1}) {
            __typename
            id
            ... on Product @include(if: $b) {
              __typename
              price
              id
            }
          }
        }
      }
    },
    Flatten(path: \"|[Mutation].create\") {
      Fetch(service: \"b\", if: $b) {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
    Fetch(service: \"a\", if: !$b) {
      mutation ($b:Boolean!) {
        ... on Mutation @skip(if: $b) {
          create: addProduct(input: {name: \"new\", price: 1}) {
            id
          }
        }
      }
    },
  },
},""",
    )


def test_mutation_with_every_field_skipped_has_an_empty_plan() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($b: Boolean!) {
          add(num: 1) @include(if: $b) @skip(if: $b)
        }""",
        ),
        """QueryPlan {
  None,
},""",
    )


def test_neighbours_in_one_graph_wait_for_the_first_ones_entity_fetch() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation {
          create: addProduct(input: { name: \"new\", price: 599.99 }) {
            isExpensive
          }
          double: multiply(by: 2)
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"a\") {
      mutation {
        double: multiply(by: 2)
      }
    },
  },
},""",
    )


def test_selection_that_never_runs_is_left_out() raises:
    assert_equal(
        _plan(
            mutations.sdl(),
            """
        mutation ($a: Boolean!, $b: Boolean!) {
          create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $a) { id }
          count: add(num: 1)
          create: addProduct(input: { name: \"new\", price: 1 }) @include(if: $b) @skip(if: $b) { id }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\", if: $a) {
      mutation ($a:Boolean!) {
        create: addProduct(input: {name: \"new\", price: 1}) @include(if: $a) {
          id
        }
      }
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
