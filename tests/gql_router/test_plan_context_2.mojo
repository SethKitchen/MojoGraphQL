# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`src/query_planner/tests/context.rs`. Each test plans an operation and compares
the plan with the upstream `Display` snapshot.
"""

from _fixtures import context_merged_arguments
from _fixtures import context_cross
from _fixtures import context_interface_implementation
from _fixtures import context_shared_duck
from _fixtures import context_basic
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_two_root_fields_batch_into_one_fetch() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { txs { amount } } secondUsers { txs { amount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          ...a
        }
        secondUsers {
          ...a
        }
      }
      fragment a on User {
        __typename
        currency
        txs {
          __typename
          id
        }
      }
    },
    BatchFetch(service: \"a\") {
      {
        _e0 {
          paths: [
            \"secondUsers.@.txs.@\"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"users.@.txs.@\"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
      }
      ($__context_1:String,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Transaction {
            amount(code: $__context_1)
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      }
    },
  },
},""",
    )


def test_union_context_with_type_conditions() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ viewer { ... on User { txs { fromUnion } } ... on Other { txs { fromUnion } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        viewer {
          __typename
          ... on User {
            __typename
            currency
            txs {
              ...a
            }
          }
          ... on Other {
            __typename
            currency
            txs {
              ...a
            }
          }
        }
      }
      fragment a on Transaction {
        __typename
        id
      }
    },
    BatchFetch(service: \"a\") {
      {
        _e0 {
          paths: [
            \"viewer|[Other].txs.@\"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"viewer|[User].txs.@\"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
      }
      ($__context_1:String,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Transaction {
            fromUnion(code: $__context_1)
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Transaction {
            fromUnion(code: $__context_0)
          }
        }
      }
    },
  },
},""",
    )


def test_unrelated_objects_share_a_context_name() raises:
    assert_equal(
        _plan(
            context_shared_duck.sdl(),
            """{ foo { u { field } } bar { u { field } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        foo {
          __typename
          prop
          u {
            ...a
          }
        }
        bar {
          __typename
          prop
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
    BatchFetch(service: \"a\") {
      {
        _e0 {
          paths: [
            \"bar.u\"
          ]
          {
            ... on U {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            \"foo.u\"
          ]
          {
            ... on U {
              __typename
              id
            }
          }
        }
      }
      ($__context_1:String,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on U {
            field(a: $__context_1)
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on U {
            field(a: $__context_0)
          }
        }
      }
    },
  },
},""",
    )


def test_per_type_contextual_fields_under_other_aliases_stay_apart() raises:
    assert_equal(
        _plan(
            context_interface_implementation.sdl(),
            """
        query ($v15: Boolean! = false, $v4: Boolean!, $v6: Boolean! = false) {
          accounts {
            ... @skip(if: $v15) {
              wallet {
                discount
                ... {
                  a3_discount: discount @skip(if: $v6)
                  discount @skip(if: $v4)
                }
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      query ($v15:Boolean!=false) {
        accounts {
          __typename
          ... on Guest {
            __typename
            plan @skip(if: $v15)
            wallet @skip(if: $v15) {
              ...a
            }
          }
          ... on Member {
            __typename
            plan @skip(if: $v15)
            wallet @skip(if: $v15) {
              ...a
            }
          }
        }
      }
      fragment a on Wallet {
        __typename
        id
      }
    },
    BatchFetch(service: \"a\") {
      {
        _e0(if: !$v15) {
          paths: [
            \"accounts.@|[Member].wallet\"
          ]
          {
            ... on Wallet {
              __typename
              id
            }
          }
        }
        _e1(if: !$v15) {
          paths: [
            \"accounts.@|[Guest].wallet\"
          ]
          {
            ... on Wallet {
              __typename
              id
            }
          }
        }
      }
      ($v15:Boolean!=false,$v4:Boolean!,$v6:Boolean!=false,$__context_1:String,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Wallet {
            ... on Wallet @skip(if: $v4) {
              ...a
            }
            ... on Wallet @skip(if: $v6) {
              a3_discount: discount(plan: $__context_1)
            }
            ... on Wallet @skip(if: $v15) {
              ...a
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Wallet {
            ... on Wallet @skip(if: $v4) {
              ...b
            }
            ... on Wallet @skip(if: $v6) {
              a3_discount: discount(plan: $__context_0)
            }
            ... on Wallet @skip(if: $v15) {
              ...b
            }
          }
        }
      }
      fragment a on Wallet {
        ... on Wallet {
          discount(plan: $__context_1)
        }
      }
      fragment b on Wallet {
        ... on Wallet {
          discount(plan: $__context_0)
        }
      }
    },
  },
},""",
    )


def test_same_context_value_under_a_condition_shares_its_variable() raises:
    assert_equal(
        _plan(
            context_cross.sdl(),
            """
        query ($a: Boolean!, $b: Boolean!) {
          user {
            lastTransaction {
              ... @include(if: $a) {
                amountInUserCurrency
              }
              ... @skip(if: $b) {
                amountInUserCurrency
              }
            }
          }
        }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        user {
          __typename
          id
          userCurrency {
            isoCode
          }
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
        ($a:Boolean!,$b:Boolean!,$__context_0:String) {
          ... on User {
            __typename
            id
            lastTransaction {
              ... on Transaction @include(if: $a) {
                __typename
                id
                ... on Transaction @include(if: $a) {
                  ...a
                }
              }
              ... on Transaction @skip(if: $b) {
                __typename
                id
                ... on Transaction @skip(if: $b) {
                  ...a
                }
              }
            }
          }
        }
        fragment a on Transaction {
          amountInUserCurrency(currencyCode: $__context_0)
        }
      },
    },
  },
},""",
    )


def test_context_fields_under_a_conditional_field_merge_into_their_fragment() raises:
    assert_equal(
        _plan(
            context_merged_arguments.sdl(),
            """query ($a: Boolean!) { customer { accounts @include(if: $a) { foo { id } bar { id } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      query ($a:Boolean!) {
        customer {
          __typename
          id
          ... on Customer @include(if: $a) {
            __typename
            identifiers {
              __typename
              id5
              id
              id2
              id3
            }
            mid
            id
          }
        }
      }
    },
    Parallel {
      Flatten(path: \"customer.identifiers\") {
        Fetch(service: \"a\", if: $a) {
          {
            ... on Identifiers {
              __typename
              id2
              id3
              id
            }
          } =>
          {
            ... on Identifiers {
              wid
            }
          }
        },
      },
      Flatten(path: \"customer\") {
        Fetch(service: \"c\", if: $a) {
          {
            ... on Customer {
              __typename
              id
            }
          } =>
          ($__context_0:ID,$__context_1:ID) {
            ... on Customer {
              __typename
              id
              accounts {
                __typename
                id
                foo(ctx_id5: $__context_0, ctx_mid: $__context_1) {
                  id
                }
              }
            }
          }
        },
      },
    },
    Flatten(path: \"customer.accounts\") {
      Fetch(service: \"d\", if: $a) {
        {
          ... on Accounts {
            __typename
            id
          }
        } =>
        ($__context_2:ID) {
          ... on Accounts {
            bar(ctx_wid: $__context_2) {
              id
            }
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
