# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan tests with a supergraph of their own, ported from Hive Router
`0.6.2` `query_planner/tests/`: `defer.rs`, `dependencies.rs`, `overrides.rs`,
`provides.rs`, `root_types.rs` and `union.rs`.

Each plan is the text that Hive Router gives for the same supergraph and
operation.
"""

from _plan_harness import _plan
from gql_router.graph import PlannerOverrideContext
from std.testing import TestSuite, assert_equal

# --- defer.rs ---


def test_conditional_fragment_at_the_root_has_no_type_condition() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
  requires: join__FieldSet
  provides: join__FieldSet
  type: String
  external: Boolean
  override: String
  usedOverridden: Boolean
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
  interface: String!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
  key: join__FieldSet
  extension: Boolean! = false
  resolvable: Boolean! = true
  isInterfaceObject: Boolean! = false
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
  member: String!
) repeatable on UNION

directive @link(
  url: String
  as: String
  for: link__Purpose
  import: [link__Import]
) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  ACCOUNTS @join__graph(name: \"accounts\", url: \"http://0.0.0.0:4200/accounts\")
  INVENTORY
    @join__graph(name: \"inventory\", url: \"http://0.0.0.0:4200/inventory\")
  PRODUCTS @join__graph(name: \"products\", url: \"http://0.0.0.0:4200/products\")
  REVIEWS @join__graph(name: \"reviews\", url: \"http://0.0.0.0:4200/reviews\")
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
  @join__type(graph: INVENTORY, key: \"upc\")
  @join__type(graph: PRODUCTS, key: \"upc\")
  @join__type(graph: REVIEWS, key: \"upc\") {
  upc: String!
  weight: Int
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
  price: Int
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
  inStock: Boolean @join__field(graph: INVENTORY)
  shippingEstimate: Int @join__field(graph: INVENTORY, requires: \"price weight\")
  name: String @join__field(graph: PRODUCTS)
  reviews: [Review] @join__field(graph: REVIEWS)
  notes: String @join__field(graph: PRODUCTS)
  internal: String @join__field(graph: PRODUCTS)
}

type Query
  @join__type(graph: ACCOUNTS)
  @join__type(graph: INVENTORY)
  @join__type(graph: PRODUCTS)
  @join__type(graph: REVIEWS) {
  me: User @join__field(graph: ACCOUNTS)
  user(id: ID!): User @join__field(graph: ACCOUNTS)
  users: [User] @join__field(graph: ACCOUNTS)
  topProducts(first: Int = 5): [Product] @join__field(graph: PRODUCTS)
}

type Review @join__type(graph: REVIEWS, key: \"id\") {
  id: ID!
  body: String
  product: Product
  author: User @join__field(graph: REVIEWS, provides: \"username\")
}

type User
  @join__type(graph: ACCOUNTS, key: \"id\")
  @join__type(graph: REVIEWS, key: \"id\") {
  id: ID!
  name: String @join__field(graph: ACCOUNTS)
  username: String
    @join__field(graph: ACCOUNTS)
    @join__field(graph: REVIEWS, external: true)
  birthday: Int @join__field(graph: ACCOUNTS)
  reviews: [Review] @join__field(graph: REVIEWS)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """query($x: Boolean!) {
  me {
    id
  }
  ... @include(if: $x) {
    me {
      name
    }
  }
}""",
        ),
        """QueryPlan {
  Fetch(service: \"accounts\") {
    query ($x:Boolean!) {
      me {
        id
      }
      ... on Query @include(if: $x) {
        me {
          name
        }
      }
    }
  },
},""",
    )


# --- dependencies.rs ---


def test_a_fetch_depends_only_on_what_it_reads() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION) {
  query: Query
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
  requires: join__FieldSet
  provides: join__FieldSet
  type: String
  external: Boolean
  override: String
  usedOverridden: Boolean
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
  interface: String!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
  key: join__FieldSet
  extension: Boolean! = false
  resolvable: Boolean! = true
  isInterfaceObject: Boolean! = false
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
  member: String!
) repeatable on UNION

directive @link(
  url: String
  as: String
  for: link__Purpose
  import: [link__Import]
) repeatable on SCHEMA

scalar join__FieldSet

enum join__Graph {
  ACCOUNTS @join__graph(name: \"accounts\", url: \"http://0.0.0.0:4200/accounts\")
  INVENTORY
    @join__graph(name: \"inventory\", url: \"http://0.0.0.0:4200/inventory\")
  PRODUCTS @join__graph(name: \"products\", url: \"http://0.0.0.0:4200/products\")
  REVIEWS @join__graph(name: \"reviews\", url: \"http://0.0.0.0:4200/reviews\")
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
  @join__type(graph: INVENTORY, key: \"upc\")
  @join__type(graph: PRODUCTS, key: \"upc\")
  @join__type(graph: REVIEWS, key: \"upc\") {
  upc: String!
  weight: Int
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
  price: Int
    @join__field(graph: INVENTORY, external: true)
    @join__field(graph: PRODUCTS)
  inStock: Boolean @join__field(graph: INVENTORY)
  shippingEstimate: Int @join__field(graph: INVENTORY, requires: \"price weight\")
  name: String @join__field(graph: PRODUCTS)
  reviews: [Review] @join__field(graph: REVIEWS)
  notes: String @join__field(graph: PRODUCTS)
  internal: String @join__field(graph: PRODUCTS)
}

type Query
  @join__type(graph: ACCOUNTS)
  @join__type(graph: INVENTORY)
  @join__type(graph: PRODUCTS)
  @join__type(graph: REVIEWS) {
  me: User @join__field(graph: ACCOUNTS)
  user(id: ID!): User @join__field(graph: ACCOUNTS)
  users: [User] @join__field(graph: ACCOUNTS)
  topProducts(first: Int = 5): [Product] @join__field(graph: PRODUCTS)
}

type Review @join__type(graph: REVIEWS, key: \"id\") {
  id: ID!
  body: String
  product: Product
  author: User @join__field(graph: REVIEWS, provides: \"username\")
}

type User
  @join__type(graph: ACCOUNTS, key: \"id\")
  @join__type(graph: REVIEWS, key: \"id\") {
  id: ID!
  name: String @join__field(graph: ACCOUNTS)
  username: String
    @join__field(graph: ACCOUNTS)
    @join__field(graph: REVIEWS, external: true)
  birthday: Int @join__field(graph: ACCOUNTS)
  reviews: [Review] @join__field(graph: REVIEWS)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  topProducts {
    upc
    inStock
    reviews {
      author {
        name
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"products\") {
      {
        topProducts {
          __typename
          upc
        }
      }
    },
    Parallel {
      Flatten(path: \"topProducts.@\") {
        Fetch(service: \"reviews\") {
          {
            ... on Product {
              __typename
              upc
            }
          } =>
          {
            ... on Product {
              reviews {
                author {
                  __typename
                  id
                }
              }
            }
          }
        },
      },
      Flatten(path: \"topProducts.@\") {
        Fetch(service: \"inventory\") {
          {
            ... on Product {
              __typename
              upc
            }
          } =>
          {
            ... on Product {
              inStock
            }
          }
        },
      },
    },
    Flatten(path: \"topProducts.@.reviews.@.author\") {
      Fetch(service: \"accounts\") {
        {
          ... on User {
            __typename
            id
          }
        } =>
        {
          ... on User {
            name
          }
        }
      },
    },
  },
},""",
    )


