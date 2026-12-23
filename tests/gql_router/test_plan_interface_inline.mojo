# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan tests with a supergraph of their own, ported from Hive Router
`0.6.2` `query_planner/tests/interface.rs`.

Each plan is the text that Hive Router gives for the same supergraph and
operation.
"""

from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import TestSuite, assert_equal


def test_conditional_fragment_under_a_narrowed_field_gets_its_typename() raises:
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  length: Int
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """query($v: Boolean!) {
  media {
    ... on Book @include(if: $v) {
      title
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      media {
        __typename
        ... on Book {
          title @include(if: $v)
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """query($x: Boolean!) {
  media @include(if: $x) {
    ... on Book {
      title
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\", if: $x) {
    query ($x:Boolean!) {
      media @include(if: $x) {
        __typename
        ... on Book {
          title
        }
      }
    }
  },
},""",
    )
    sdl = String(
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  shelf: Shelf @join__field(graph: A)
}

type Shelf
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """query($v: Boolean!) {
  shelf {
    media {
      ... on Book @include(if: $v) {
        title
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      shelf {
        media {
          __typename
          ... on Book {
            title @include(if: $v)
          }
        }
      }
    }
  },
},""",
    )


def test_cancelled_while_checking_a_shareable_interface_field() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.4\", for: EXECUTION)
{
  query: Query
}

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  isbn: String @join__field(graph: A)
  title: String @join__field(graph: B)
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    id
    ... on Book {
      isbn
    }
    ... on Movie {
      title
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        ... on Book {
          isbn
        }
        id
      }
    }
  },
},""",
    )


def test_conditional_interface_wrapper_under_a_narrowed_field() raises:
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  length: Int
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """query($v: Boolean!) {
  media {
    ... on Media @include(if: $v) {
      id
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      media {
        ... on Media @include(if: $v) {
          id
        }
      }
    }
  },
},""",
    )
    assert_equal(
        _plan(
            sdl,
            """query($v: Boolean!) {
  media {
    ... on Media @include(if: $v) {
      id
      ... on Movie {
        length
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      media {
        ... on Media @include(if: $v) {
          __typename
          id
        }
      }
    }
  },
},""",
    )
    sdl = String(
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  shelf: Shelf @join__field(graph: A)
}

type Shelf
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """query($v: Boolean!) {
  shelf {
    media {
      ... on Media @include(if: $v) {
        id
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    query ($v:Boolean!) {
      shelf {
        media {
          ... on Media @include(if: $v) {
            id
          }
        }
      }
    }
  },
},""",
    )


def test_interface_field_beside_fragments_read_with_them() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.4\", for: EXECUTION)
{
  query: Query
}

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media & Readable
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: A, interface: \"Readable\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
  pages: Int @join__field(graph: A)
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: \"[Readable]\") @join__field(graph: B, type: \"[Media]\")
}

interface Readable implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__type(graph: A)
{
  id: ID!
  pages: Int
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    id
    ... on Book {
      pages
    }
    ... on Movie {
      title
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      media {
        __typename
        ... on Book {
          pages
        }
        id
      }
    }
  },
},""",
    )


def test_interface_field_from_another_subgraph_deep_under_keyless_interfaces() raises:
    var sdl = String(
        """schema @link(url: \"https://specs.apollo.dev/link/v1.0\") @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__field(
  graph: join__Graph
  requires: join__FieldSet
  provides: join__FieldSet
  type: String
  external: Boolean
  override: String
  usedOverridden: Boolean
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
  key: join__FieldSet
  extension: Boolean! = false
  resolvable: Boolean! = true
  isInterfaceObject: Boolean! = false
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

scalar join__FieldSet

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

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

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  products: [Product] @join__field(graph: A)
}

type Book implements Product @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") @join__implements(graph: A, interface: \"Product\") {
  id: ID!
  dimensions: ProductDimension
  related: [Product] @join__field(graph: A)
}

type Comic implements Product @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") @join__implements(graph: A, interface: \"Product\") {
  id: ID!
  dimensions: ProductDimension
  related: [Product] @join__field(graph: A)
}

type Magazine implements Product @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") @join__implements(graph: A, interface: \"Product\") {
  id: ID!
  dimensions: ProductDimension
  related: [Product] @join__field(graph: A)
}

type ProductDimension @join__type(graph: A) @join__type(graph: B) {
  size: String
  weight: Float @join__field(graph: B)
}

interface Product @join__type(graph: A) {
  dimensions: ProductDimension
  related: [Product]
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  products {
    related {
      related {
        related {
          related {
            related {
              related {
                related {
                  related {
                    related {
                      related {
                        related {
                          related {
                            related {
                              related {
                                dimensions {
                                  weight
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
        products {
          related {
            related {
              related {
                related {
                  related {
                    related {
                      related {
                        related {
                          related {
                            related {
                              related {
                                related {
                                  related {
                                    related {
                                      __typename
                                      ... on Book {
                                        __typename
                                        id
                                      }
                                      ... on Comic {
                                        __typename
                                        id
                                      }
                                      ... on Magazine {
                                        __typename
                                        id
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
                }
              }
            }
          }
        }
      }
    },
    Flatten(path: \"products.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@.related.@\") {
      Fetch(service: \"b\") {
        {
          ... on Book {
            __typename
            id
          }
          ... on Comic {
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
          ... on Comic {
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
        }
      },
    },
  },
},""",
    )


def test_interface_field_under_a_narrowed_field_is_not_narrowed() raises:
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  next: Media
  title: String
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
  next: Media
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  next: Media
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  books: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  books {
    next {
      ... on Book {
        title
      }
      ... on Movie {
        title
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      books {
        next {
          __typename
          ... on Book {
            title
          }
          ... on Movie {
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
            sdl,
            """{
  books {
    ... on Book {
      title
    }
    next {
      id
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      books {
        __typename
        ... on Book {
          title
        }
        next {
          id
        }
      }
    }
  },
},""",
    )
    sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.4\", for: EXECUTION)
{
  query: Query
}

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
  next: Media
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
  next: Media
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
  next: Media
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  books: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
  movies: [Media] @join__field(graph: A, type: \"[Movie]\") @join__field(graph: B, type: \"[Media]\")
  shelf: Shelf @join__field(graph: A)
}

type Shelf
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  top: Media @join__field(graph: A, type: \"Book\") @join__field(graph: B, type: \"Media\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  shelf {
    top {
      next {
        ... on Movie {
          title
        }
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"a\") {
    {
      shelf {
        top {
          next {
            __typename
            ... on Movie {
              title
            }
          }
        }
      }
    }
  },
},""",
    )


def test_narrowed_field_holds_the_types_of_the_subgraphs_override_leaves() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.4\", for: EXECUTION)
{
  query: Query
}

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Book implements Media
  @join__implements(graph: B, interface: \"Media\")
  @join__implements(graph: C, interface: \"Media\")
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
  @join__type(graph: C, key: \"id\")
{
  id: ID!
  title: String
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
  C @join__graph(name: \"c\", url: \"http://c\")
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

interface Media
  @join__type(graph: B)
  @join__type(graph: C)
{
  id: ID!
  title: String
}

type Movie implements Media
  @join__implements(graph: B, interface: \"Media\")
  @join__implements(graph: C, interface: \"Media\")
  @join__type(graph: B, key: \"id\")
  @join__type(graph: C, key: \"id\")
{
  id: ID!
  title: String
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C)
{
  shelf: Shelf @join__field(graph: B)
}

type Shelf
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
  @join__type(graph: C, key: \"id\")
{
  id: ID!
  media: [Media] @join__field(graph: A, override: \"b\", type: \"[Book]\", overrideLabel: \"percent(50)\") @join__field(graph: B, type: \"[Media]\", overrideLabel: \"percent(50)\") @join__field(graph: C, type: \"[Media]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  shelf {
    media {
      ... on Book {
        title
      }
      ... on Movie {
        title
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"b\") {
      {
        shelf {
          __typename
          id
        }
      }
    },
    Flatten(path: \"shelf\") {
      Fetch(service: \"a\") {
        {
          ... on Shelf {
            __typename
            id
          }
        } =>
        {
          ... on Shelf {
            media {
              __typename
              ... on Book {
                title
              }
            }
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
  shelf {
    media {
      ... on Book {
        title
      }
      ... on Movie {
        title
      }
    }
  }
}""",
            PlannerOverrideContext.from_percentage(99.0),
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      shelf {
        media {
          __typename
          title
        }
      }
    }
  },
},""",
    )


def test_narrowed_field_in_a_subgraph_that_sorts_last() raises:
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

type Book implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__implements(graph: B, interface: \"Media\")
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
  isbn: String @join__field(graph: B)
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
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

interface Media
  @join__type(graph: A)
  @join__type(graph: B)
{
  id: ID!
}

type Movie implements Media
  @join__implements(graph: A, interface: \"Media\")
  @join__type(graph: A)
{
  id: ID!
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  media: [Media] @join__field(graph: A, type: \"[Media]\") @join__field(graph: B, type: \"[Book]\")
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    ... on Book {
      isbn
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"b\") {
    {
      media {
        __typename
        ... on Book {
          isbn
        }
      }
    }
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
