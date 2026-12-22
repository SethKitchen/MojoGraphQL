# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan snapshot tests.

Ports the tests of Hive Router `0.6.2`
`src/query_planner/tests/context.rs`. Each test plans an operation and compares
the plan with the upstream `Display` snapshot.
"""

from _fixtures import context_shared_conditions
from _fixtures import context_remote_producer
from _fixtures import context_query_root
from _fixtures import context_merged_arguments
from _fixtures import context_outer
from _fixtures import context_list_argument
from _fixtures import context_cross
from _fixtures import context_existing_fetch
from _fixtures import context_multi_hop
from _fixtures import context_before_key_transition
from _fixtures import context_interface_implementation
from _fixtures import context_basic
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_ancestor_through_non_context_wrapper() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { wrapper { txs { amount } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          wrapper {
            txs {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"users.@.wrapper.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_batch_context_variables_do_not_collide_with_client_variables() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """query($__context_0: Int!, $__batch_reps_0: Int!) { users { txs { amount(multiplier: $__context_0) } } secondUsers { txs { amount(multiplier: $__batch_reps_0) } } }""",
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
      ($__batch_reps_0:Int!,$__context_2:String,$__context_0:Int!,$__context_1:String) {
        _e0: _entities(representations: $__batch_reps_1) {
          ... on Transaction {
            amount(code: $__context_2, multiplier: $__batch_reps_0)
          }
        }
        _e1: _entities(representations: $__batch_reps_2) {
          ... on Transaction {
            amount(code: $__context_1, multiplier: $__context_0)
          }
        }
      }
    },
  },
},""",
    )


