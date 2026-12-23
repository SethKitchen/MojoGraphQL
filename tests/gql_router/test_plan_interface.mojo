# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/interface.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import grouped_types_field_with_selections
from _fixtures import interface_value_type_explosion_shared_interface
from _fixtures import interface_value_type_explosion
from _fixtures import interface_field_narrowed_under_entity
from _fixtures import interface_field_narrowed_to_interface
from _fixtures import interface_field_narrowed
from _fixtures import corrupted_supergraph_node_id
from _fixtures import abstract_types
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_node_query_with_aliases_on_interface_field() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account: node(id: \"a1\") {
            __typename
          }
          chat: node(id: \"c1\") {
            __typename
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      account: node(id: \"a1\") {
        ...a
      }
      chat: node(id: \"c1\") {
        ...a
      }
    }
    fragment a on Node {
      __typename
    }
  },
},""",
    )


def test_node_query_with_inline_fragments_on_object_types() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account: node(id: \"a1\") {
            ... on Account {
              id
              username
            }
          }
          chat: node(id: \"c1\") {
            ... on Chat {
              id
              text
            }
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Parallel {
    Fetch(service: \"b\") {
      {
        chat: node(id: \"c1\") {
          __typename
          ... on Chat {
            id
            text
          }
        }
      }
    },
    Fetch(service: \"a\") {
      {
        account: node(id: \"a1\") {
          __typename
          ... on Account {
            id
            username
          }
        }
      }
    },
  },
},""",
    )


def test_node_query_with_cross_type_inline_fragments() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account: node(id: \"a1\") {
            ... on Chat {
              id
            }
          }
          chat: node(id: \"c1\") {
            ... on Account {
              id
            }
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Parallel {
    Fetch(service: \"a\") {
      {
        chat: node(id: \"c1\") {
          __typename
          ... on Account {
            id
          }
        }
      }
    },
    Fetch(service: \"b\") {
      {
        account: node(id: \"a1\") {
          __typename
          ... on Chat {
            id
          }
        }
      }
    },
  },
},""",
    )


def test_node_query_with_typename_and_cross_type_fragments() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account: node(id: \"a1\") {
            __typename
            ... on Chat {
              id
            }
          }
          chat: node(id: \"c1\") {
            __typename
            ... on Account {
              id
            }
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Parallel {
    Fetch(service: \"a\") {
      {
        chat: node(id: \"c1\") {
          __typename
          ... on Account {
            id
          }
        }
      }
    },
    Fetch(service: \"b\") {
      {
        account: node(id: \"a1\") {
          __typename
          ... on Chat {
            id
          }
        }
      }
    },
  },
},""",
    )


def test_direct_object_query_chat_by_id() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          chat(id: \"c1\") {
            id
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      chat(id: \"c1\") {
        id
      }
    }
  },
},""",
    )


def test_direct_object_query_account_by_id() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account(id: \"a1\") {
            id
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      account(id: \"a1\") {
        id
      }
    }
  },
},""",
    )


def test_object_query_with_nested_object_field() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          chat(id: \"c1\") {
            id
            text
            account {
              id
            }
          }
        }
      """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        chat(id: \"c1\") {
          __typename
          id
          text
        }
      }
    },
    Flatten(path: \"chat\") {
      Fetch(service: \"a\") {
        {
          ... on Chat {
            __typename
            id
          }
        } =>
        {
          ... on Chat {
            account {
              id
            }
          }
        }
      },
    },
  },
},""",
    )


def test_object_query_with_nested_list_field() raises:
    assert_equal(
        _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account(id: \"a1\") {
            id
            username
            chats {
              id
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
        account(id: \"a1\") {
          __typename
          id
          username
        }
      }
    },
    Flatten(path: \"account\") {
      Fetch(service: \"b\") {
        {
          ... on Account {
            __typename
            id
          }
        } =>
        {
          ... on Account {
            chats {
              id
            }
          }
        }
      },
    },
  },
},""",
    )


def test_node_query_with_id_on_interface_field() raises:
    with assert_raises():
        _ = _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          node(id: \"a1\") {
            id
          }
        }
        """,
            PlannerOverrideContext.default(),
        )


