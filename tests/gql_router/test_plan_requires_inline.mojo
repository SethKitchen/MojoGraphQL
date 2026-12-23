# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan tests with a supergraph of their own, ported from Hive Router
`0.6.2` `query_planner/tests/requires.rs`.

Each plan is the text that Hive Router gives for the same supergraph and
operation.
"""

from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_requires_provider_does_not_depend_on_an_earlier_field() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION)
{
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  B @join__graph(name: \"b\", url: \"http://b\")
  C @join__graph(name: \"c\", url: \"http://c\")
  D @join__graph(name: \"d\", url: \"http://d\")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

type Product
  @join__type(graph: B, key: \"id\")
  @join__type(graph: C, key: \"id\")
  @join__type(graph: D, key: \"id\")
{
  id: ID!
  p: String @join__field(graph: B) @join__field(graph: C) @join__field(graph: D, external: true)
  related: Product @join__field(graph: B)
  q: String @join__field(graph: C) @join__field(graph: D, external: true)
  score: Int @join__field(graph: D, requires: \"p q\")
}

type Query
  @join__type(graph: B)
  @join__type(graph: C)
  @join__type(graph: D)
{
  topB: Product @join__field(graph: B)
  top: Product @join__field(graph: D)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  topB {
    score
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        topB {
          __typename
          id
          p
        }
      }
    },
    Flatten(path: \"topB\") {
      Fetch(service: \"c\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            q
          }
        }
      },
    },
    Flatten(path: \"topB\") {
      Fetch(service: \"d\") {
        {
          ... on Product {
            __typename
            p
            q
            id
          }
        } =>
        {
          ... on Product {
            score
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """{
  top {
    related {
      score
    }
  }
  topB {
    score
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: \"b\") {
        {
          topB {
            __typename
            id
            p
          }
        }
      },
      Fetch(service: \"d\") {
        {
          top {
            __typename
            id
          }
        }
      },
    },
    Flatten(path: \"top\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            related {
              __typename
              id
              p
            }
          }
        }
      },
    },
    BatchFetch(service: \"c\") {
      {
        _e0 {
          paths: [
            \"top.related\"
            \"topB\"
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
      }
    },
    BatchFetch(service: \"d\") {
      {
        _e0 {
          paths: [
            \"top.related\"
            \"topB\"
          ]
          {
            ... on Product {
              __typename
              p
              q
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            score
          }
        }
      }
    },
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """{
  topB {
    score
  }
  top {
    related {
      score
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: \"d\") {
        {
          top {
            __typename
            id
          }
        }
      },
      Fetch(service: \"b\") {
        {
          topB {
            __typename
            id
            p
          }
        }
      },
    },
    Flatten(path: \"top\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            id
          }
        } =>
        {
          ... on Product {
            related {
              __typename
              id
              p
            }
          }
        }
      },
    },
    BatchFetch(service: \"c\") {
      {
        _e0 {
          paths: [
            \"top.related\"
            \"topB\"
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
      }
    },
    BatchFetch(service: \"d\") {
      {
        _e0 {
          paths: [
            \"top.related\"
            \"topB\"
          ]
          {
            ... on Product {
              __typename
              p
              q
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Product {
            score
          }
        }
      }
    },
  },
},""",
    )


def test_requires_provider_follows_where_the_object_came_from() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION)
{
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

interface Account
  @join__type(graph: ACCOUNTS, key: \"id\")
  @join__type(graph: EXTRA, key: \"id\", isInterfaceObject: true)
  @join__type(graph: OBJECTS, key: \"id\", isInterfaceObject: true)
  @join__type(graph: SCORING, key: \"id\", isInterfaceObject: true)
{
  id: ID!
  tag: String @join__field(graph: EXTRA) @join__field(graph: OBJECTS) @join__field(graph: SCORING, external: true)
  score: Int @join__field(graph: SCORING, requires: \"tag\")
}

type Admin implements Account
  @join__implements(graph: ACCOUNTS, interface: \"Account\")
  @join__type(graph: ACCOUNTS, key: \"id\")
{
  id: ID!
  tag: String @join__field
  score: Int @join__field
}

scalar join__FieldSet

enum join__Graph {
  ACCOUNTS @join__graph(name: \"accounts\", url: \"http://accounts\")
  EXTRA @join__graph(name: \"extra\", url: \"http://extra\")
  OBJECTS @join__graph(name: \"objects\", url: \"http://objects\")
  SCORING @join__graph(name: \"scoring\", url: \"http://scoring\")
}

scalar link__Import

enum link__Purpose {
  \"\"\"
  `SECURITY` features provide metadata necessary to securely resolve fields.
  \"\"\"
  SECURITY

  \"\"\"
  `EXECUTION` features provide metadata necessary for operation execution.
  \"\"\"
  EXECUTION
}

type Query
  @join__type(graph: ACCOUNTS)
  @join__type(graph: EXTRA)
  @join__type(graph: OBJECTS)
  @join__type(graph: SCORING)
{
  accounts: [Account] @join__field(graph: ACCOUNTS)
  objectAccounts: [Account] @join__field(graph: OBJECTS)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  accounts {
    ... on Admin {
      score
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"accounts\") {
      {
        accounts {
          __typename
          ... on Admin {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"accounts.@|[Admin]\") {
      Fetch(service: \"extra\") {
        {
          ... on Account {
            __typename
            id
          }
        } =>
        {
          ... on Account {
            tag
          }
        }
      },
    },
    Flatten(path: \"accounts.@|[Admin]\") {
      Fetch(service: \"scoring\") {
        {
          ... on Account {
            __typename
            tag
            id
          }
        } =>
        {
          ... on Account {
            score
          }
        }
      },
    },
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """{
  accounts {
    ... on Admin {
      score
    }
  }
  objectAccounts {
    ... on Admin {
      score
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: \"objects\") {
        {
          objectAccounts {
            __typename
            id
          }
        }
      },
      Fetch(service: \"accounts\") {
        {
          accounts {
            __typename
            ... on Admin {
              __typename
              id
            }
          }
        }
      },
    },
    Parallel {
      Flatten(path: \"objectAccounts.@\") {
        Fetch(service: \"accounts\") {
          {
            ... on Account {
              __typename
              id
            }
          } =>
          {
            ... on Account {
              __typename
              ... on Admin {
                __typename
                id
              }
            }
          }
        },
      },
      Flatten(path: \"accounts.@|[Admin]\") {
        Fetch(service: \"extra\") {
          {
            ... on Account {
              __typename
              id
            }
          } =>
          {
            ... on Account {
              tag
            }
          }
        },
      },
    },
    Flatten(path: \"objectAccounts.@|[Admin]\") {
      Fetch(service: \"objects\") {
        {
          ... on Account {
            __typename
            id
          }
        } =>
        {
          ... on Account {
            tag
          }
        }
      },
    },
    BatchFetch(service: \"scoring\") {
      {
        _e0 {
          paths: [
            \"objectAccounts.@|[Admin]\"
            \"accounts.@|[Admin]\"
          ]
          {
            ... on Account {
              __typename
              tag
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Account {
            score
          }
        }
      }
    },
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """{
  objectAccounts {
    ... on Admin {
      score
    }
  }
  accounts {
    ... on Admin {
      score
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Parallel {
      Fetch(service: \"accounts\") {
        {
          accounts {
            __typename
            ... on Admin {
              __typename
              id
            }
          }
        }
      },
      Fetch(service: \"objects\") {
        {
          objectAccounts {
            __typename
            id
          }
        }
      },
    },
    Parallel {
      Flatten(path: \"accounts.@|[Admin]\") {
        Fetch(service: \"extra\") {
          {
            ... on Account {
              __typename
              id
            }
          } =>
          {
            ... on Account {
              tag
            }
          }
        },
      },
      Flatten(path: \"objectAccounts.@\") {
        Fetch(service: \"accounts\") {
          {
            ... on Account {
              __typename
              id
            }
          } =>
          {
            ... on Account {
              __typename
              ... on Admin {
                __typename
                id
              }
            }
          }
        },
      },
    },
    Flatten(path: \"objectAccounts.@|[Admin]\") {
      Fetch(service: \"objects\") {
        {
          ... on Account {
            __typename
            id
          }
        } =>
        {
          ... on Account {
            tag
          }
        }
      },
    },
    BatchFetch(service: \"scoring\") {
      {
        _e0 {
          paths: [
            \"objectAccounts.@|[Admin]\"
            \"accounts.@|[Admin]\"
          ]
          {
            ... on Account {
              __typename
              tag
              id
            }
          }
        }
      }
      {
        _e0: _entities(representations: $__batch_reps_0) {
          ... on Account {
            score
          }
        }
      }
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
