# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Plans of random operations on random supergraphs, part 3.

A generator made the operations. Each one runs a branch of the planner that
no other test runs, and the plan is the text that Hive Router `0.6.2` gives
for it.
"""

from _fixtures import random_schemas
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal, assert_raises


def test_schema_37_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_37(),
            """
            query($b: Boolean!, $c: Boolean!, $a: Boolean!) { q1 { ... on U0
            @skip(if: $c) { ... on U0 @skip(if: $c) { __typename } ... on U0 {
            __typename } } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($c:Boolean!) {
      q1 {
        ... on U0 @skip(if: $c) {
          __typename
        }
      }
    }
  },
},""",
    )


def test_schema_38_operation_1() raises:
    # Covers `supergraph_state.possible_types_in_subgraph`.
    with assert_raises(contains="""No paths found for selection item: q2"""):
        _ = _plan(
            random_schemas.schema_38(),
            """
            query($x: Boolean!, $y: Boolean!) { q2 { ... on T3 { r } } }
            """,
        )


def test_schema_39_operation_1() raises:
    # Covers .
    with assert_raises(
        contains="""No paths found for selection item: credits"""
    ):
        _ = _plan(
            random_schemas.schema_39(),
            """
            query($c: Boolean!) { me { ... on User { credits } } }
            """,
        )


def test_schema_40_operation_1() raises:
    # Covers .
    with assert_raises(
        contains="""No paths found for selection item: components"""
    ):
        _ = _plan(
            random_schemas.schema_40(),
            """
            query($a: Boolean!, $c: Boolean!) { card { components { ... on
            ComponentB { __typename } ... on ComponentA { __typename } } } }
            """,
        )


def test_schema_41_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_41(),
            """
            query($b: Boolean!, $c: Boolean!, $a: Boolean!) { q0 { ... on T1 { o0
            { o1 { o1 { r0 } } } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        q0 {
          __typename
          ... on T1 {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: "q0|[T1]") {
      Fetch(service: "c") {
        {
          ... on T1 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            o0 {
              __typename
              o0 {
                id
              }
            }
          }
        }
      },
    },
    Flatten(path: "q0|[T1].o0") {
      Fetch(service: "b") {
        {
          ... on T0 {
            __typename
            o0 {
              id
            }
          }
        } =>
        {
          ... on T0 {
            o1 {
              o1 {
                __typename
                s0
              }
            }
          }
        }
      },
    },
    Flatten(path: "q0|[T1].o0.o1.@.o1.@") {
      Fetch(service: "a") {
        {
          ... on T1 {
            __typename
            s0
          }
        } =>
        {
          ... on T1 {
            __typename
            id
          }
        }
      },
    },
    Flatten(path: "q0|[T1].o0.o1.@.o1.@") {
      Fetch(service: "c") {
        {
          ... on T1 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            o0 {
              id
            }
          }
        }
      },
    },
    Flatten(path: "q0|[T1].o0.o1.@.o1.@") {
      Fetch(service: "b") {
        {
          ... on T1 {
            __typename
            o0 {
              id
            }
          }
        } =>
        {
          ... on T1 {
            o1 {
              s1
            }
          }
        }
      },
    },
    Flatten(path: "q0|[T1].o0.o1.@.o1.@") {
      Fetch(service: "a") {
        {
          ... on T1 {
            __typename
            o1 {
              s1
            }
            s0
          }
        } =>
        {
          ... on T1 {
            r0
          }
        }
      },
    },
  },
},""",
    )


def test_schema_42_operation_1() raises:
    # Covers `walker._hold_narrowed_types`.
    assert_equal(
        _plan(
            random_schemas.schema_42(),
            """
            query($a: Boolean!, $b: Boolean!, $c: Boolean!) { q0 { s1 } } fragment
            F0 on U0 { __typename } fragment F1 on T1 { s0 } fragment F2 on T2 {
            o1 { x5: s0 s0 ... { s0 s1 } } s1 }
            """,
        ),
        """QueryPlan {
  Fetch(service: "b") {
    {
      q0 {
        __typename
      }
    }
  },
},""",
    )


def test_schema_43_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_43(),
            """
            query($c: Boolean!, $b: Boolean!, $a: Boolean!) { media @skip(if: $b)
            { ... on Movie { length } } media { id @skip(if: $b) } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    query ($b:Boolean!) {
      media @skip(if: $b) {
        __typename
      }
      media {
        __typename
        id @skip(if: $b)
      }
    }
  },
},""",
    )


def test_schema_44_operation_1() raises:
    # Covers `walker._held_type_path`.
    assert_equal(
        _plan(
            random_schemas.schema_44(),
            """
            query($x: Boolean!, $y: Boolean!) { q3 { ... on T3 { sib { ... on Mix
            @skip(if: $x) { __typename } } } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "b") {
    query ($x:Boolean!) {
      q3 {
        __typename
        ... on T3 {
          sib {
            __typename
            ... on T3 {
              __typename @skip(if: $x)
            }
          }
        }
      }
    }
  },
},""",
    )


def test_schema_45_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_45(),
            """
            query($c: Boolean!, $a: Boolean!) { ... on Query { q1 { o1 { o0 { s2 }
            } } } } fragment F0 on Query { __typename }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    {
      q1 {
        o1 {
          __typename
          ... on T0 {
            o0 {
              s2
            }
          }
        }
      }
    }
  },
},""",
    )


def test_schema_46_operation_1() raises:
    # Covers `walker._has_type_move`.
    assert_equal(
        _plan(
            random_schemas.schema_46(),
            """
            query($c: Boolean!, $a: Boolean!) { products { id1: dimensions { x2:
            weight } } } fragment F0 on Magazine { id }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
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
    Flatten(path: "products.@") {
      Fetch(service: "b") {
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
            id1: dimensions {
              ...a
            }
          }
          ... on Magazine {
            id1: dimensions {
              ...a
            }
          }
        }
        fragment a on ProductDimension {
          x2: weight
        }
      },
    },
  },
},""",
    )


def test_schema_47_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_47(),
            """
            query($c: Boolean!) { customer { accounts { foo { id } } id mid
            __typename } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: "b") {
        {
          customer {
            __typename
            mid
            id
          }
        }
      },
      Fetch(service: "c") {
        {
          customer {
            __typename
            id
            accounts {
              __typename
              id
            }
          }
        }
      },
    },
    Flatten(path: "customer") {
      Fetch(service: "b") {
        {
          ... on Customer {
            __typename
            id
          }
        } =>
        {
          ... on Customer {
            identifiers {
              id5
            }
            mid
          }
        }
      },
    },
    Flatten(path: "customer.accounts") {
      Fetch(service: "c") {
        {
          ... on Accounts {
            __typename
            id
          }
        } =>
        ($__context_0:ID,$__context_1:ID) {
          ... on Accounts {
            foo(ctx_id5: $__context_0, ctx_mid: $__context_1) {
              id
            }
          }
        }
      },
    },
  },
},""",
    )


def test_schema_48_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_48(),
            """
            query($a: Boolean!, $c: Boolean!, $b: Boolean!) { q0 { q { x1: q1 { r0
            } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        q0 {
          q {
            __typename
          }
        }
      }
    },
    Flatten(path: "q0.@.q") {
      Fetch(service: "b") {
        {
          x1: q1 {
            __typename
            s0
            id
          }
        }
      },
    },
    Flatten(path: "q0.@.q.x1.@") {
      Fetch(service: "c") {
        {
          ... on T0 {
            __typename
            s0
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


def test_schema_49_operation_1() raises:
    # Covers `fetch_graph._jump_keys_in`.
    assert_equal(
        _plan(
            random_schemas.schema_49(),
            """
            query($c: Boolean!) { q1 { r0 } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        q1 {
          __typename
          id
        }
      }
    },
    Flatten(path: "q1.@") {
      Fetch(service: "c") {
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
    Flatten(path: "q1.@") {
      Fetch(service: "b") {
        {
          ... on T1 {
            __typename
            s0
          }
        } =>
        {
          ... on T1 {
            o1 {
              __typename
              id
            }
          }
        }
      },
    },
    Flatten(path: "q1.@.o1.@") {
      Fetch(service: "c") {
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
    Flatten(path: "q1.@") {
      Fetch(service: "b") {
        {
          ... on T1 {
            __typename
            o1 {
              s0
            }
            s0
          }
        } =>
        {
          ... on T1 {
            r0
          }
        }
      },
    },
  },
},""",
    )


def test_schema_50_operation_1() raises:
    # Covers `query_tree._add_resolved`.
    assert_equal(
        _plan(
            random_schemas.schema_50(),
            """
            query($a: Boolean!) { x1: outer { user { ... { txs { multiple ... on
            Entry { ... { multiple } ... on Entry { __typename } } } } } } }
            fragment F0 on Adjustment { x2: amount }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        x1: outer {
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
    Flatten(path: "x1.user.txs.@") {
      Fetch(service: "a") {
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


def test_schema_51_operation_1() raises:
    # Covers `query_plan.build_query_plan_from_fetch_graph`.
    assert_equal(
        _plan(
            random_schemas.schema_51(),
            """
            query($c: Boolean!, $b: Boolean!) { q1 { r0 o1 { o0 { o0 { o0 { o0 {
            s0 } } } } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "d") {
      {
        q1 {
          __typename
          id
        }
      }
    },
    Flatten(path: "q1.@") {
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
              o0 {
                __typename
                ... on T0 {
                  ...a
                }
                ... on T1 {
                  o0 {
                    __typename
                    ... on T0 {
                      ...a
                    }
                    ... on T1 {
                      o0 {
                        __typename
                        ... on T0 {
                          ...a
                        }
                        ... on T1 {
                          o0 {
                            __typename
                            ... on T0 {
                              ...a
                            }
                            ... on T1 {
                              s0
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
        fragment a on T0 {
          __typename
          id
        }
      },
    },
    BatchFetch(service: "a") {
      {
        _e0 {
          paths: [
            "q1.@"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            "q1.@.o1.o0.@|[T1].o0.@|[T1].o0.@|[T1].o0.@|[T0]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on T0 {
            __typename
            s0
            id
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on T0 {
            s0
          }
        }
      }
    },
    BatchFetch(service: "d") {
      {
        _e0 {
          paths: [
            "q1.@"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            "q1.@.o1.o0.@|[T1].o0.@|[T1].o0.@|[T0]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
        _e2 {
          paths: [
            "q1.@.o1.o0.@|[T1].o0.@|[T0]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
        _e3 {
          paths: [
            "q1.@.o1.o0.@|[T0]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on T0 {
            s1
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on T0 {
            ...a
          }
        }
        _e2: _entities(representations: $__batch_reps_2) {
          ... on T0 {
            ...b
          }
        }
        _e3: _entities(representations: $__batch_reps_3) {
          ... on T0 {
            o0 {
              __typename
              ... on T0 {
                ...b
              }
              id
            }
          }
        }
      }
      fragment a on T0 {
        o0 {
          __typename
          ... on T0 {
            __typename
            id
          }
          id
        }
      }
      fragment b on T0 {
        o0 {
          __typename
          ... on T0 {
            ...a
          }
          id
        }
      }
    },
    Parallel {
      BatchFetch(service: "a") {
        {
          _e0 {
            paths: [
              "q1.@"
            ]
            {
              ... on T0 {
                __typename
                s0
                s1
                id
              }
            }
          }
          _e1 {
            paths: [
              "q1.@.o1.o0.@|[T1].o0.@|[T1].o0.@|[T0].o0.@|[T0]"
              "q1.@.o1.o0.@|[T1].o0.@|[T0].o0.@|[T0].o0.@|[T0]"
              "q1.@.o1.o0.@|[T0].o0.@|[T0].o0.@|[T0].o0.@|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T0 {
              r0
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T0 {
              s0
            }
          }
        }
      },
      BatchFetch(service: "b") {
        {
          _e0 {
            paths: [
              "q1.@.o1.o0.@|[T1].o0.@|[T0].o0.@"
              "q1.@.o1.o0.@|[T0].o0.@|[T0].o0.@"
            ]
            {
              ... on I0 {
                __typename
                ... on T1 {
                  id
                }
              }
            }
          }
          _e1 {
            paths: [
              "q1.@.o1.o0.@|[T0].o0.@"
            ]
            {
              ... on I0 {
                __typename
                ... on T1 {
                  id
                }
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on I0 {
              __typename
              ... on T1 {
                ...a
              }
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on I0 {
              __typename
              ... on T1 {
                o0 {
                  __typename
                  ... on T0 {
                    ...b
                  }
                  ... on T1 {
                    ...a
                  }
                }
              }
            }
          }
        }
        fragment a on T1 {
          o0 {
            __typename
            ... on T0 {
              ...b
            }
            ... on T1 {
              s0
            }
          }
        }
        fragment b on T0 {
          __typename
          id
        }
      },
    },
    Parallel {
      BatchFetch(service: "a") {
        {
          _e0 {
            paths: [
              "q1.@.o1.o0.@|[T1].o0.@|[T0].o0.@|[T1].o0.@|[T0]"
              "q1.@.o1.o0.@|[T0].o0.@|[T1].o0.@|[T1].o0.@|[T0]"
              "q1.@.o1.o0.@|[T0].o0.@|[T0].o0.@|[T1].o0.@|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T0 {
              s0
            }
          }
        }
      },
      Flatten(path: "q1.@.o1.o0.@|[T0].o0.@|[T1].o0.@|[T0]") {
        Fetch(service: "d") {
          {
            ... on T0 {
              __typename
              id
            }
          } =>
          {
            ... on T0 {
              o0 {
                __typename
                ... on T0 {
                  __typename
                  id
                }
                id
              }
            }
          }
        },
      },
    },
    Parallel {
      BatchFetch(service: "b") {
        {
          _e0 {
            paths: [
              "q1.@.o1.o0.@|[T0].o0.@|[T1].o0.@|[T0].o0.@"
              "q1.@.o1.o0.@|[T1].o0.@|[T1].o0.@|[T0].o0.@"
              "q1.@.o1.o0.@|[T1].o0.@|[T0].o0.@|[T0].o0.@"
              "q1.@.o1.o0.@|[T0].o0.@|[T0].o0.@|[T0].o0.@"
            ]
            {
              ... on I0 {
                __typename
                ... on T1 {
                  id
                }
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on I0 {
              __typename
              ... on T1 {
                s0
              }
            }
          }
        }
      },
      Flatten(path: "q1.@.o1.o0.@|[T0].o0.@|[T1].o0.@|[T0].o0.@|[T0]") {
        Fetch(service: "a") {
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
    },
  },
},""",
    )


def test_schema_52_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_52(),
            """
            query($a: Boolean!, $b: Boolean!, $v2: Int!, $c: Boolean!) { feed {
            comments(limit: 2) { body } } ... on Query { feed { author { id }
            author @include(if: $b) { __typename } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      {
        feed {
          __typename
          comments(limit: 2) {
            ...a
          }
          id
          _internal_qp_alias_0: comments(limit: 3) {
            ...a
          }
        }
      }
      fragment a on Comment {
        __typename
        id
      }
    },
    BatchFetch(service: "a") {
      {
        _e0 {
          paths: [
            "feed.@._internal_qp_alias_0.@"
          ]
          {
            ... on Comment {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            "feed.@.comments.@"
          ]
          {
            ... on Comment {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Comment {
            authorId
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Comment {
            body
          }
        }
      }
    },
    Flatten(path: "feed.@") {
      Fetch(service: "b") {
        {
          ... on Post {
            __typename
            comments: _internal_qp_alias_0 {
              authorId
            }
            id
          }
        } =>
        ($b:Boolean!) {
          ... on Post {
            ... on Post @include(if: $b) {
              author {
                __typename
              }
            }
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


def test_schema_53_operation_1() raises:
    # Covers .
    assert_equal(
        _plan(
            random_schemas.schema_53(),
            """
            query($a: Boolean!, $c: Boolean!, $b: Boolean!) { topB { ... { related
            { ... on Product { related { x3: q } } ... on Product @include(if: $c)
            { q } } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      query ($c:Boolean!) {
        topB {
          related {
            related {
              ...a
            }
            ... on Product @include(if: $c) {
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
    BatchFetch(service: "c") {
      {
        _e0(if: $c) {
          paths: [
            "topB.related|[Product]"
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
            "topB.related.related"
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
            q
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Product {
            x3: q
          }
        }
      }
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
