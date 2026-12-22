# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/union.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import several_type_parent_field_types
from _fixtures import group_key_route
from _fixtures import group_key_resolvable
from _fixtures import union_member_entity_fields
from _fixtures import union_intersection
from _fixtures import partial_union
from _fixtures import partial_union_complex
from _fixtures import union_overfetching
from _fixtures import union_list
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_union_member_resolvable() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          media {
            ... on Book {
              title
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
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


def test_union_member_unresolvable() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          media {
            ... on Movie {
              title
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
      }
    }
  },
},""",
    )


def test_union_member_mix() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          media {
            __typename
            ... on Book {
              title
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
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


def test_union_member_entity_call() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          aMedia {
            __typename
            ... on Book {
              title
              aTitle
              bTitle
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
        aMedia {
          __typename
          ... on Book {
            __typename
            title
            aTitle
            id
          }
        }
      }
    },
    Flatten(path: \"aMedia|[Book]\") {
      Fetch(service: \"b\") {
        {
          ... on Book {
            __typename
            id
          }
        } =>
        {
          ... on Book {
            bTitle
          }
        }
      },
    },
  },
},""",
    )


def test_union_member_entity_call_many_local() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          viewer {
            song {
              __typename
              ... on Song {
                title
                aTitle
              }
              ... on Movie {
                title
                bTitle
              }
              ... on Book {
                title
                aTitle
                bTitle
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
        viewer {
          song {
            __typename
            ... on Song {
              title
              aTitle
            }
            ... on Book {
              __typename
              title
              aTitle
              id
            }
          }
        }
      }
    },
    Flatten(path: \"viewer.song|[Book]\") {
      Fetch(service: \"b\") {
        {
          ... on Book {
            __typename
            id
          }
        } =>
        {
          ... on Book {
            bTitle
          }
        }
      },
    },
  },
},""",
    )


def test_union_member_entity_call_many() raises:
    assert_equal(
        _plan(
            union_intersection.sdl(),
            """
        query {
          viewer {
            media {
              __typename
              ... on Song {
                title
                aTitle
              }
              ... on Movie {
                title
                bTitle
              }
              ... on Book {
                title
                aTitle
                bTitle
              }
            }
            book {
              __typename
              ... on Song {
                title
                aTitle
              }
              ... on Movie {
                title
                bTitle
              }
              ... on Book {
                title
                aTitle
                bTitle
              }
            }
            song {
              __typename
              ... on Song {
                title
                aTitle
              }
              ... on Movie {
                title
                bTitle
              }
              ... on Book {
                title
                aTitle
                bTitle
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: \"b\") {
        {
          viewer {
            media {
              ...a
            }
            book {
              ...a
            }
          }
        }
        fragment a on ViewerMedia {
          __typename
          ... on Book {
            bTitle
          }
        }
      },
      Fetch(service: \"a\") {
        {
          viewer {
            media {
              __typename
              ... on Book {
                ...a
              }
            }
            book {
              __typename
              ... on Book {
                ...a
              }
            }
            song {
              __typename
              ... on Song {
                title
                aTitle
              }
              ... on Book {
                __typename
                title
                aTitle
                id
              }
            }
          }
        }
        fragment a on Book {
          aTitle
          title
        }
      },
    },
    Flatten(path: \"viewer.song|[Book]\") {
      Fetch(service: \"b\") {
        {
          ... on Book {
            __typename
            id
          }
        } =>
        {
          ... on Book {
            bTitle
          }
        }
      },
    },
  },
},""",
    )


def test_partial_union_member_only_in_one_subgraph() raises:
    assert_equal(
        _plan(
            partial_union.sdl(),
            """
        query {
          getResponse {
            message
            actions {
              __typename
              ... on Alpha {
                id
                value
              }
              ... on Beta {
                id
                name
                details
              }
              ... on Gamma {
                id
                label
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      getResponse {
        message
        actions {
          __typename
          ... on Alpha {
            id
            value
          }
          ... on Beta {
            id
            name
            details
          }
          ... on Gamma {
            id
            label
          }
        }
      }
    }
  },
},""",
    )


def test_partial_union_members_missing_from_other_subgraph_only() raises:
    assert_equal(
        _plan(
            partial_union.sdl(),
            """
        query {
          getResponse {
            actions {
              __typename
              ... on Beta {
                name
              }
              ... on Gamma {
                label
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      getResponse {
        actions {
          __typename
          ... on Beta {
            name
          }
          ... on Gamma {
            label
          }
        }
      }
    }
  },
},""",
    )


def test_nested_partial_union_entity_representable_a_path_keeps_only_common_members() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query {
          rootA {
            wrapper {
              actions {
                __typename
                ... on Common {
                  label
                }
                ... on OnlyA {
                  a
                }
                ... on OnlyB {
                  b
                }
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      rootA {
        wrapper {
          actions {
            __typename
            ... on Common {
              label
            }
          }
        }
      }
    }
  },
},""",
    )


def test_nested_partial_union_entity_representable_b_path_keeps_only_common_members() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query {
          rootB {
            wrapper {
              actions {
                __typename
                ... on Common {
                  label
                }
                ... on OnlyA {
                  a
                }
                ... on OnlyB {
                  b
                }
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      rootB {
        wrapper {
          actions {
            __typename
            ... on Common {
              label
            }
          }
        }
      }
    }
  },
},""",
    )


def test_nested_partial_union_missing_member_from_pinned_path_falls_back_to_typename() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query {
          rootA {
            wrapper {
              actions {
                __typename
                ... on OnlyB {
                  b
                }
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      rootA {
        wrapper {
          actions {
            __typename
          }
        }
      }
    }
  },
},""",
    )


def test_nested_partial_union_ambiguous_shareable_path_keeps_only_common_members() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query {
          shared {
            wrapper {
              actions {
                __typename
                ... on Common {
                  label
                }
                ... on OnlyA {
                  a
                }
                ... on OnlyB {
                  b
                }
              }
            }
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shared {
        wrapper {
          actions {
            __typename
            ... on Common {
              label
            }
          }
        }
      }
    }
  },
},""",
    )


def test_nested_partial_union_uses_members_from_subgraph_reached_by_entity_move() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query {
          rootA {
            bWrapper {
              actions {
                __typename
                ... on Common {
                  label
                }
                ... on OnlyA {
                  a
                }
                ... on OnlyB {
                  b
                }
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
        rootA {
          __typename
          id
        }
      }
    },
    Flatten(path: \"rootA\") {
      Fetch(service: \"b\") {
        {
          ... on Container {
            __typename
            id
          }
        } =>
        {
          ... on Container {
            bWrapper {
              actions {
                __typename
                ... on Common {
                  label
                }
                ... on OnlyB {
                  b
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


def test_union_overfetching_test() raises:
    assert_equal(
        _plan(
            union_overfetching.sdl(),
            """
        query {
          review {
            ... on AnonymousReview {
              product {
                b
              }
            }
            ... on UserReview {
              product {
                c
                d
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
        review {
          __typename
          ... on AnonymousReview {
            product {
              ...a
            }
          }
          ... on UserReview {
            product {
              ...a
            }
          }
        }
      }
      fragment a on Product {
        __typename
        id
      }
    },
    Parallel {
      Flatten(path: \"review|[UserReview].product\") {
        Fetch(service: \"d\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              d
            }
          }
        },
      },
      Flatten(path: \"review|[UserReview].product\") {
        Fetch(service: \"c\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              c
            }
          }
        },
      },
      Flatten(path: \"review|[AnonymousReview].product\") {
        Fetch(service: \"b\") {
          {
            ... on Product {
              __typename
              id
            }
          } =>
          {
            ... on Product {
              b
            }
          }
        },
      },
    },
  },
},""",
    )


def test_union_list_test() raises:
    # The text of this port. Upstream `fragment_groups.rs`, which is not
    # ported, writes the type conditions in another order or as one path.
    assert_equal(
        _plan(
            union_list.sdl(),
            """
        {
          orders {
            ... on OrdersPageConnections {
              items {
                id
                items {
                  ... on PaperBook {
                    product {
                      id
                      name
                      slug
                    }
                  }
                  ... on DigitalBook {
                    product {
                      id
                      name
                      slug
                    }
                  }
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        orders {
          __typename
          ... on OrdersPageConnections {
            items {
              id
              items {
                __typename
                ... on PaperBook {
                  product {
                    ...a
                  }
                }
                ... on DigitalBook {
                  product {
                    ...a
                  }
                }
              }
            }
          }
        }
      }
      fragment a on Product {
        __typename
        id
      }
    },
    Flatten(path: \"orders|[OrdersPageConnections].items.@.items.@.product\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            name
            slug
          }
        }
      },
    },
  },
},""",
    )


def test_union_members_ask_only_for_their_own_entity_fields() raises:
    assert_equal(
        _plan(
            union_member_entity_fields.sdl(),
            """
        {
          card {
            components {
              __typename
              ... on ComponentA { product { id a } }
              ... on ComponentB { product { id b } }
              ... on ComponentC { product { id c } }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"card\") {
      {
        card {
          components {
            __typename
            ... on ComponentA {
              product {
                ...a
              }
            }
            ... on ComponentB {
              product {
                ...a
              }
            }
            ... on ComponentC {
              product {
                ...a
              }
            }
          }
        }
      }
      fragment a on Product {
        __typename
        id
      }
    },
    BatchFetch(service: \"product\") {
      {
        _e0 {
          paths: [
            \"card.components.@|[ComponentC].product\"
          ]
          {
            ... on Product {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"card.components.@|[ComponentB].product\"
          ]
          {
            ... on Product {
              __typename
              id
            }
          }
        }
        _e2 {
          paths: [
            \"card.components.@|[ComponentA].product\"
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
          ... on Product {
            c
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            b
          }
        }
        _e2: _entities(representations: $__batch_reps_2) {
          ... on Product {
            a
          }
        }
      }
    },
  },
},""",
    )


def test_conditional_member_inside_a_conditional_union_type_condition() raises:
    assert_equal(
        _plan(
            union_member_entity_fields.sdl(),
            """
        query($a: Boolean!, $b: Boolean!) {
          card {
            components {
              ... on Component @skip(if: $a) {
                ... on ComponentC @skip(if: $b) {
                  product { b }
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"card\") {
      query ($a:Boolean!,$b:Boolean!) {
        card {
          components {
            ... on Component @skip(if: $a) {
              __typename
              ... on ComponentC {
                product @skip(if: $b) {
                  __typename
                  id
                }
              }
            }
          }
        }
      }
    },
    Flatten(path: \"card.components.@|[Component]|[ComponentC].product\") {
      Fetch(service: \"product\", if: !$a && !$b) {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            b
          }
        }
      },
    },
  },
},""",
    )


def test_conditional_union_type_condition_keeps_only_common_members() raises:
    assert_equal(
        _plan(
            partial_union_complex.sdl(),
            """
        query($v: Boolean!) {
          rootA {
            wrapper {
              actions {
                ... on Action @skip(if: $v) {
                  __typename
                  ... on Common {
                    label
                  }
                  ... on OnlyA {
                    a
                  }
                  ... on OnlyB {
                    b
                  }
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      rootA {
        wrapper {
          actions {
            ... on Action @skip(if: $v) {
              __typename
              ... on Common {
                label
              }
            }
          }
        }
      }
    }
  },
},""",
    )


def test_conditional_union_type_condition_on_its_own_field_include_mixed_members() raises:
    assert_equal(
        _plan(
            union_member_entity_fields.sdl(),
            """
        query($v: Boolean!) {
          card {
            components {
              ... on Component @include(if: $v) {
                __typename
                ... on ComponentA { product { id a } }
                ... on ComponentC { product { id c } }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"card\") {
      query ($v:Boolean!) {
        card {
          components {
            ... on Component @include(if: $v) {
              __typename
              ... on ComponentA {
                product {
                  ...a
                }
              }
              ... on ComponentC {
                product {
                  ...a
                }
              }
            }
          }
        }
      }
      fragment a on Product {
        __typename
        id
      }
    },
    BatchFetch(service: \"product\") {
      {
        _e0(if: $v) {
          paths: [
            \"card.components.@|[Component]|[ComponentC].product\"
          ]
          {
            ... on Product {
              __typename
              id
            }
          }
        }
        _e1(if: $v) {
          paths: [
            \"card.components.@|[Component]|[ComponentA].product\"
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
          ... on Product {
            c
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            a
          }
        }
      }
    },
  },
},""",
    )


def test_conditional_union_type_condition_on_its_own_field_include_grouped_members() raises:
    # The text of this port. Upstream `fragment_groups.rs`, which is not
    # ported, writes the type conditions in another order or as one path.
    assert_equal(
        _plan(
            union_member_entity_fields.sdl(),
            """
        query($v: Boolean!) {
          card {
            components {
              ... on Component @include(if: $v) {
                __typename
                ... on ComponentA { product { id a } }
                ... on ComponentC { product { id a } }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"card\") {
      query ($v:Boolean!) {
        card {
          components {
            ... on Component @include(if: $v) {
              __typename
              ... on ComponentA {
                product {
                  ...a
                }
              }
              ... on ComponentC {
                product {
                  ...a
                }
              }
            }
          }
        }
      }
      fragment a on Product {
        __typename
        id
      }
    },
    BatchFetch(service: \"product\") {
      {
        _e0(if: $v) {
          paths: [
            \"card.components.@|[Component]|[ComponentC].product\"
            \"card.components.@|[Component]|[ComponentA].product\"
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
          ... on Product {
            a
          }
        }
      }
    },
  },
},""",
    )


def test_fragments_on_types_resolvable_in_other_subgraphs_stay_apart() raises:
    assert_equal(
        _plan(
            group_key_resolvable.sdl(),
            """{ media { ... on Book { title } ... on Movie { title } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        media {
          __typename
          ... on Book {
            __typename
            id
          }
          ... on Movie {
            __typename
            id
          }
        }
      }
    },
    Parallel {
      Flatten(path: \"media.@|[Movie]\") {
        Fetch(service: \"c\") {
          {
            ... on Movie {
              __typename
              id
            }
          } =>
          {
            ... on Movie {
              title
            }
          }
        },
      },
      Flatten(path: \"media.@|[Book]\") {
        Fetch(service: \"b\") {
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


def test_fragments_on_types_that_get_their_key_another_way_stay_apart() raises:
    assert_equal(
        _plan(
            group_key_route.sdl(),
            """{ media { ... on Book { title } ... on Movie { title } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"s\") {
      {
        media {
          __typename
          ... on Book {
            __typename
            details {
              code
            }
          }
          ... on Movie {
            __typename
            details {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"media.@|[Movie].details\") {
      Fetch(service: \"o\") {
        {
          ... on Details {
            __typename
            id
          }
        } =>
        {
          ... on Details {
            code
          }
        }
      },
    },
    BatchFetch(service: \"t\") {
      {
        _e0 {
          paths: [
            \"media.@|[Movie]\"
          ]
          {
            ... on Movie {
              __typename
              details {
                code
              }
            }
          }
        }
        _e1 {
          paths: [
            \"media.@|[Book]\"
          ]
          {
            ... on Book {
              __typename
              details {
                code
              }
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Movie {
            title
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Book {
            title
          }
        }
      }
    },
  },
},""",
    )


def test_several_type_condition_kept_when_the_field_type_differs_per_type() raises:
    # The text of this port. Upstream `fragment_groups.rs`, which is not
    # ported, writes the type conditions in another order or as one path.
    assert_equal(
        _plan(
            several_type_parent_field_types.sdl(),
            """
        {
          a {
            ... on T1 {
              r {
                ... on X { child { price(currency: \"USD\") } }
                ... on Y { child { price(currency: \"USD\") } }
              }
            }
            ... on T2 {
              r {
                ... on X { child { price(currency: \"USD\") } }
                ... on Y { child { price(currency: \"USD\") } }
                ... on Z { child { price(currency: \"EUR\") } }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        a {
          __typename
          ... on T1 {
            r {
              __typename
              ... on X {
                ...a
              }
              ... on Y {
                ...c
              }
            }
          }
          ... on T2 {
            r {
              __typename
              ... on X {
                ...a
              }
              ... on Y {
                ...c
              }
              ... on Z {
                child {
                  ...b
                }
              }
            }
          }
        }
      }
      fragment a on X {
        child {
          ...b
        }
      }
      fragment b on Child {
        __typename
        id
      }
      fragment c on Y {
        child {
          ...b
        }
      }
    },
    BatchFetch(service: \"b\") {
      {
        _e0 {
          paths: [
            \"a.@|[T2].r.@|[Z].child\"
          ]
          {
            ... on Child {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"a.@|[T2].r.@|[X|Y].child\"
            \"a.@|[T1].r.@.child\"
          ]
          {
            ... on Child {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Child {
            price(currency: \"EUR\")
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Child {
            price(currency: \"USD\")
          }
        }
      }
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
