# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `1a29df9`
`bin/router/src/query_planner/tests/requires_fragments.rs`. Each test plans an
operation and compares the plan with the upstream `Display` snapshot.
"""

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
          profile {
            __typename
            displayName
          }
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
        }
      }
    },
    BatchFetch(service: \"b\") {
      {
        _e0(if: !$skip) {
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
        _e1 {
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
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            permissions
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            basicPermissions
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
          profile {
            __typename
            displayName
          }
          ... on User @skip(if: $skip) {
            ...a
          }
          ... on User @include(if: $include) {
            ...a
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
        _e0(if: !$skip || $include) {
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
        _e1 {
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
      }
      ($include:Boolean!,$skip:Boolean!) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            ... on User @include(if: $include) {
              other: permissions
            }
            ... on User @skip(if: $skip) {
              permissions
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            basicPermissions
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
          profile {
            __typename
            displayName
          }
          ... on User @skip(if: $skip) {
            ...a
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
        _e0(if: $include) {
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
        _e2 {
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
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on User {
            ...a
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on User {
            ...a
          }
        }
        _e2: _entities(representations: $__batch_reps_2) {
          ... on User {
            basicPermissions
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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
