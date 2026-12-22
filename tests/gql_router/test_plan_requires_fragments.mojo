# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`query_planner/tests/requires_fragments.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

from _fixtures import requires_union_crossed_keys
from _fixtures import requires_inapplicable_root_fragment
from _fixtures import requires_with_fragments
from _fixtures import requires_union_type_condition
from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
)


def test_requires_with_fragments_on_interfaces() raises:
    assert_equal(
        _plan(
            requires_with_fragments.sdl(),
            """
        query {
          userFromA {
            permissions
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        userFromA {
          __typename
          id
          profile {
            __typename
            displayName
            ... on GuestAccount {
              guestToken
              accountType
            }
            ... on AdminAccount {
              adminLevel
              accountType
            }
          }
        }
      }
    },
    Flatten(path: \"userFromA\") {
      Fetch(service: \"b\") {
        {
          ... on User {
            __typename
            profile {
              displayName
              ... on AdminAccount {
                accountType
                adminLevel
              }
              ... on GuestAccount {
                accountType
                guestToken
              }
            }
            id
          }
        } =>
        {
          ... on User {
            permissions
          }
        }
      },
    },
  },
},""",
    )


def test_requires_with_union_type_condition() raises:
    assert_equal(
        _plan(
            requires_union_type_condition.sdl(),
            """
        query {
          products {
            price
          }
        }
        """,
            PlannerOverrideContext.default(),
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"catalog\") {
      {
        products {
          __typename
          id
          book {
            title
          }
        }
      }
    },
    Flatten(path: \"products.@\") {
      Fetch(service: \"pricing\") {
        {
          ... on Product {
            __typename
            book {
              title
            }
            id
          }
        } =>
        {
          ... on Product {
            price
          }
        }
      },
    },
  },
},""",
    )


def test_requires_root_fragment_on_inapplicable_type() raises:
    assert_equal(
        _plan(
            requires_inapplicable_root_fragment.sdl(),
            """
        query {
          products {
            isExpensive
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


def test_conditional_requires_stay_out_of_an_unconditional_call() raises:
    assert_equal(
        _plan(
            requires_with_fragments.sdl(),
            """
        query ($skip: Boolean!) {
          userFromA {
            basicPermissions
            permissions @skip(if: $skip)
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      query ($skip:Boolean!) {
        userFromA {
          __typename
          id
          ... on User @skip(if: $skip) {
            __typename
            profile {
              __typename
              displayName
              ... on GuestAccount {
                guestToken
                accountType
              }
              ... on AdminAccount {
                adminLevel
                accountType
              }
            }
            id
          }
          profile {
            __typename
            displayName
          }
        }
      }
    },
    BatchFetch(service: \"b\") {
      {
        _e0 {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
              }
              id
            }
          }
        }
        _e1(if: !$skip) {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
                ... on AdminAccount {
                  accountType
                  adminLevel
                }
                ... on GuestAccount {
                  accountType
                  guestToken
                }
              }
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            basicPermissions
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            permissions
          }
        }
      }
    },
  },
},""",
    )


def test_merged_conditional_inputs_stay_out_of_an_unconditional_call() raises:
    assert_equal(
        _plan(
            requires_with_fragments.sdl(),
            """
        query ($skip: Boolean!, $include: Boolean!) {
          userFromA {
            basicPermissions
            permissions @skip(if: $skip)
            other: permissions @include(if: $include)
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      query ($include:Boolean!,$skip:Boolean!) {
        userFromA {
          __typename
          id
          ... on User @include(if: $include) {
            ...a
          }
          ... on User @skip(if: $skip) {
            ...a
          }
          profile {
            __typename
            displayName
          }
        }
      }
      fragment a on User {
        __typename
        profile {
          __typename
          displayName
          ... on GuestAccount {
            guestToken
            accountType
          }
          ... on AdminAccount {
            adminLevel
            accountType
          }
        }
        id
      }
    },
    BatchFetch(service: \"b\") {
      {
        _e0 {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
              }
              id
            }
          }
        }
        _e1(if: !$skip || $include) {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
                ... on AdminAccount {
                  accountType
                  adminLevel
                }
                ... on GuestAccount {
                  accountType
                  guestToken
                }
              }
              id
            }
          }
        }
      }
      ($include:Boolean!,$skip:Boolean!) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            basicPermissions
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            ... on User @skip(if: $skip) {
              permissions
            }
            ... on User @include(if: $include) {
              other: permissions
            }
          }
        }
      }
    },
  },
},""",
    )


def test_merged_conditional_requires_stay_out_of_an_unconditional_call() raises:
    assert_equal(
        _plan(
            requires_with_fragments.sdl(),
            """
        query ($skip: Boolean!, $include: Boolean!) {
          userFromA {
            basicPermissions
            permissions @skip(if: $skip)
          }
          userFromA @include(if: $include) {
            permissions
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      query ($include:Boolean!,$skip:Boolean!) {
        userFromA {
          __typename
          id
          ... on User @skip(if: $skip) {
            ...a
          }
          profile {
            __typename
            displayName
          }
        }
        userFromA @include(if: $include) {
          ...a
        }
      }
      fragment a on User {
        __typename
        profile {
          __typename
          displayName
          ... on GuestAccount {
            guestToken
            accountType
          }
          ... on AdminAccount {
            adminLevel
            accountType
          }
        }
        id
      }
    },
    BatchFetch(service: \"b\") {
      {
        _e0 {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
              }
              id
            }
          }
        }
        _e1(if: !$skip) {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
                ... on AdminAccount {
                  accountType
                  adminLevel
                }
                ... on GuestAccount {
                  accountType
                  guestToken
                }
              }
              id
            }
          }
        }
        _e2(if: $include) {
          paths: [
            \"userFromA\"
          ]
          {
            ... on User {
              __typename
              profile {
                displayName
                ... on AdminAccount {
                  accountType
                  adminLevel
                }
                ... on GuestAccount {
                  accountType
                  guestToken
                }
              }
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            basicPermissions
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            ...a
          }
        }
        _e2: _entities(representations: $__batch_reps_2) {
          ... on User {
            ...a
          }
        }
      }
      fragment a on User {
        permissions
      }
    },
  },
},""",
    )


def test_requires_over_union_members_with_crossed_keys() raises:
    assert_equal(
        _plan(
            requires_union_crossed_keys.sdl(),
            """
        query {
          holder {
            computed
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"r\") {
      {
        holder {
          __typename
          id
          u {
            __typename
            ... on B {
              __typename
              id
            }
            ... on A {
              __typename
              id
            }
          }
        }
      }
    },
    Parallel {
      Flatten(path: \"holder.u.@|[B]\") {
        Fetch(service: \"x\") {
          {
            ... on B {
              __typename
              id
            }
          } =>
          {
            ... on B {
              yk
            }
          }
        },
      },
      Flatten(path: \"holder.u.@|[A]\") {
        Fetch(service: \"y\") {
          {
            ... on A {
              __typename
              id
            }
          } =>
          {
            ... on A {
              xk
            }
          }
        },
      },
    },
    Parallel {
      Flatten(path: \"holder.u.@|[B]\") {
        Fetch(service: \"y\") {
          {
            ... on B {
              __typename
              yk
            }
          } =>
          {
            ... on B {
              bField
            }
          }
        },
      },
      Flatten(path: \"holder.u.@|[A]\") {
        Fetch(service: \"x\") {
          {
            ... on A {
              __typename
              xk
            }
          } =>
          {
            ... on A {
              aField
            }
          }
        },
      },
    },
    Flatten(path: \"holder\") {
      Fetch(service: \"z\") {
        {
          ... on Holder {
            __typename
            u {
              ... on A {
                aField
              }
              ... on B {
                bField
              }
            }
            id
          }
        } =>
        {
          ... on Holder {
            computed
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