def test_client_alias_colliding_with_context_key() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { currency: id txs { amount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency: id
          _internal_qp_alias_0: currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_client_alias_on_ancestor_field() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ renamed: users { txs { amount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        renamed: users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"renamed.@.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_field_under_include() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """query($include: Boolean!) { users { txs { amount @include(if: $include) } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\", if: $include) {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_field_under_skip() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """query($skip: Boolean!) { users { txs { amount @skip(if: $skip) } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\", if: !$skip) {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_from_the_implementation_of_an_interface_ancestor() raises:
    assert_equal(
        _plan(
            context_interface_implementation.sdl(),
            """{ accounts { wallet { discount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        accounts {
          __typename
          ... on Member {
            plan
          }
          ... on Guest {
            plan
          }
          wallet {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"accounts.@.wallet\") {
      Fetch(service: \"a\") {
        {
          ... on Wallet {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Wallet {
            discount(plan: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_is_resolved_before_a_key_transition() raises:
    assert_equal(
        _plan(
            context_before_key_transition.sdl(),
            """{ customer { child { id prop } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        customer {
          __typename
          identifiers {
            legacyUserId
          }
          child {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"customer.child\") {
      Fetch(service: \"b\") {
        {
          ... on Child {
            __typename
            id
          }
        } =>
        ($__context_0:ID) {
          ... on Child {
            prop(legacyUserId: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_selection_crosses_subgraphs_multiple_times() raises:
    assert_equal(
        _plan(
            context_multi_hop.sdl(),
            """{ t { u { field } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        t {
          __typename
          a {
            __typename
            id
          }
          u {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"t.a\") {
      Fetch(service: \"b\") {
        {
          ... on A {
            __typename
            id
          }
        } =>
        {
          ... on A {
            b {
              __typename
              id
            }
          }
        }
      },
    },
    Flatten(path: \"t.a.b\") {
      Fetch(service: \"a\") {
        {
          ... on B {
            __typename
            id
          }
        } =>
        {
          ... on B {
            c {
              prop
            }
          }
        }
      },
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"a\") {
        {
          ... on U {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on U {
            field(a: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_under_conditional_ancestor_fragments() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """query($skip: Boolean!, $include: Boolean!) { viewer { ... on User @include(if: $include) { txs { fromUnion @skip(if: $skip) } } ... on Other @skip(if: $skip) { txs { fromUnion @include(if: $include) } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      query ($include:Boolean!,$skip:Boolean!) {
        viewer {
          __typename
          ... on User {
            __typename
            currency @include(if: $include)
            txs @include(if: $include) {
              ...a
            }
          }
          ... on Other {
            __typename
            currency @skip(if: $skip)
            txs @skip(if: $skip) {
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
        _e0(if: $include && !$skip) {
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
        _e1(if: $include && !$skip) {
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


def test_context_value_reuses_an_existing_fetch() raises:
    assert_equal(
        _plan(
            context_existing_fetch.sdl(),
            """{ t { u { id field } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        t {
          __typename
          prop
          u {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"b\") {
        {
          ... on U {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on U {
            field(a: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_context_variables_do_not_collide_with_client_variables_or_requires() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """query($__context_0: Int = 2, $__context_1: Boolean!, $__context_3: Int) { users { txs { required(multiplier: $__context_0) @include(if: $__context_1) amount(multiplier: $__context_3) } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Parallel {
      Flatten(path: \"users.@.txs.@\") {
        Fetch(service: \"b\", if: $__context_1) {
          {
            ... on Transaction {
              __typename
              id
            }
          } =>
          {
            ... on Transaction {
              base
            }
          }
        },
      },
      Flatten(path: \"users.@.txs.@\") {
        Fetch(service: \"a\") {
          {
            ... on Transaction {
              __typename
              id
            }
          } =>
          ($__context_3:Int,$__context_4:String) {
            ... on Transaction {
              amount(code: $__context_4, multiplier: $__context_3)
            }
          }
        },
      },
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\", if: $__context_1) {
        {
          ... on Transaction {
            __typename
            base
            id
          }
        } =>
        ($__context_0:Int=2,$__context_2:String) {
          ... on Transaction {
            required(code: $__context_2, multiplier: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_cross_subgraph_merges_into_two_fetches() raises:
    assert_equal(
        _plan(
            context_cross.sdl(),
            """{ user { lastTransaction { amountInUserCurrency } } }""",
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
        ($__context_0:String) {
          ... on User {
            __typename
            id
            lastTransaction {
              __typename
              id
              amountInUserCurrency(currencyCode: $__context_0)
            }
          }
        }
      },
    },
  },
},""",
    )


def test_interface_context() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ account { txs { fromInterface } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        account {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"account.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            fromInterface(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_list_context_argument_preserves_its_type() raises:
    assert_equal(
        _plan(
            context_list_argument.sdl(),
            """{ t { u { field } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        t {
          __typename
          prop
          u {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"a\") {
        {
          ... on U {
            __typename
            id
          }
        } =>
        ($__context_0:[String]) {
          ... on U {
            field(a: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_multi_type_fetch_preserves_contexts_from_different_ancestors() raises:
    assert_equal(
        _plan(
            context_outer.sdl(),
            """{ outer { user { entries { ... on Transaction { amount } ... on Adjustment { amount } } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        outer {
          __typename
          code
          user {
            __typename
            currency
            entries {
              __typename
              ... on Transaction {
                __typename
                id
              }
              ... on Adjustment {
                __typename
                id
              }
            }
          }
        }
      }
    },
    Flatten(path: \"outer.user.entries.@\") {
      Fetch(service: \"a\") {
        {
          ... on Adjustment {
            __typename
            id
          }
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_1:String,$__context_0:String) {
          ... on Adjustment {
            amount(code: $__context_1)
          }
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_multiple_arguments_from_different_ancestors() raises:
    assert_equal(
        _plan(
            context_outer.sdl(),
            """{ outer { user { txs { multiple } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        outer {
          __typename
          code
          user {
            __typename
            currency
            txs {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"outer.user.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String,$__context_1:String) {
          ... on Transaction {
            multiple(code: $__context_0, outer: $__context_1)
          }
        }
      },
    },
  },
},""",
    )


def test_multiple_context_arguments_merge_into_an_ancestor_fetch() raises:
    assert_equal(
        _plan(
            context_merged_arguments.sdl(),
            """{ customer { accounts { foo { id } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        customer {
          __typename
          id
          identifiers {
            id5
          }
          mid
        }
      }
    },
    Flatten(path: \"customer\") {
      Fetch(service: \"c\") {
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
},""",
    )


def test_mutation_results_supply_context_in_root_field_order() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """mutation { first: updateUser(id: \"1\") { txs { amount } } second: updateUser(id: \"2\") { txs { amount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        first: updateUser(id: \"1\") {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"first.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
    Fetch(service: \"a\") {
      mutation {
        second: updateUser(id: \"2\") {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"second.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_1:String) {
          ... on Transaction {
            amount(code: $__context_1)
          }
        }
      },
    },
  },
},""",
    )


def test_nested_ancestor_picks_nearest() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { child { txs { amount } } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          child {
            __typename
            currency
            txs {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"users.@.child.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_query_root_context_selects_a_sibling_field() raises:
    assert_equal(
        _plan(
            context_query_root.sdl(),
            """{ product { price } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        __typename
        me {
          locale
        }
        product {
          __typename
          id
        }
      }
    },
    Flatten(path: \"product\") {
      Fetch(service: \"a\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Product {
            price(locale: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_remote_context_producer_precedes_consumer() raises:
    assert_equal(
        _plan(
            context_remote_producer.sdl(),
            """{ t { u { id field } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        t {
          __typename
          id
          u {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"t\") {
      Fetch(service: \"b\") {
        {
          ... on T {
            __typename
            id
          }
        } =>
        {
          ... on T {
            prop
          }
        }
      },
    },
    Flatten(path: \"t.u\") {
      Fetch(service: \"a\") {
        {
          ... on U {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on U {
            field(a: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_requires_and_context_on_one_field() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { txs { required } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"b\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        {
          ... on Transaction {
            base
          }
        }
      },
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            base
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            required(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_shared_context_name_selects_fields_by_type() raises:
    assert_equal(
        _plan(
            context_shared_conditions.sdl(),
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
          prop2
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


def test_single_subgraph_nearest_ancestor() raises:
    assert_equal(
        _plan(
            context_basic.sdl(),
            """{ users { txs { amount } } }""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
          currency
          txs {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"users.@.txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Transaction {
            amount(code: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
