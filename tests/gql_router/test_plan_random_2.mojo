# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Plans of random operations on random supergraphs, part 2.

A generator made the operations. Each one runs a branch of the planner that
no other test runs, and the plan is the text that Hive Router `0.6.2` gives
for it.
"""

from _fixtures import random_schemas
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal, assert_raises


def test_schema_19_operation_1() raises:
    # Covers `graph._read_narrowed_fields`.
    assert_equal(
        _plan(
            random_schemas.schema_19(),
            """
            query($c: Boolean!, $b: Boolean!, $a: Boolean!) { ... on Query { q0 {
            x1: o1 { o0 { x2: o1 { ... on I0 { o1 { id @include(if: $c) } o0 { id
            } ... on T2 { s0 } ...F0 } } } } } } } fragment F0 on T0 { id
            @skip(if: $a) ... @skip(if: $b) { s0 s1 @include(if: $a) s0 @skip(if:
            $a) } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($a:Boolean!,$b:Boolean!,$c:Boolean!) {
      q0 {
        __typename
        ... on T0 {
          x1: o1 {
            ...a
          }
        }
        ... on T1 {
          x1: o1 {
            ...a
          }
        }
        ... on T2 {
          x1: o1 {
            ...a
          }
        }
      }
    }
    fragment a on I0 {
      __typename
      ... on T0 {
        o0 {
          ...b
        }
      }
      ... on T1 {
        o0 {
          ...b
        }
      }
      ... on T2 {
        o0 {
          ...b
        }
      }
    }
    fragment b on T0 {
      x2: o1 {
        __typename
        ... on T0 {
          id @skip(if: $a)
          ... on T0 @skip(if: $b) {
            _internal_qp_alias_0: s0
            s1 @include(if: $a)
            _internal_qp_alias_0: s0 @skip(if: $a)
          }
          o1 {
            ...c
          }
          o0 {
            ...d
          }
        }
        ... on T1 {
          o1 {
            ...c
          }
          o0 {
            ...d
          }
        }
        ... on T2 {
          o1 {
            ...c
          }
          o0 {
            ...d
          }
          s0
        }
      }
    }
    fragment c on I0 {
      id @include(if: $c)
    }
    fragment d on T0 {
      id
    }
  },
},""",
    )


def test_schema_20_operation_1() raises:
    # Covers `walker._held_type_path`, `walker._process_inline_fragment`.
    assert_equal(
        _plan(
            random_schemas.schema_20(),
            """
            query($x: Boolean!, $y: Boolean!) { n5 { ... on Node @include(if: $x)
            { s } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($x:Boolean!) {
      n5 {
        ... on Node @include(if: $x) {
          s
        }
      }
    }
  },
},""",
    )


def test_schema_21_operation_1() raises:
    # Covers `fetch_optimize_utils.perform_fetch_step_merge`,
    # `fragment_groups._selects`.
    assert_equal(
        _plan(
            random_schemas.schema_21(),
            """
            query($x: Boolean!, $y: Boolean!) { q1 { ... on T3 { b } ... on T4 { b
            } ... on T3 @include(if: $x) { b } ... on T4 @include(if: $x) { b }
            ... on T2 { __typename } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        q1 {
          __typename
          ... on T3 {
            __typename
            id
          }
          ... on T4 {
            __typename
            id
          }
          ... on T2 {
            __typename
          }
        }
      }
    },
    Flatten(path: "q1.@|[T3|T4]") {
      Fetch(service: "b") {
        {
          ... on T3 {
            __typename
            id
          }
          ... on T4 {
            __typename
            id
          }
        } =>
        ($x:Boolean!) {
          ... on T3 {
            ... on T3 @include(if: $x) {
              ... on T3 @include(if: $x) {
                b
              }
            }
            b
          }
          ... on T4 {
            ... on T4 @include(if: $x) {
              ... on T4 @include(if: $x) {
                b
              }
            }
            b
          }
        }
      },
    },
  },
},""",
    )


def test_schema_22_operation_1() raises:
    # Covers `fetch_optimize_batch.can_be_batched_with`.
    assert_equal(
        _plan(
            random_schemas.schema_22(),
            """
            query($c: Boolean!, $a: Boolean!, $v2: Int, $v3: Int, $b: Boolean!) {
            q0 { o1 { o0 { c1 } } o1 { r0 } } } fragment F0 on T1 { id }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "c") {
      {
        q0 {
          o1 {
            __typename
            s0
            o0 {
              __typename
              id
            }
            id
          }
        }
      }
    },
    Parallel {
      Flatten(path: "q0.o1") {
        Fetch(service: "b") {
          {
            ... on T0 {
              __typename
              id
            }
          } =>
          {
            ... on T0 {
              o1 {
                __typename
                id
              }
            }
          }
        },
      },
      Flatten(path: "q0.o1.o0") {
        Fetch(service: "c") {
          {
            ... on T3 {
              __typename
              id
            }
          } =>
          ($__context_0:String,$__context_1:String!) {
            ... on T3 {
              c1(v: $__context_0, w: $__context_1)
            }
          }
        },
      },
    },
    Flatten(path: "q0.o1.o1") {
      Fetch(service: "c") {
        {
          ... on T0 {
            __typename
            id
          }
        } =>
        {
          ... on T0 {
            s0
          }
        }
      },
    },
    Flatten(path: "q0.o1") {
      Fetch(service: "c") {
        {
          ... on T0 {
            __typename
            o1 {
              s0
            }
            id
          }
        } =>
        {
          ... on T0 {
            r0
          }
        }
      },
    },
  },
},""",
    )


def test_schema_23_operation_1() raises:
    # Covers `walker._has_own_key`.
    with assert_raises(contains="""No paths found for selection item: c1"""):
        _ = _plan(
            random_schemas.schema_23(),
            """
            query($b: Boolean!, $c: Boolean!, $a: Boolean!) { q0 { o0 { ... on T1
            { q { q0 { c1 } } } } } } fragment F0 on T2 { x2: id __typename }
            """,
        )


def test_schema_24_operation_1() raises:
    # Covers `type_groups._type_text`, `type_groups._shared_key`.
    assert_equal(
        _plan(
            random_schemas.schema_24(),
            """
            query { __typename }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    {
      __typename
    }
  },
},""",
    )


def test_schema_25_operation_1() raises:
    # Covers `walker.can_satisfy_edge`.
    assert_equal(
        _plan(
            random_schemas.schema_25(),
            """
            query($b: Boolean!, $c: Boolean!) { ...F1 } fragment F0 on AccountA {
            notUsed @include(if: $c) } fragment F1 on Query { me { ... on AccountA
            { x1: notUsed @include(if: $b) } ...F0 } me { x2: notUsed ... {
            notUsed } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "s3") {
    query ($b:Boolean!,$c:Boolean!) {
      me {
        __typename
        ... on AccountA {
          x1: notUsed @include(if: $b)
          notUsed @include(if: $c)
          x2: notUsed
          notUsed
        }
        ... on AccountB {
          x2: notUsed
          notUsed
        }
      }
    }
  },
},""",
    )


def test_schema_26_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_26(),
            """
            query($x: Boolean!, $y: Boolean!) { nodes { ... on T1 { sib { ... on
            Node { s } } } ... on T2 { sib { ... on Node @include(if: $y) { s } }
            } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($y:Boolean!) {
      nodes {
        __typename
        ... on T1 {
          sib {
            ...a
          }
        }
        ... on T2 {
          sib {
            ... on Node @include(if: $y) {
              ...a
            }
          }
        }
      }
    }
    fragment a on Node {
      s
    }
  },
},""",
    )


def test_schema_27_operation_1() raises:
    # Covers `walker._find_planned_types`.
    assert_equal(
        _plan(
            random_schemas.schema_27(),
            """
            query($x: Boolean!, $y: Boolean!) { q1 { ... on Node @skip(if: $y) {
            ... on T1 { id } ... on T2 { id } ... on Node @skip(if: $x) {
            __typename } } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($x:Boolean!,$y:Boolean!) {
      q1 {
        __typename
        ... on T1 @skip(if: $y) {
          id
          ... on T1 @skip(if: $x) {
            __typename
          }
        }
      }
    }
  },
},""",
    )


def test_schema_28_operation_1() raises:
    # Covers `split_interface._keyless_implementations`,
    # `type_groups._is_behind_interface_object`.
    assert_equal(
        _plan(
            random_schemas.schema_28(),
            """
            query($b: Boolean!, $c: Boolean!, $a: Boolean!) { accounts { wallet {
            discount } } } fragment F0 on Wallet { discount }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    {
      accounts {
        __typename
        ... on Guest {
          wallet {
            ...a
          }
        }
        ... on Member {
          wallet {
            ...a
          }
        }
      }
    }
    fragment a on Wallet {
      discount
    }
  },
},""",
    )


def test_schema_29_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_29(),
            """
            query($x: Boolean!, $y: Boolean!) { mix { ... on T1 @include(if: $x) {
            r } ... on T2 @include(if: $x) { r } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "c") {
      query ($x:Boolean!) {
        mix {
          __typename
          ... on T1 {
            __typename
            id
            ... on T1 @include(if: $x) {
              __typename
              c
              id
            }
          }
          ... on T2 {
            __typename
            id
            ... on T2 @include(if: $x) {
              __typename
              c
              id
            }
          }
        }
      }
    },
    Flatten(path: "mix.@") {
      Fetch(service: "a", if: $x) {
        {
          ... on T1 {
            __typename
            c
            id
          }
          ... on T2 {
            __typename
            c
            id
          }
        } =>
        {
          ... on T1 {
            r
          }
          ... on T2 {
            r
          }
        }
      },
    },
  },
},""",
    )


def test_schema_30_operation_1() raises:
    # Covers `fetch_covered.drop_covered_requirement_steps`.
    assert_equal(
        _plan(
            random_schemas.schema_30(),
            """
            query($a: Boolean!, $c: Boolean!) { product { x1: weight @skip(if: $c)
            ... on Product { shippingEstimate } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "products") {
      {
        product {
          __typename
          id
        }
      }
    },
    Flatten(path: "product") {
      Fetch(service: "catalog") {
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
    Flatten(path: "product") {
      Fetch(service: "shipping") {
        {
          ... on Product {
            __typename
            id
            sku
          }
        } =>
        {
          ... on Product {
            __typename
            upc
          }
        }
      },
    },
    Flatten(path: "product") {
      Fetch(service: "inventory") {
        {
          ... on Product {
            __typename
            upc
          }
        } =>
        ($c:Boolean!) {
          ... on Product {
            ... on Product @skip(if: $c) {
              x1: weight
            }
            weight
          }
        }
      },
    },
    Flatten(path: "product") {
      Fetch(service: "shipping") {
        {
          ... on Product {
            __typename
            weight
            id
            sku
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


def test_schema_31_operation_1() raises:
    # Covers `walker._resolve_context`.
    assert_equal(
        _plan(
            random_schemas.schema_31(),
            """
            query($c: Boolean!, $b: Boolean!) { q1 { c0 } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      {
        __typename
        q0 {
          id
        }
        q1 {
          __typename
          id
        }
      }
    },
    Flatten(path: "q1.@") {
      Fetch(service: "a") {
        {
          ... on T2 {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on T2 {
            c0(v: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_schema_32_operation_1() raises:
    # Covers `fetch_graph._context_selection_rewrites`,
    # `fetch_optimize_utils.merge_context_metadata`.
    assert_equal(
        _plan(
            random_schemas.schema_32(),
            """
            query($a: Boolean!, $c: Boolean!, $b: Boolean!) { account { txs
            @include(if: $a) { detail { id } } txs { detail { broken { txs { id }
            } } } txs { fromUnion } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      query ($a:Boolean!) {
        account {
          __typename
          txs @include(if: $a) {
            ...a
          }
          ... on User {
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
    BatchFetch(service: "a") {
      {
        _e0 {
          paths: [
            "account|[User].txs.@"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
        _e1(if: $a) {
          paths: [
            "account.txs.@"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
      }
      ($__context_2:String,$__context_1:String,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Transaction {
            fromUnion(code: $__context_2)
            detail(code: $__context_1) {
              broken {
                txs {
                  id
                }
              }
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Transaction {
            detail(code: $__context_0) {
              id
            }
          }
        }
      }
    },
  },
},""",
    )


def test_schema_33_operation_1() raises:
    # Covers `fetch_optimize_batch.possible_types_at`.
    assert_equal(
        _plan(
            random_schemas.schema_33(),
            """
            query($v0: String, $a: Boolean!) { products { ... on Product
            @include(if: $a) { reviews { product { dimensions { size } } } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "products") {
      query ($a:Boolean!) {
        products {
          ... on Product @include(if: $a) {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: "products.@|[Product]") {
      Fetch(service: "reviews", if: $a) {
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
    Flatten(path: "products.@|[Product].reviews.@.product") {
      Fetch(service: "products", if: $a) {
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
          size
        }
      },
    },
  },
},""",
    )


def test_schema_34_operation_1() raises:
    # Covers `query_plan_slack.__init__`.
    assert_equal(
        _plan(
            random_schemas.schema_34(),
            """
            query($a: Boolean!, $b: Boolean!, $c: Boolean!) { x1: q1 @include(if:
            $b) @skip(if: $b) { r0 ...F0 } } fragment F0 on U0 { ... on T0 { x2:
            s2 o0 { ... on T0 { id @skip(if: $a) } ... on T1 { o1 { __typename }
            s0 r1 @include(if: $b) @skip(if: $a) } ... on T1 { x3: o1 { __typename
            } o1 @skip(if: $b) { __typename } id @skip(if: $a) } } } }
            """,
        ),
        """QueryPlan {
  None,
},""",
    )


def test_schema_35_operation_1() raises:
    # Covers `mutation_fields.order_root_fields`.
    assert_equal(
        _plan(
            random_schemas.schema_35(),
            """
            mutation($c: Boolean!) { m1 @skip(if: true) { s0 } } fragment F0 on U0
            { ... on I1 { id id ... on T0 { id } ... on I1 { s0 s0 } } }
            """,
        ),
        """QueryPlan {
  None,
},""",
    )


def test_schema_36_operation_1() raises:
    # Covers `split_interface._selects`.
    assert_equal(
        _plan(
            random_schemas.schema_36(),
            """
            query($c: Boolean!, $a: Boolean!, $b: Boolean!) { q1 { o0 { o1 { ...
            on I1 { o1 { ...F4 } } } } } } fragment F0 on T0 { s0 s1 s0 } fragment
            F1 on I1 { s1 ...F0 ... on I1 { x4: id s1 __typename } } fragment F2
            on T0 { id s0 } fragment F3 on I1 { s1 id5: s1 ... on T0 { s1
            @skip(if: $a) id ...F2 } ... on T0 { c0 @skip(if: $a) { s0 s1 s0
            @skip(if: $c) } o0 { s2 r1 s2 ... { s2 @include(if: $b) s2 @skip(if:
            $a) s0 } } id } } fragment F4 on I1 { s0 ... @include(if: $a)
            @skip(if: $b) { id7: s1 @include(if: $b) } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "c") {
      {
        q1 {
          __typename
          ... on T1 {
            o0 {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: "q1.@|[T1].o0.@") {
      Fetch(service: "b") {
        {
          ... on T1 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            s0
          }
        }
      },
    },
    Flatten(path: "q1.@|[T1].o0.@") {
      Fetch(service: "a") {
        {
          ... on T1 {
            __typename
            s0
          }
        } =>
        ($a:Boolean!,$b:Boolean!) {
          ... on T1 {
            o1 {
              __typename
              ... on T0 {
                o1 {
                  __typename
                  s0
                  ... on T0 @skip(if: $b) @include(if: $a) {
                    id7: s1 @include(if: $b)
                  }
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


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