def test_node_query_with_multiple_type_fragments() raises:
    with assert_raises():
        _ = _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          node(id: \"a1\") {
            ... on Chat {
              id
            }
            ... on Account {
              id
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        )


def test_node_query_with_id_and_cross_type_fragment_overlap() raises:
    with assert_raises():
        _ = _plan(
            corrupted_supergraph_node_id.sdl(),
            """
        query {
          account: node(id: \"a1\") {
            id
            ... on Chat {
              id
            }
          }
          chat: node(id: \"c1\") {
            __typename
            ... on Account {
              id
            }
          }
        }
      """,
            PlannerOverrideContext.default(),
        )


def test_type_expand_interface_field() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        query {
          products {
            id
            reviews {
              id
            }
          }
        }
      ,""",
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
      Fetch(service: \"reviews\") {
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
          id
        }
      },
    },
  },
},""",
    )


def test_requires_on_field_with_args_test() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        {
          book: similar(id: \"p1\") {
            id
            sku
            delivery(zip: \"1234\") {
              fastestDelivery
              estimatedDelivery
            }
          }
          magazine: similar(id: \"p2\") {
            id
            sku
            delivery(zip: \"1234\") {
              fastestDelivery
              estimatedDelivery
            }
          }
        }
      ,""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        book: similar(id: \"p1\") {
          ...a
        }
        magazine: similar(id: \"p2\") {
          ...a
        }
      }
      fragment a on Product {
        __typename
        id
        sku
        dimensions {
          weight
          size
        }
      }
    },
    BatchFetch(service: \"inventory\") {
      {
        _e0 {
          paths: [
            \"book.@\"
            \"magazine.@\"
          ]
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
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Book {
            delivery(zip: \"1234\") {
              ...a
            }
          }
          ... on Magazine {
            delivery(zip: \"1234\") {
              ...a
            }
          }
        }
      }
      fragment a on DeliveryEstimates {
        fastestDelivery
        estimatedDelivery
      }
    },
  },
},""",
    )


def test_nested_interface_field_with_inline_fragments() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        query ($title: Boolean = true) {
          products {
            id
            reviews {
              product {
                id
                ... on Book @include(if: $title) {
                  title
                }
                ... on Magazine {
                  sku
                }
              }
            }
          }
        }
      ,""",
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
      Fetch(service: \"reviews\") {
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
    Parallel {
      Flatten(path: \"products.@.reviews.@.product|[Magazine]\") {
        Fetch(service: \"products\") {
          {
            ... on Magazine {
              __typename
              id
            }
          } =>
          {
            ... on Magazine {
              sku
            }
          }
        },
      },
      Flatten(path: \"products.@.reviews.@.product|[Book]\") {
        Fetch(service: \"books\", if: $title) {
          {
            ... on Book {
              __typename
              id
            }
          } =>
          {
            ... on Book {
              title
            }
          }
        },
      },
    },
  },
},""",
    )


def test_nested_interface_field_with_redundant_inline_fragments() raises:
    assert_equal(
        _plan(
            abstract_types.sdl(),
            """
        query ($title: Boolean = true) {
          products {
            id
            reviews {
              product {
                id
                ... on Book @include(if: $title) {
                  title
                  ... on Book {
                    sku
                  }
                }
                ... on Magazine {
                  sku
                }
              }
            }
          }
        }
      ,""",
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
      Fetch(service: \"reviews\") {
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
    Parallel {
      BatchFetch(service: \"products\") {
        {
          _e0 {
            paths: [
              \"products.@.reviews.@.product|[Magazine]\"
            ]
            {
              ... on Magazine {
                __typename
                id
              }
            }
          }
          _e1(if: $title) {
            paths: [
              \"products.@.reviews.@.product|[Book]\"
            ]
            {
              ... on Book {
                __typename
                id
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on Magazine {
              sku
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on Book {
              sku
            }
          }
        }
      },
      Flatten(path: \"products.@.reviews.@.product|[Book]\") {
        Fetch(service: \"books\", if: $title) {
          {
            ... on Book {
              __typename
              id
            }
          } =>
          {
            ... on Book {
              title
            }
          }
        },
      },
    },
  },
},""",
    )