def test_mutation_fields_depend_on_the_one_before() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.3\", for: EXECUTION) {
  query: Query
  mutation: Mutation
}

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(
  graph: join__Graph
  requires: join__FieldSet
  provides: join__FieldSet
  type: String
  external: Boolean
  override: String
  usedOverridden: Boolean
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(
  graph: join__Graph!
  interface: String!
) repeatable on OBJECT | INTERFACE

directive @join__type(
  graph: join__Graph!
  key: join__FieldSet
  extension: Boolean! = false
  resolvable: Boolean! = true
  isInterfaceObject: Boolean! = false
) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(
  graph: join__Graph!
  member: String!
) repeatable on UNION

directive @link(
  url: String
  as: String
  for: link__Purpose
  import: [link__Import]
) repeatable on SCHEMA

input AddProductInput @join__type(graph: A) {
  name: String!
  price: Float!
}

scalar join__FieldSet

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://localhost:4200/mutations/a\")
  B @join__graph(name: \"b\", url: \"http://localhost:4200/mutations/b\")
  C @join__graph(name: \"c\", url: \"http://localhost:4200/mutations/c\")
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

type Mutation
  @join__type(graph: A)
  @join__type(graph: B)
  @join__type(graph: C) {
  addProduct(input: AddProductInput!): Product! @join__field(graph: A)
  multiply(by: Int!): Int! @join__field(graph: A)
  delete: Int! @join__field(graph: B)
  add(num: Int!): Int! @join__field(graph: C)
}

type Product @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
  id: ID!
  name: String! @join__field(graph: A)
  price: Float! @join__field(graph: A) @join__field(graph: B, external: true)
  isExpensive: Boolean! @join__field(graph: B, requires: \"price\")
  isAvailable: Boolean! @join__field(graph: B)
}

type Query @join__type(graph: A) @join__type(graph: B) @join__type(graph: C) {
  product(id: ID!): Product! @join__field(graph: A)
  products: [Product!]! @join__field(graph: A)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """mutation {
  create: addProduct(input: {name: \"new\", price: 599.99}) {
    isExpensive
  }
  count: add(num: 1)
  deleted: delete
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      mutation {
        create: addProduct(input: {name: \"new\", price: 599.99}) {
          __typename
          id
          price
        }
      }
    },
    Flatten(path: \"create\") {
      Fetch(service: \"b\") {
        {
          ... on Product {
            __typename
            price
            id
          }
        } =>
        {
          ... on Product {
            isExpensive
          }
        }
      },
    },
    Fetch(service: \"c\") {
      mutation {
        count: add(num: 1)
      }
    },
    Fetch(service: \"b\") {
      mutation {
        deleted: delete
      }
    },
  },
},""",
    )


# --- overrides.rs ---


def test_override_of_interface_member_field() raises:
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

interface Account
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: FOURTH, key: \"id\", isInterfaceObject: true)
{
  id: ID!
  title: String! @join__field(graph: FIRST) @join__field(graph: FOURTH, external: true)
  fullTitle: String! @join__field(graph: FOURTH, requires: \"title\")
}

type Admin implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: THIRD, key: \"id\")
{
  id: ID!
  title: String! @join__field(graph: FIRST, usedOverridden: true) @join__field(graph: THIRD, override: \"first\")
  fullTitle: String! @join__field
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  FIRST @join__graph(name: \"first\", url: \"\")
  FOURTH @join__graph(name: \"fourth\", url: \"\")
  THIRD @join__graph(name: \"third\", url: \"\")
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

type Moderator implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
{
  id: ID!
  title: String!
  fullTitle: String! @join__field
}

type Query
  @join__type(graph: FIRST)
  @join__type(graph: FOURTH)
  @join__type(graph: THIRD)
{
  accounts: [Account] @join__field(graph: FIRST)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  accounts {
    title
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"first\") {
      {
        accounts {
          __typename
          ... on Admin {
            __typename
            id
          }
          ... on Moderator {
            title
          }
        }
      }
    },
    Flatten(path: \"accounts.@|[Admin]\") {
      Fetch(service: \"third\") {
        {
          ... on Admin {
            __typename
            id
          }
        } =>
        {
          ... on Admin {
            title
          }
        }
      },
    },
  },
},""",
    )


def test_progressive_override_of_interface_member_field() raises:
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

interface Account
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: FOURTH, key: \"id\", isInterfaceObject: true)
{
  id: ID!
  title: String! @join__field(graph: FIRST) @join__field(graph: FOURTH, external: true)
  fullTitle: String! @join__field(graph: FOURTH, requires: \"title\")
}

type Admin implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: THIRD, key: \"id\")
{
  id: ID!
  title: String! @join__field(graph: FIRST, usedOverridden: true, overrideLabel: \"percent(50)\") @join__field(graph: THIRD, override: \"first\", overrideLabel: \"percent(50)\")
  fullTitle: String! @join__field
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  FIRST @join__graph(name: \"first\", url: \"\")
  FOURTH @join__graph(name: \"fourth\", url: \"\")
  THIRD @join__graph(name: \"third\", url: \"\")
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

type Moderator implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
{
  id: ID!
  title: String!
  fullTitle: String! @join__field
}

type Query
  @join__type(graph: FIRST)
  @join__type(graph: FOURTH)
  @join__type(graph: THIRD)
{
  accounts: [Account] @join__field(graph: FIRST)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  accounts {
    title
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"first\") {
      {
        accounts {
          __typename
          ... on Admin {
            __typename
            id
          }
          ... on Moderator {
            title
          }
        }
      }
    },
    Flatten(path: \"accounts.@|[Admin]\") {
      Fetch(service: \"third\") {
        {
          ... on Admin {
            __typename
            id
          }
        } =>
        {
          ... on Admin {
            title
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
    title
  }
}""",
            PlannerOverrideContext.from_percentage(90.0),
        ),
        """QueryPlan {
  Fetch(service: \"first\") {
    {
      accounts {
        __typename
        title
      }
    }
  },
},""",
    )


def test_progressive_override_of_interface_member_field_in_fragment() raises:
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

interface Account
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: FOURTH, key: \"id\", isInterfaceObject: true)
{
  id: ID!
  title: String! @join__field(graph: FIRST) @join__field(graph: FOURTH, external: true)
  fullTitle: String! @join__field(graph: FOURTH, requires: \"title\")
}

type Admin implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
  @join__type(graph: THIRD, key: \"id\")
{
  id: ID!
  title: String! @join__field(graph: FIRST, usedOverridden: true, overrideLabel: \"percent(50)\") @join__field(graph: THIRD, override: \"first\", overrideLabel: \"percent(50)\")
  fullTitle: String! @join__field
}

scalar join__DirectiveArguments

scalar join__FieldSet

enum join__Graph {
  FIRST @join__graph(name: \"first\", url: \"\")
  FOURTH @join__graph(name: \"fourth\", url: \"\")
  THIRD @join__graph(name: \"third\", url: \"\")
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

type Moderator implements Account
  @join__implements(graph: FIRST, interface: \"Account\")
  @join__type(graph: FIRST, key: \"id\")
{
  id: ID!
  title: String!
  fullTitle: String! @join__field
}

type Query
  @join__type(graph: FIRST)
  @join__type(graph: FOURTH)
  @join__type(graph: THIRD)
{
  accounts: [Account] @join__field(graph: FIRST)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  accounts {
    ... on Admin {
      title
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"first\") {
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
      Fetch(service: \"third\") {
        {
          ... on Admin {
            __typename
            id
          }
        } =>
        {
          ... on Admin {
            title
          }
        }
      },
    },
  },
},""",
    )


# --- provides.rs ---


def test_fragments_under_a_provided_field_stay_apart_for_a_subgraph_without_one_type() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    shelf: Shelf @join__field(graph: A, provides: \"items { id }\")
}
type Shelf @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    items: [Media] @join__field(graph: A, external: true) @join__field(graph: B)
}
interface Media @join__type(graph: A) @join__type(graph: B) {
    id: ID!
}
type Book implements Media @join__implements(graph: A, interface: \"Media\") @join__implements(graph: B, interface: \"Media\") @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
}
type Movie implements Media @join__implements(graph: B, interface: \"Media\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  shelf {
    items {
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
    Fetch(service: \"a\") {
      {
        shelf {
          __typename
          id
        }
      }
    },
    Flatten(path: \"shelf\") {
      Fetch(service: \"b\") {
        {
          ... on Shelf {
            __typename
            id
          }
        } =>
        {
          ... on Shelf {
            items {
              __typename
              ... on Movie {
                title
              }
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


# --- root_types.rs ---


def test_shareable_subscription_field_uses_one_stream() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    ping: Boolean @join__field(graph: A)
}
type Subscription @join__type(graph: A) @join__type(graph: B) {
    orderUpdated: Order
}
type Order @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    total: Int @join__field(graph: A)
    eta: String @join__field(graph: B)
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """subscription {
  orderUpdated {
    total
    eta
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Subscription {
      Fetch(service: \"a\") {
        subscription {
          orderUpdated {
            __typename
            total
            id
          }
        }
      },
    },
    Flatten(path: \"orderUpdated\") {
      Fetch(service: \"b\") {
        {
          ... on Order {
            __typename
            id
          }
        } =>
        {
          ... on Order {
            eta
          }
        }
      },
    },
  },
},""",
    )


# --- union.rs ---


def test_fragment_planned_for_several_types_keeps_them_on_a_path_at_its_type() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
union Media @join__type(graph: B) @join__unionMember(graph: B, member: \"Book\") @join__unionMember(graph: B, member: \"Movie\") = Book | Movie
type Book @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    pages: Int
}
type Movie @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    length: Int
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    ... on Book {
      title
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
          title
        }
      }
    }
  },
},""",
    )
    sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    media: Media @join__field(graph: A, type: \"Book\") @join__field(graph: B, type: \"Media\")
}
union Media @join__type(graph: B) @join__unionMember(graph: B, member: \"Book\") @join__unionMember(graph: B, member: \"Movie\") = Book | Movie
type Book @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    pages: Int
}
type Movie @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    length: Int
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    ... on Book {
      title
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
          title
        }
      }
    }
  },
},""",
    )
    sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"\")
    B @join__graph(name: \"b\", url: \"\")
}
type Query @join__type(graph: A) @join__type(graph: B) {
    media: [Media] @join__field(graph: A, type: \"[Book]\") @join__field(graph: B, type: \"[Media]\")
}
union Media @join__type(graph: B) @join__unionMember(graph: B, member: \"Book\") @join__unionMember(graph: B, member: \"Movie\") = Book | Movie
type Book @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    pages: Int
}
type Movie @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    title: String
    length: Int
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  media {
    ... on Movie {
      title
    }
    ... on Book {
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
          title
        }
      }
    }
  },
},""",
    )


def test_union_field_narrowed_in_a_subgraph_keeps_the_shared_member_in_any_order() raises:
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

type Book
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
  pages: Int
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

union Media
  @join__type(graph: A)
  @join__unionMember(graph: A, member: \"Book\")
  @join__unionMember(graph: A, member: \"Movie\")
 = Book | Movie

type Movie
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  title: String
  length: Int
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
      title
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
          title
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
  media {
    ... on Movie {
      title
    }
    ... on Book {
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
          title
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
  media {
    ... on Book {
      title
      pages
    }
    ... on Movie {
      title
      length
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
          title
          pages
        }
      }
    }
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
