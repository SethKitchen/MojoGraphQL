# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Plans of random operations on random supergraphs, part 1.

A generator made the operations. Each one runs a branch of the planner that
no other test runs, and the plan is the text that Hive Router `0.6.2` gives
for it.
"""

from _fixtures import random_schemas
from _plan_harness import _plan
from std.testing import TestSuite, assert_equal, assert_raises


def test_schema_1_operation_1() raises:
    # Covers `best.made`, `best.served_by`, `best._pick_candidates`,
    # `best._sort_by_len`, `best._drop_fetches`, `best._candidate_without`, and
    # more.
    assert_equal(
        _plan(
            random_schemas.schema_1(),
            """
            query($a: Boolean!, $c: Boolean!, $b: Boolean!) { id1: q3 q2 { o1 {
            id2: o1 @skip(if: $b) { o1 @skip(if: $c) { x3: id o1 { o1 { s0 }
            __typename } ... on U0 { __typename } ...F0 @skip(if: $a) } o1
            @include(if: $c) { o1 { x4: o1 { s0 s1 } s0 id5: o1 { s0 s0 id } ...
            on T0 { s1 id s0 ... { x6: s1 @include(if: $a) s1 s1 @include(if: $a)
            } } } o1 @include(if: $a) { s0 } } s0 } s0 id @include(if: $b)
            @skip(if: $b) } id } q3 } fragment F0 on T2 { r1 o0 { s0 s1 } s2 }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        q2 {
          __typename
          id
        }
        id1: q3
        q3
      }
    },
    Flatten(path: "q2.@") {
      Fetch(service: "d") {
        {
          ... on T2 {
            __typename
            id
          }
        } =>
        ($b:Boolean!) {
          ... on T2 {
            o1 {
              __typename
              id @skip(if: $b) @include(if: $b)
              ... on T0 {
                __typename
                id
                s0
              }
            }
          }
        }
      },
    },
    Flatten(path: "q2.@.o1|[T0]") {
      Fetch(service: "a", if: !$b) {
        {
          ... on T0 {
            __typename
            id
          }
        } =>
        ($a:Boolean!,$c:Boolean!) {
          ... on T0 {
            id2: o1 {
              __typename
              ... on T0 {
                o1 @skip(if: $c) {
                  __typename
                  x3: id
                  ... on T0 {
                    __typename
                    o1 {
                      __typename
                      ... on T0 {
                        o1 {
                          ...a
                        }
                      }
                      ... on T1 {
                        ...e
                      }
                      ... on T2 {
                        ...f
                      }
                    }
                  }
                  ... on T2 {
                    __typename
                    s2 @skip(if: $a)
                    id
                  }
                  ... on T1 {
                    ...e
                  }
                  id
                }
                o1 @include(if: $c) {
                  __typename
                  ... on T0 {
                    o1 {
                      __typename
                      ... on T0 {
                        s1
                        x6: s1 @include(if: $a)
                        s1 @include(if: $a)
                        x4: o1 {
                          __typename
                          ... on T0 {
                            s1
                            s0
                          }
                          ... on T1 {
                            s0
                            _internal_qp_alias_0: s1
                          }
                          ... on T2 {
                            s0
                            _internal_qp_alias_1: s1
                          }
                        }
                        id5: o1 {
                          __typename
                          ... on T1 {
                            ...b
                          }
                          id
                          ... on T0 {
                            ...c
                          }
                          ... on T2 {
                            ...d
                          }
                        }
                        s0
                        id
                      }
                      ... on T1 {
                        ...g
                      }
                      ... on T2 {
                        ...h
                      }
                    }
                    o1 @include(if: $a) {
                      ...a
                    }
                  }
                  ... on T1 {
                    ...e
                  }
                  ... on T2 {
                    ...f
                  }
                }
                s0
              }
              ... on T1 {
                ...g
              }
              ... on T2 {
                ...h
              }
            }
          }
        }
        fragment a on I1 {
          __typename
          ... on T1 {
            ...b
          }
          ... on T0 {
            ...c
          }
          ... on T2 {
            ...d
          }
        }
        fragment b on T1 {
          s0
        }
        fragment c on T0 {
          s0
        }
        fragment d on T2 {
          s0
        }
        fragment e on T1 {
          __typename
          id
        }
        fragment f on T2 {
          __typename
          id
        }
        fragment g on T1 {
          __typename
          s0
          id
        }
        fragment h on T2 {
          __typename
          s0
          id
        }
      },
    },
    Parallel {
      BatchFetch(service: "d") {
        {
          _e0(if: (!$b && !$c) || ($c && !$b)) {
            paths: [
              "q2.@.o1|[T0].id2|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e1(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e2(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e3(if: !$a && !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1"
            ]
            {
              ... on I1 {
                __typename
                ... on T2 {
                  id
                }
              }
            }
          }
          _e4(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e5(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
        }
        ($c:Boolean!,$a:Boolean!) {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T2 {
              ... on T2 @include(if: $c) {
                ...a
              }
              ... on T2 @skip(if: $c) {
                o1 {
                  __typename
                  x3: id
                  ... on T0 {
                    ...b
                  }
                }
              }
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T2 {
              ... on T2 @include(if: $a) {
                ...c
              }
              ... on T2 @include(if: $c) {
                o1 {
                  ...e
                }
              }
            }
          }
          _e2: _entities(representations: $__batch_reps_2) {
            ... on T2 {
              x4: o1 {
                ...e
              }
              id5: o1 {
                __typename
                id
                ... on T0 {
                  ...d
                }
              }
            }
          }
          _e3: _entities(representations: $__batch_reps_3) {
            ... on I1 {
              __typename
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e4: _entities(representations: $__batch_reps_4) {
            ... on T2 {
              ...a
            }
          }
          _e5: _entities(representations: $__batch_reps_5) {
            ... on T2 {
              ...c
            }
          }
        }
        fragment a on T2 {
          o1 {
            __typename
            ... on T0 {
              ...b
            }
          }
        }
        fragment b on T0 {
          __typename
          id
        }
        fragment c on T2 {
          o1 {
            __typename
            ... on T0 {
              ...d
            }
          }
        }
        fragment d on T0 {
          s0
        }
        fragment e on T0 {
          __typename
          ... on T0 {
            __typename
            id
            s0
          }
        }
      },
      BatchFetch(service: "b") {
        {
          _e0(if: (!$b && !$c) || ($c && !$b)) {
            paths: [
              "q2.@.o1|[T0].id2|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e1(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e2(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e3(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e4(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
        }
        ($a:Boolean!,$c:Boolean!) {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T1 {
              ... on T1 @include(if: $c) {
                o1 {
                  __typename
                  ... on T1 {
                    o1 {
                      ...a
                    }
                    o1 @include(if: $a) {
                      ...b
                    }
                  }
                }
              }
              ... on T1 @skip(if: $c) {
                o1 {
                  __typename
                  x3: id
                  ... on T1 {
                    __typename
                    o1 {
                      ...e
                    }
                  }
                }
              }
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T1 {
              ... on T1 @include(if: $a) {
                ...f
              }
              ... on T1 @include(if: $c) {
                o1 {
                  ...a
                }
              }
            }
          }
          _e2: _entities(representations: $__batch_reps_2) {
            ... on T1 {
              x4: o1 {
                ...b
              }
              id5: o1 {
                ...d
              }
            }
          }
          _e3: _entities(representations: $__batch_reps_3) {
            ... on T1 {
              o1 {
                ...e
              }
            }
          }
          _e4: _entities(representations: $__batch_reps_4) {
            ... on T1 {
              ...f
            }
          }
        }
        fragment a on T1 {
          __typename
          ... on T1 {
            __typename
            x4: o1 {
              ...b
            }
            id5: o1 {
              ...d
            }
            id
          }
        }
        fragment b on T1 {
          __typename
          ... on T1 {
            ...c
          }
        }
        fragment c on T1 {
          __typename
          id
        }
        fragment d on T1 {
          __typename
          id
          ... on T1 {
            ...c
          }
        }
        fragment e on T1 {
          __typename
          ... on T1 {
            ...f
          }
        }
        fragment f on T1 {
          o1 {
            ...b
          }
        }
      },
    },
    Parallel {
      BatchFetch(service: "a") {
        {
          _e0(if: (!$b && !$c) || ($c && !$b)) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
          _e1(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1].o1|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T1].o1|[T1].o1|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e2(if: $a && $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e3(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1]"
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1].id5|[T1]"
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1].x4|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T1].o1|[T1].x4|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T1].o1|[T1].id5|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1].id5|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1].x4|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e4(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2].o1|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
          _e5(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T1].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e6(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2].o1|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
        }
        ($a:Boolean!,$c:Boolean!) {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T0 {
              ... on T0 @skip(if: $c) {
                o1 {
                  __typename
                  ... on T0 {
                    ...a
                  }
                  ... on T1 {
                    __typename
                    id
                  }
                  ... on T2 {
                    __typename
                    id
                  }
                }
              }
              ... on T0 @include(if: $c) {
                ... on T0 @include(if: $a) {
                  ...a
                }
                o1 {
                  __typename
                  ... on T0 {
                    s1
                    x6: s1 @include(if: $a)
                    s1 @include(if: $a)
                    x4: o1 {
                      ...e
                    }
                    id5: o1 {
                      ...f
                    }
                    s0
                    id
                  }
                  ... on T1 {
                    __typename
                    s0
                    id
                  }
                  ... on T2 {
                    __typename
                    s0
                    id
                  }
                }
              }
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T1 {
              ...b
            }
          }
          _e2: _entities(representations: $__batch_reps_2) {
            ... on T1 {
              ...b
            }
          }
          _e3: _entities(representations: $__batch_reps_3) {
            ... on T1 {
              ...b
            }
          }
          _e4: _entities(representations: $__batch_reps_4) {
            ... on T0 {
              x4: o1 {
                ...e
              }
              id5: o1 {
                ...f
              }
            }
          }
          _e5: _entities(representations: $__batch_reps_5) {
            ... on T1 {
              ... on T1 @include(if: $c) {
                ...b
              }
              ... on T1 @include(if: $a) {
                ...b
              }
            }
          }
          _e6: _entities(representations: $__batch_reps_6) {
            ... on T0 {
              ...a
            }
          }
        }
        fragment a on T0 {
          o1 {
            __typename
            ... on T1 {
              ...b
            }
            ... on T0 {
              ...c
            }
            ... on T2 {
              ...d
            }
          }
        }
        fragment b on T1 {
          s0
        }
        fragment c on T0 {
          s0
        }
        fragment d on T2 {
          s0
        }
        fragment e on I1 {
          __typename
          ... on T0 {
            s1
            s0
          }
          ... on T1 {
            s0
            _internal_qp_alias_0: s1
          }
          ... on T2 {
            s0
            _internal_qp_alias_1: s1
          }
        }
        fragment f on I1 {
          __typename
          ... on T1 {
            ...b
          }
          id
          ... on T0 {
            ...c
          }
          ... on T2 {
            ...d
          }
        }
      },
      BatchFetch(service: "c") {
        {
          _e0(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T1].o1|[T1].o1|[T1].x4|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T1].o1|[T1].x4|[T1]"
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T1].x4|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e1(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2].o1|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
          _e2(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T0].o1|[T2].x4|[T0]"
            ]
            {
              ... on T0 {
                __typename
                id
              }
            }
          }
          _e3(if: !$a && !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e4(if: !$a && !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
        }
        ($a:Boolean!,$c:Boolean!) {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T1 {
              s1
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T0 {
              ... on T0 @include(if: $c) {
                ...a
              }
              ... on T0 @include(if: $a) {
                x6: s1
                s1
              }
            }
          }
          _e2: _entities(representations: $__batch_reps_2) {
            ... on T0 {
              ...a
            }
          }
          _e3: _entities(representations: $__batch_reps_3) {
            ... on T2 {
              o0 {
                ...a
              }
            }
          }
          _e4: _entities(representations: $__batch_reps_3) {
            ... on T2 {
              o0 {
                __typename
                s1
              }
            }
          }
        }
        fragment a on T0 {
          s1
        }
      },
    },
    Parallel {
      Flatten(path: "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T1]") {
        Fetch(service: "b", if: (!$b && !$c) || ($c && !$b)) {
          {
            ... on T1 {
              __typename
              id
            }
          } =>
          ($c:Boolean!) {
            ... on T1 {
              ... on T1 @include(if: $c) {
                x4: o1 {
                  ...a
                }
                id5: o1 {
                  __typename
                  id
                  ... on T1 {
                    ...b
                  }
                }
              }
              ... on T1 @skip(if: $c) {
                o1 {
                  ...a
                }
              }
            }
          }
          fragment a on T1 {
            __typename
            ... on T1 {
              ...b
            }
          }
          fragment b on T1 {
            __typename
            id
          }
        },
      },
      BatchFetch(service: "d") {
        {
          _e0(if: (!$b && !$c) || ($c && !$b)) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                id
              }
            }
          }
          _e1(if: !$a && !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2]"
            ]
            {
              ... on T2 {
                __typename
                o0 {
                  s1
                }
                id
              }
            }
          }
        }
        ($c:Boolean!) {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T2 {
              ... on T2 @include(if: $c) {
                x4: o1 {
                  __typename
                  ... on T0 {
                    __typename
                    id
                    s0
                  }
                }
                id5: o1 {
                  __typename
                  id
                  ... on T0 {
                    ...a
                  }
                }
              }
              ... on T2 @skip(if: $c) {
                o1 {
                  __typename
                  ... on T0 {
                    ...a
                  }
                }
              }
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T2 {
              r1
            }
          }
        }
        fragment a on T0 {
          s0
        }
      },
    },
    Parallel {
      BatchFetch(service: "a") {
        {
          _e0(if: !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T1].o1|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e1(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T1].id5|[T1]"
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T1].x4|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e2(if: !$a && !$b && !$c) {
            paths: [
              "q2.@.o1|[T0].id2|[T0].o1|[T2].o0"
            ]
            {
              ... on T0 {
                __typename
                s1
              }
            }
          }
        }
        {
          _e0: _entities(representations: $__batch_reps_0) {
            ... on T1 {
              ...a
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T1 {
              ...a
            }
          }
          _e2: _entities(representations: $__batch_reps_2) {
            ... on T0 {
              s0
            }
          }
        }
        fragment a on T1 {
          s0
        }
      },
      BatchFetch(service: "c") {
        {
          _e0(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T1].x4|[T1]"
            ]
            {
              ... on T1 {
                __typename
                id
              }
            }
          }
          _e1(if: $c && !$b) {
            paths: [
              "q2.@.o1|[T0].id2|[T2].o1|[T0].o1|[T2].x4|[T0]"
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
            ... on T1 {
              s1
            }
          }
          _e1: _entities(representations: $__batch_reps_1) {
            ... on T0 {
              s1
            }
          }
        }
      },
    },
  },
},""",
    )


def test_schema_2_operation_1() raises:
    # Covers `fetch_graph._leave_right_away`,
    # `fetch_graph.process_requires_field_edge`,
    # `fetch_optimize_batch.can_be_batched_with`,
    # `fetch_optimize_utils.has_arguments_conflicts_with`,
    # `query_tree.requirement_cost`, `query_tree._add_resolved`, and more.
    assert_equal(
        _plan(
            random_schemas.schema_2(),
            """
            query($c: Boolean!, $b: Boolean!, $a: Boolean!) { q2 { id1: o0
            @skip(if: $c) { o1 @include(if: $c) { __typename } c0 { ...F0 ... on
            T0 { o0 { r0 } } } } } } fragment F0 on T1 { c0 { ... on U0 {
            __typename } ... on U0 @include(if: $b) { __typename } ... on U0
            @skip(if: true) { __typename } } s0 @skip(if: $b) }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      query ($c:Boolean!) {
        q2 {
          __typename
          ... on T0 {
            id @skip(if: $c)
          }
          id1: o0 @skip(if: $c) {
            __typename
            id
          }
        }
      }
    },
    BatchFetch(service: "d") {
      {
        _e0(if: !$c) {
          paths: [
            "q2.@.id1"
          ]
          {
            ... on T1 {
              __typename
              id
            }
          }
        }
        _e1(if: !$c) {
          paths: [
            "q2.@.id1"
          ]
          {
            ... on T1 {
              __typename
              id
            }
          }
        }
      }
      ($__context_2:String,$b:Boolean!,$__context_0:String,$__context_1:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on T1 {
            c0(v: $__context_2) {
              __typename
              ... on T0 {
                o0 {
                  __typename
                  id
                }
              }
            }
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on T1 {
            c0(v: $__context_0) {
              __typename
              ... on T1 {
                __typename
                s0 @skip(if: $b)
                id
                c0(v: $__context_1) {
                  __typename
                  ... on U0 @include(if: $b) {
                    __typename
                  }
                }
              }
            }
          }
        }
      }
    },
    Flatten(path: "q2.@.id1.c0|[T0].o0") {
      Fetch(service: "b", if: !$c) {
        {
          ... on T1 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            __typename
            id
            o0 {
              s0
              id
            }
          }
        }
      },
    },
    Flatten(path: "q2.@.id1.c0|[T0].o0") {
      Fetch(service: "d", if: !$c) {
        {
          ... on T1 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            s1
          }
        }
      },
    },
    Flatten(path: "q2.@.id1.c0|[T0].o0") {
      Fetch(service: "b", if: !$c) {
        {
          ... on T1 {
            __typename
            o0 {
              id
              s0
            }
            s1
            id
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


def test_schema_3_operation_1() raises:
    # Covers `best._added_by_list`, `fragment_groups._is_per_type`,
    # `graph._read_narrowed_fields`, `walker._held_type_path`,
    # `walker._process_inline_fragment`, `walker._find_planned_types`.
    assert_equal(
        _plan(
            random_schemas.schema_3(),
            """
            query($x: Boolean!, $y: Boolean!) { q2 { ... on T2 { a id } ... on T1
            { a id s } ... on T3 { a } ... on Node @skip(if: $x) { ... on T1 { b
            __typename sib { ... on T2 @include(if: $x) { c } ... on Mix {
            __typename } ... on Node { ... on T3 @skip(if: $x) { s __typename }
            ... on T1 @skip(if: $x) { s __typename } ... on T2 @include(if: $y) {
            s __typename } } } } ... on T3 { b __typename sib { ... on T2
            @include(if: $x) { c } ... on Mix { __typename } ... on Node { ... on
            T3 @skip(if: $x) { s __typename } ... on T1 @skip(if: $x) { s
            __typename } ... on T2 @include(if: $y) { s __typename } } } } ... on
            T2 { b __typename sib { ... on T2 @include(if: $x) { c } ... on Mix {
            __typename } ... on Node { ... on T3 @skip(if: $x) { s __typename }
            ... on T1 @skip(if: $x) { s __typename } ... on T2 @include(if: $y) {
            s __typename } } } } ... on Node { __typename } } } }
            """,
        ),
        """QueryPlan {
  Parallel {
    Fetch(service: "a") {
      query ($x:Boolean!,$y:Boolean!) {
        q2 {
          __typename
          ... on T2 {
            sib @skip(if: $x) {
              __typename
              ... on T2 {
                __typename
                id
                s @include(if: $y)
                __typename @include(if: $y)
              }
            }
          }
        }
      }
    },
    Fetch(service: "b") {
      query ($x:Boolean!) {
        q2 {
          __typename
          ... on T2 {
            a
            id
          }
          ... on Node @skip(if: $x) {
            __typename
            ... on T2 {
              __typename
              b
            }
          }
        }
      }
    },
  },
},""",
    )


def test_schema_4_operation_1() raises:
    # Covers `best.is_less`, `best._field_plan`, `best._pick_entrypoints`,
    # `fetch_graph._required_key`, `fetch_graph._key_of_entity_call`,
    # `fetch_graph.process_requires_field_edge`, and more.
    with assert_raises(
        contains="""Internal Error: Failed to find Satisfiable Key"""
    ):
        _ = _plan(
            random_schemas.schema_4(),
            """
            mutation($a: Boolean!) { ... on Mutation { m2 m1 { s1 r0 o0 { r0 } } }
            }
            """,
        )


def test_schema_5_operation_1() raises:
    # Covers `fetch_optimize_batch.finish_batched_steps`,
    # `walker._find_planned_types`, `walker._reachable_types`.
    assert_equal(
        _plan(
            random_schemas.schema_5(),
            """
            query($x: Boolean!, $y: Boolean!) { q3 { ... on T3 { c } ... on T2 { c
            } } q0 { ... on T2 { r } ... on T3 { b } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      {
        q0 {
          __typename
          ... on T2 {
            __typename
            id
          }
          ... on T3 {
            __typename
            id
          }
        }
        q3 {
          __typename
        }
      }
    },
    Flatten(path: "q0.@|[T2]") {
      Fetch(service: "c") {
        {
          ... on T2 {
            __typename
            id
          }
        } =>
        {
          ... on T2 {
            a
          }
        }
      },
    },
    BatchFetch(service: "a") {
      {
        _e0 {
          paths: [
            "q0.@|[T2]"
          ]
          {
            ... on T2 {
              __typename
              a
              id
            }
          }
        }
        _e1 {
          paths: [
            "q0.@|[T3]"
          ]
          {
            ... on T3 {
              __typename
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on T2 {
            r
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on T3 {
            b
          }
        }
      }
    },
  },
},""",
    )


def test_schema_6_operation_1() raises:
    # Covers `split_interface._keyless_implementations`,
    # `walker._check_edge_requirements`, `walker._has_own_key`,
    # `walker._resolve_context`.
    with assert_raises(contains="""No paths found for selection item: c1"""):
        _ = _plan(
            random_schemas.schema_6(),
            """
            query($a: Boolean!, $c: Boolean!, $b: Boolean!) { q2 { o1 { o0 { o0 {
            ... on T1 { c1 } } } } } } fragment F0 on I0 { o0 { s0 s1 } id s0
            __typename ... on I0 { id } ... on T2 @skip(if: $c) { s1 s0 @skip(if:
            $b) id4: s0 } }
            """,
        )


def test_schema_7_operation_1() raises:
    # Covers `walker._first_field_name`, `walker.walk_operation`.
    with assert_raises(
        contains="""No paths found for selection item: ...on Mutation @include(if: $x){m1{a b}}"""
    ):
        _ = _plan(
            random_schemas.schema_7(),
            """
            mutation($x:Boolean!,$y:Boolean!){ ... on Mutation @include(if: $x) {
            m1 { a b } } }
            """,
        )


def test_schema_8_operation_1() raises:
    # Covers `fetch_graph._add_input_for_types`,
    # `fetch_graph.process_requires_field_edge`,
    # `fetch_optimize_batch.finish_batched_steps`,
    # `fetch_step._wrap_with_condition`, `graph._read_narrowed_fields`.
    assert_equal(
        _plan(
            random_schemas.schema_8(),
            """
            query($x: Boolean!, $y: Boolean!) { n4 { ... on T1 @include(if: $x) {
            r c } ... on T2 @include(if: $x) { r c } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      {
        n4 {
          __typename
          ... on T1 {
            __typename
            id
          }
          ... on T2 {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: "n4.@|[T1|T2]") {
      Fetch(service: "c", if: $x) {
        {
          ... on T1 {
            __typename
            id
          }
          ... on T2 {
            __typename
            id
          }
        } =>
        {
          ... on T1 {
            c
          }
          ... on T2 {
            c
          }
        }
      },
    },
    Flatten(path: "n4.@|[T1|T2]") {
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
        ($x:Boolean!) {
          ... on T1 @include(if: $x) {
            r
          }
          ... on T2 @include(if: $x) {
            r
          }
        }
      },
    },
  },
},""",
    )


def test_schema_9_operation_1() raises:
    # Covers `best._cheapest_to_add`, `query_tree._has_trip`.
    assert_equal(
        _plan(
            random_schemas.schema_9(),
            """
            query($b: Boolean!, $c: Boolean!, $a: Boolean!) { q2 { ... on T0 { o0
            { ... on U0 { __typename } ... on T0 { r1 } } } ... on I0 @skip(if:
            $b) { x1: s1 @include(if: $a) } } } fragment F0 on T1 { r1 @skip(if:
            $b) o1 @include(if: $c) { __typename } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "c") {
      query ($b:Boolean!) {
        q2 {
          __typename
          ... on T0 {
            ...a
          }
          ... on T0 @skip(if: $b) {
            ...a
          }
          ... on T1 @skip(if: $b) {
            __typename
            id
          }
        }
      }
      fragment a on T0 {
        __typename
        id
      }
    },
    BatchFetch(service: "b") {
      {
        _e0(if: $a && !$b) {
          paths: [
            "q2|[T0|T1]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
            ... on T1 {
              __typename
              id
            }
          }
        }
        _e1 {
          paths: [
            "q2|[T0]"
          ]
          {
            ... on T0 {
              __typename
              id
            }
          }
        }
      }
      ($a:Boolean!) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on T0 @include(if: $a) {
            x1: s1
          }
          ... on T1 @include(if: $a) {
            x1: s1
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on T0 {
            o0 {
              __typename
              ... on T0 {
                __typename
                id
                s1
                s0
                r0
                r1
              }
            }
          }
        }
      }
    },
  },
},""",
    )


def test_schema_10_operation_1() raises:
    # Covers `graph._read_narrowed_fields`,
    # `query_plan_optimize.optimize_parallel_node`,
    # `walker._hold_narrowed_types`.
    assert_equal(
        _plan(
            random_schemas.schema_10(),
            """
            query($b: Boolean!, $a: Boolean!, $c: Boolean!) { q2 id1: q1 { id o0 {
            s1 q { q1 { s0 @skip(if: $b) o0 { id o0 { s2(p: 3) @skip(if: $a) x2:
            s1 } q { q0 q2 q0 @include(if: $b) } } id } } x3: o1 { o1 { id
            @include(if: $b) s1 @include(if: $b) } o0 { o0 @skip(if: $b) { o0 {
            s2(p: 2) id s0 } s1 @include(if: $c) r1 } id @include(if: $b) s0 } s0
            } __typename } id } q3 { s0 id id } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: "d") {
        {
          q3 {
            s0
            id
          }
        }
      },
      Fetch(service: "b") {
        {
          q2
          id1: q1 {
            o0 {
              __typename
              s1
              id
            }
            id
          }
        }
      },
    },
    Flatten(path: "id1.o0") {
      Fetch(service: "d") {
        {
          ... on T2 {
            __typename
            id
          }
        } =>
        ($b:Boolean!) {
          ... on T2 {
            q {
              __typename
            }
            x3: o1 {
              o1 {
                id @include(if: $b)
                s1 @include(if: $b)
              }
              o0 {
                __typename
                id
                id @include(if: $b)
              }
              s0
            }
          }
        }
      },
    },
    Parallel {
      Flatten(path: "id1.o0.x3.o0") {
        Fetch(service: "b") {
          {
            ... on T2 {
              __typename
              id
            }
          } =>
          ($b:Boolean!,$c:Boolean!) {
            ... on T2 {
              s0
              ... on T2 @skip(if: $b) {
                o0 {
                  o0 {
                    s2(p: 2)
                    id
                    s0
                  }
                  s1 @include(if: $c)
                  r1
                }
              }
            }
          }
        },
      },
      Flatten(path: "id1.o0.q") {
        Fetch(service: "b") {
          query ($a:Boolean!,$b:Boolean!) {
            q1 {
              o0 {
                __typename
                id
                o0 {
                  s2(p: 3) @skip(if: $a)
                  x2: s1
                }
              }
              s0 @skip(if: $b)
              id
            }
          }
        },
      },
    },
    Flatten(path: "id1.o0.q.q1.o0") {
      Fetch(service: "d") {
        {
          ... on T2 {
            __typename
            id
          }
        } =>
        {
          ... on T2 {
            q {
              __typename
            }
          }
        }
      },
    },
    Flatten(path: "id1.o0.q.q1.o0.q") {
      Fetch(service: "b") {
        query ($b:Boolean!) {
          q0
          q2
          q0 @include(if: $b)
        }
      },
    },
  },
},""",
    )


def test_schema_11_operation_1() raises:
    # Covers `graph._context_arguments`, `walker._resolve_context`.
    with assert_raises(contains="""No paths found for selection item: c0"""):
        _ = _plan(
            random_schemas.schema_11(),
            """
            query($c: Boolean!, $a: Boolean!, $v2: Int) { ... on Query @skip(if:
            $a) { q0 { o1 { o0 { o1 { o1 { o1 { s0 id } } } id ... on T1 { id }
            ... on T1 @include(if: $c) { o1 { x1: o1 { s2 s0 r0 } } } ...F0 } ...
            on T2 @include(if: $c) { s1 o0 { o1 @include(if: $a) @skip(if: $c) {
            id s2 } s0 } o0 { id s0 } } ... on T2 @skip(if: $a) { c0 x6: s2(p: 1)
            r0 } ... on T2 { id s1 } } s2 @include(if: false) @skip(if: $a) s0 }
            q2 q2 } } fragment F0 on I0 { s1 o1 { r0 x2: c0 x3: o0 { s1
            @include(if: $a) x4: id } } s0 ... on U0 { ... on T1 { s0 id
            @include(if: $c) } ... on I0 { s0 } ... on T1 { s2(p: $v2) x5: s1 } }
            ... on T0 { o0 { id id } } ... on U0 @include(if: false) { __typename
            } }
            """,
        )


def test_schema_12_operation_1() raises:
    # Covers `walker.find_leaf_paths`, `walker._unreachable_field`,
    # `walker._process_inline_fragment`, `walker._typename_leaf`,
    # `walker._process_field`.
    with assert_raises(
        contains="""No paths found for selection item: __typename"""
    ):
        _ = _plan(
            random_schemas.schema_12(),
            """
            query($b: Boolean!, $a: Boolean!, $c: Boolean!) { ...F0 @include(if:
            $b) ... on Query { __typename } } fragment F0 on Query { books {
            edition { isbn isbn x1: book { catalogId __typename } } edition { isbn
            isbn isbn @skip(if: $b) } x2: isRecommended @include(if: $a) @skip(if:
            $a) } id3: books { isRecommended isRecommended isRecommended @skip(if:
            $c) } books { isRecommended } }
            """,
        )


def test_schema_13_operation_1() raises:
    # Covers `fetch_covered._abstract_typename`, `query_tree.object_sources`,
    # `walker._fragment_requirement_paths`.
    assert_equal(
        _plan(
            random_schemas.schema_13(),
            """
            query($a: Boolean!, $c: Boolean!) { x1: q1 { s0 } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "b") {
      {
        x1: q1 {
          __typename
          id
        }
      }
    },
    Flatten(path: "x1.@") {
      Fetch(service: "a") {
        {
          ... on I0 {
            __typename
            id
          }
        } =>
        {
          ... on I0 {
            __typename
            ... on T0 {
              s0
            }
          }
        }
      },
    },
    Flatten(path: "x1.@") {
      Fetch(service: "b") {
        {
          ... on T1 {
            __typename
            ... on T0 {
              s0
            }
            ... on T1 {
              s0
            }
          }
        } =>
        {
          ... on I0 {
            s0
          }
        }
      },
    },
  },
},""",
    )


def test_schema_14_operation_1() raises:
    # Covers `graph.field_resolvable_for`, `walker.field_target_subgraph_ids`.
    with assert_raises(contains="""No paths found for selection item: name"""):
        _ = _plan(
            random_schemas.schema_14(),
            """
            query($a: Boolean!, $b: Boolean!, $c: Boolean!) { me { friends { x2:
            friends { friends { ...F0 } } } } } fragment F0 on User { friends
            @skip(if: $c) { id __typename } name name }
            """,
        )


def test_schema_15_operation_1() raises:
    # Covers `fragment_groups._clusters`, `normalize._flatten_redundant`,
    # `walker._process_field`.
    assert_equal(
        _plan(
            random_schemas.schema_15(),
            """
            query($x:Boolean!,$y:Boolean!){ nodes { ... on T2 { a @skip(if: true)
            } ... on T1 { a @skip(if: true) } } }
            """,
        ),
        """QueryPlan {
  Fetch(service: "a") {
    {
      nodes {
        __typename
      }
    }
  },
},""",
    )


def test_schema_16_operation_1() raises:
    # Covers `fetch_optimize_batch.can_be_batched_with`,
    # `fetch_optimize_utils.can_merge_context`.
    assert_equal(
        _plan(
            random_schemas.schema_16(),
            """
            query($v0: Int, $a: Boolean!, $b: Boolean!, $c: Boolean!) { account {
            ... on User { child { child { txs { amount(multiplier: $v0) } } } }
            ... { txs { x2: fromUnion } } } }
            """,
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: "a") {
      {
        account {
          __typename
          ... on User {
            __typename
            child {
              child {
                __typename
                currency
                txs {
                  ...a
                }
              }
            }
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
    BatchFetch(service: "a") {
      {
        _e0 {
          paths: [
            "account|[Other].txs.@"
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
            "account|[User].txs.@"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
        _e2 {
          paths: [
            "account|[User].child.child.txs.@"
          ]
          {
            ... on Transaction {
              __typename
              id
            }
          }
        }
      }
      ($__context_2:String,$__context_1:String,$v0:Int,$__context_0:String) {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Transaction {
            x2: fromUnion(code: $__context_2)
          }
        }
        _e1: _entities(representations: $__batch_reps_1) {
          ... on Transaction {
            x2: fromUnion(code: $__context_1)
          }
        }
        _e2: _entities(representations: $__batch_reps_2) {
          ... on Transaction {
            amount(code: $__context_0, multiplier: $v0)
          }
        }
      }
    },
  },
},""",
    )


def test_schema_17_operation_1() raises:
    # Covers `walker._process_inline_fragment`, `walker._holds`.
    with assert_raises(contains="""No paths found for selection item: I1"""):
        _ = _plan(
            random_schemas.schema_17(),
            """
            query($a: Boolean!, $b: Boolean!, $c: Boolean!) { q1 { ... on I1
            @skip(if: $c) { s0 } } }
            """,
        )


def test_schema_18_operation_1() raises:
    # Covers `fetch_graph._add_context_arguments`, `walker._tree_cost`.
    with assert_raises(
        contains="""@fromContext on a field selected by @requires or another @fromContext selection is not supported"""
    ):
        _ = _plan(
            random_schemas.schema_18(),
            """
            { user { card { deep } } }
            """,
        )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