def test_nested_interface_field_with_redundant_inline_fragments_other_type_order() raises:
    assert_equal(
        _plan(
            abstract_types.sdl().replace("Book", "Tome"),
            """
        query ($title: Boolean = true) {
          products {
            id
            reviews {
              product {
                id
                ... on Tome @include(if: $title) {
                  title
                  ... on Tome {
                    sku
                  }
                }
                ... on Magazine {
                  sku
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
        products {
          __typename
          id
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"reviews\") {
        {
          ... on Magazine {
            __typename
            id
          }
          ... on Tome {
            __typename
            id
          }
        } =>
        {
          ... on Magazine {
            reviews {
              ...a
            }
          }
          ... on Tome {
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
    Parallel {
      BatchFetch(service: \"products\") {
        {
          _e0 {
            paths: [
              \"products.@.reviews.@.product|[Magazine]\"
            ]
            {
              ... on Magazine {
                __typename
                id
              }
            }
          }
          _e1(if: $title) {
            paths: [
              \"products.@.reviews.@.product|[Tome]\"
            ]
            {
              ... on Tome {
                __typename
                id
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on Magazine {
              sku
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on Tome {
              sku
            }
          }
        }
      },
      Flatten(path: \"products.@.reviews.@.product|[Tome]\") {
        Fetch(service: \"books\", if: $title) {
          {
            ... on Tome {
              __typename
              id
            }
          } =>
          {
            ... on Tome {
              title
            }
          }
        },
      },
    },
  },
},""",
    )


def test_interface_field_narrowed_in_a_subgraph_gets_no_other_types_there() raises:
    assert_equal(
        _plan(
            interface_field_narrowed.sdl(),
            """{ media { ... on Movie { length } ... on Book { title } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        ... on Book {
          title
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            interface_field_narrowed.sdl(),
            """{ media { ... on Book { title } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        ... on Book {
          title
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            interface_field_narrowed.sdl(),
            """{ media { id ... on Movie { length } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        id
      }
    }
  },
},""",
    )


def test_interface_field_narrowed_to_another_interface() raises:
    assert_equal(
        _plan(
            interface_field_narrowed_to_interface.sdl(),
            """{ media { ... on Book { pages } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        ... on Book {
          pages
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            interface_field_narrowed_to_interface.sdl(),
            """{ media { id ... on Movie { length } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        id
      }
    }
  },
},""",
    )


def test_interface_field_narrowed_under_an_entity_reads_its_fields_there() raises:
    assert_equal(
        _plan(
            interface_field_narrowed_under_entity.sdl(),
            """{ shelf { media { id } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shelf {
        media {
          id
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            interface_field_narrowed_under_entity.sdl(),
            """{ shelf { media { id ... on Book { title } } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shelf {
        media {
          __typename
          id
          ... on Book {
            title
          }
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            interface_field_narrowed_under_entity.sdl(),
            """{ shelf { media { ... on Movie { title } ... on Book { title } } } }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shelf {
        media {
          __typename
          ... on Book {
            title
          }
        }
      }
    }
  },
},""",
    )


def test_interface_field_value_type_from_another_subgraph() raises:
    assert_equal(
        _plan(
            interface_value_type_explosion.sdl(),
            """
        query {
          products {
            dimensions {
              size
              weight
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        products {
          __typename
          ... on Book {
            __typename
            id
          }
          ... on Magazine {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"b\") {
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
  },
},""",
    )


def test_interface_in_two_subgraphs_field_value_type_from_one_of_them() raises:
    assert_equal(
        _plan(
            interface_value_type_explosion_shared_interface.sdl(),
            """
        query {
          products {
            dimensions {
              size
              weight
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        products {
          __typename
          ... on Book {
            __typename
            id
          }
          ... on Magazine {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"b\") {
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
  },
},""",
    )


def test_types_grouped_only_where_both_are_for_a_field_with_selections() raises:
    assert_equal(
        _plan(
            grouped_types_field_with_selections.sdl(),
            """{ media { ... on Book { author { name } } ... on Movie { author { name } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"catalog\") {
      {
        media {
          __typename
          ... on Movie {
            author {
              __typename
              id
            }
          }
          ... on Book {
            __typename
            id
          }
        }
      }
    },
    BatchFetch(service: \"books\") {
      {
        _e0 {
          paths: [
            \"media.@|[Book]\"
          ]
          {
            ... on Book {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"media.@|[Movie].author\"
          ]
          {
            ... on Person {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Book {
            author {
              ...a
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Person {
            ...a
          }
        }
      }
      fragment a on Person {
        name
      }
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
