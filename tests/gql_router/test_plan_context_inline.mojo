# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Query plan tests with a supergraph of their own, ported from Hive Router
`0.6.2` `query_planner/tests/context.rs`.

Each plan is the text that Hive Router gives for the same supergraph and
operation.
"""

from _plan_harness import _plan
from std.testing import TestSuite, assert_equal


def test_contextual_fetches_carry_a_compiled_template() raises:
    var sdl = String(
        """schema @link(url: \"https://specs.apollo.dev/link/v1.0\") @link(url: \"https://specs.apollo.dev/join/v0.5\", for: EXECUTION) @link(url: \"https://specs.apollo.dev/context/v0.1\", for: SECURITY) @link(url: \"https://specs.apollo.dev/inaccessible/v0.2\", for: SECURITY) {
  query: Query
  mutation: Mutation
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
  overrideLabel: String
  contextArguments: [join__ContextArgument!]
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
  type: String!
  context: String!
  selection: join__FieldValue!
}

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

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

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

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ENUM | ENUM_VALUE | SCALAR | INPUT_OBJECT | INPUT_FIELD_DEFINITION | ARGUMENT_DEFINITION

enum join__Graph {
  A @join__graph(name: \"a\", url: \"\")
  B @join__graph(name: \"b\", url: \"\")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  users: [User] @join__field(graph: A)
  secondUsers: [User] @join__field(graph: A)
  account: Account @join__field(graph: A)
  viewer: Viewer @join__field(graph: A)
  _empty: String @join__field(graph: B) @inaccessible
}

type Mutation @join__type(graph: A) {
  updateUser(id: ID!): User
}

type User implements Account @join__type(graph: A, key: \"id\") @join__implements(graph: A, interface: \"Account\") @context(name: \"a__user\") {
  id: ID!
  currency: String
  child: User
  wrapper: Wrapper
  txs: [Transaction]
}

type Other implements Account @join__type(graph: A) @join__implements(graph: A, interface: \"Account\") @context(name: \"a__user\") {
  currency: String
  txs: [Transaction]
}

type Wrapper @join__type(graph: A) {
  txs: [Transaction]
}

type Transaction @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
  id: ID!
  base: Int @join__field(graph: A, external: true) @join__field(graph: B)
  amount(multiplier: Int): Int @join__field(
    graph: A
    contextArguments: [{context: \"a__user\", name: \"code\", type: \"String\", selection: \" { currency }\"}]
  )
  required(multiplier: Int): Int @join__field(
    graph: A
    requires: \"base\"
    contextArguments: [{context: \"a__user\", name: \"code\", type: \"String\", selection: \" { currency }\"}]
  )
  fromInterface: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__account\", name: \"code\", type: \"String\", selection: \" { currency }\"}]
  )
  fromUnion: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__viewer\", name: \"code\", type: \"String\", selection: \" ... on User { currency } ... on Other { currency }\"}]
  )
}

interface Account @join__type(graph: A) @context(name: \"a__account\") {
  currency: String
  txs: [Transaction]
}

union Viewer @join__type(graph: A) @join__unionMember(graph: A, member: \"User\") @join__unionMember(graph: A, member: \"Other\") @context(name: \"a__viewer\") = User | Other
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  users {
    txs {
      amount
    }
  }
}""",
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
    sdl = String(
        """schema @link(url: \"https://specs.apollo.dev/link/v1.0\") @link(url: \"https://specs.apollo.dev/join/v0.5\", for: EXECUTION) @link(url: \"https://specs.apollo.dev/context/v0.1\", for: SECURITY) @link(url: \"https://specs.apollo.dev/inaccessible/v0.2\", for: SECURITY) {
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
  overrideLabel: String
  contextArguments: [join__ContextArgument!]
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
  type: String!
  context: String!
  selection: join__FieldValue!
}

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

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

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

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ENUM | ENUM_VALUE | SCALAR | INPUT_OBJECT | INPUT_FIELD_DEFINITION | ARGUMENT_DEFINITION

enum join__Graph {
  A @join__graph(name: \"a\", url: \"\")
  B @join__graph(name: \"b\", url: \"\")
}

type Query @join__type(graph: A) @join__type(graph: B) {
  foo: Foo! @join__field(graph: A)
  bar: Bar! @join__field(graph: A)
  a: Int! @join__field(graph: B)
}

type Foo @join__type(graph: A, key: \"id\") @context(name: \"a__context\") {
  id: ID!
  prop: String!
  u: U!
}

type Bar @join__type(graph: A, key: \"id\") @context(name: \"a__context\") {
  id: ID!
  prop: String!
  u: U!
}

type U @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
  id: ID!
  field: Int! @join__field(graph: A, contextArguments: [{context: \"a__context\", name: \"a\", type: \"String\", selection: \"{ prop }\"}])
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  foo {
    u {
      field
    }
  }
  bar {
    u {
      field
    }
  }
}""",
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


def test_empty_context_selection_preserves_variable_names() raises:
    var sdl = String(
        """enum join__Graph {
    A @join__graph(name: \"a\", url: \"http://a\")
    B @join__graph(name: \"b\", url: \"http://b\")
}
type Query @join__type(graph: A) {
    users: [User]
    transaction: Transaction
    account: Account
    viewer: Viewer
    outer: Outer
    broken: Broken
}
interface Account @join__type(graph: A) @context(name: \"a__account\") {
    currency: String
    txs: [Transaction]
}
union Viewer @join__type(graph: A)
    @join__unionMember(graph: A, member: \"User\")
    @join__unionMember(graph: A, member: \"Other\")
    @context(name: \"a__viewer\") = User | Other
type User implements Account
    @join__type(graph: A, key: \"id\")
    @join__implements(graph: A, interface: \"Account\")
    @context(name: \"a__user\") {
    id: ID!
    currency: String
    child: User
    wrapper: Wrapper
    broken: Broken
    txs: [Transaction]
}
type Other @join__type(graph: A) {
    currency: String
    txs: [Transaction]
}
type Wrapper @join__type(graph: A) { txs: [Transaction] }
type Broken @join__type(graph: A) @context(name: \"a__user\") {
    currency: String @join__field(graph: A, external: true)
    txs: [Transaction]
}
type Outer @join__type(graph: A) @context(name: \"a__outer\") {
    code: String
    user: User
}
type Transaction @join__type(graph: A, key: \"id\") @join__type(graph: B, key: \"id\") {
    id: ID!
    base: Int @join__field(graph: A)
    amount: Int @join__field(graph: A, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__user\", selection: \"... on Other { currency }\"}
    ])
    detail: User @join__field(graph: A, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__user\", selection: \"... on Other { currency }\"}
    ])
    remote: Int @join__field(graph: B, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__user\", selection: \"... on Other { currency }\"}
    ])
    fromInterface: Int @join__field(graph: A, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__account\", selection: \"... on Other { currency }\"}
    ])
    fromUnion: Int @join__field(graph: A, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__viewer\", selection: \"... on User { currency } ... on Other { currency }\"}
    ])
    required: Int @join__field(graph: A, requires: \"base\", contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__user\", selection: \"... on Other { currency }\"}
    ])
    multiple: Int @join__field(graph: A, contextArguments: [
        {name: \"code\", type: \"String\", context: \"a__user\", selection: \"... on Other { currency }\"},
        {name: \"outer\", type: \"String!\", context: \"a__outer\", selection: \"{ code }\"}
    ])
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  users {
    txs {
      amount
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        users {
          __typename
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


def test_multi_type_fetch_does_not_require_contexts_from_mutually_exclusive_ancestors() raises:
    var sdl = String(
        """schema @link(url: \"https://specs.apollo.dev/link/v1.0\") @link(url: \"https://specs.apollo.dev/join/v0.5\", for: EXECUTION) @link(url: \"https://specs.apollo.dev/context/v0.1\", for: SECURITY) {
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
  overrideLabel: String
  contextArguments: [join__ContextArgument!]
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
  type: String!
  context: String!
  selection: join__FieldValue!
}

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

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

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
}

type Query @join__type(graph: A) {
  viewer: Viewer
}

type User @join__type(graph: A) @context(name: \"a__user\") {
  id: ID!
  txs: [Transaction]
}

type Other @join__type(graph: A) @context(name: \"a__other\") {
  id: ID!
  txs: [Adjustment]
}

type Transaction @join__type(graph: A, key: \"id\") {
  id: ID!
  amount: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__user\", name: \"kind\", type: \"String!\", selection: \" { __typename }\"}]
  )
}

type Adjustment @join__type(graph: A, key: \"id\") {
  id: ID!
  amount: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__other\", name: \"kind\", type: \"String!\", selection: \" { __typename }\"}]
  )
}

union Viewer @join__type(graph: A) @join__unionMember(graph: A, member: \"User\") @join__unionMember(graph: A, member: \"Other\") = User | Other
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  viewer {
    ... on User {
      txs {
        amount
      }
    }
    ... on Other {
      txs {
        amount
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        viewer {
          __typename
          ... on User {
            __typename
            txs {
              __typename
              id
            }
          }
          ... on Other {
            __typename
            txs {
              __typename
              id
            }
          }
        }
      }
    },
    Parallel {
      Flatten(path: \"viewer|[Other].txs.@\") {
        Fetch(service: \"a\") {
          {
            ... on Adjustment {
              __typename
              id
            }
          } =>
          ($__context_1:String!) {
            ... on Adjustment {
              amount(kind: $__context_1)
            }
          }
        },
      },
      Flatten(path: \"viewer|[User].txs.@\") {
        Fetch(service: \"a\") {
          {
            ... on Transaction {
              __typename
              id
            }
          } =>
          ($__context_0:String!) {
            ... on Transaction {
              amount(kind: $__context_0)
            }
          }
        },
      },
    },
  },
},""",
    )


def test_non_null_context_variables_disable_group_aliasing() raises:
    var sdl = String(
        """schema @link(url: \"https://specs.apollo.dev/link/v1.0\") @link(url: \"https://specs.apollo.dev/join/v0.5\", for: EXECUTION) @link(url: \"https://specs.apollo.dev/context/v0.1\", for: SECURITY) {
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
  overrideLabel: String
  contextArguments: [join__ContextArgument!]
) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

input join__ContextArgument {
  name: String!
  type: String!
  context: String!
  selection: join__FieldValue!
}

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

scalar join__FieldValue

directive @context(name: String!) repeatable on OBJECT | INTERFACE | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

scalar context__ContextFieldValue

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
}

type Query @join__type(graph: A) {
  viewer: Viewer
}

type User @join__type(graph: A) @context(name: \"a__user\") {
  id: ID!
  txs: [Transaction]
}

type Other @join__type(graph: A) @context(name: \"a__other\") {
  id: ID!
  txs: [Adjustment]
}

type Transaction @join__type(graph: A, key: \"id\") {
  id: ID!
  amount: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__user\", name: \"kind\", type: \"String!\", selection: \" { __typename }\"}]
  )
}

type Adjustment @join__type(graph: A, key: \"id\") {
  id: ID!
  amount: Int @join__field(
    graph: A
    contextArguments: [{context: \"a__other\", name: \"kind\", type: \"String!\", selection: \" { __typename }\"}]
  )
}

union Viewer @join__type(graph: A) @join__unionMember(graph: A, member: \"User\") @join__unionMember(graph: A, member: \"Other\") = User | Other
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  viewer {
    ... on User {
      txs {
        amount
      }
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        viewer {
          __typename
          ... on User {
            __typename
            txs {
              __typename
              id
            }
          }
        }
      }
    },
    Flatten(path: \"viewer|[User].txs.@\") {
      Fetch(service: \"a\") {
        {
          ... on Transaction {
            __typename
            id
          }
        } =>
        ($__context_0:String!) {
          ... on Transaction {
            amount(kind: $__context_0)
          }
        }
      },
    },
  },
},""",
    )


def test_requires_selection_that_sets_its_own_context() raises:
    var sdl = String(
        """schema
  @link(url: \"https://specs.apollo.dev/link/v1.0\")
  @link(url: \"https://specs.apollo.dev/join/v0.5\", for: EXECUTION)
  @link(url: \"https://specs.apollo.dev/authenticated/v0.1\", for: SECURITY)
  @link(url: \"https://specs.apollo.dev/context/v0.1\", for: SECURITY)
{
  query: Query
}

directive @authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @context__fromContext(field: context__ContextFieldValue) on ARGUMENT_DEFINITION

directive @join__directive(graphs: [join__Graph!], name: String!, args: join__DirectiveArguments) repeatable on SCHEMA | OBJECT | INTERFACE | FIELD_DEFINITION

directive @join__enumValue(graph: join__Graph!) repeatable on ENUM_VALUE

directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean, overrideLabel: String, contextArguments: [join__ContextArgument!]) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION

directive @join__graph(name: String!, url: String!) on ENUM_VALUE

directive @join__implements(graph: join__Graph!, interface: String!) repeatable on OBJECT | INTERFACE

directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR

directive @join__unionMember(graph: join__Graph!, member: String!) repeatable on UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

type Account
  @join__type(graph: A)
  @context(name: \"a__account\")
{
  tier: Tier!
  meta: JSON
  card: Card
}

type Card
  @join__type(graph: A, key: \"id\", resolvable: false)
  @join__type(graph: A, key: \"number\")
{
  id: ID!
  number: ID!
  perks: Int @join__field(graph: A, contextArguments: [{context: \"a__account\", name: \"tier\", type: \"Tier\", selection: \" { tier }\"}, {context: \"a__account\", name: \"meta\", type: \"JSON\", selection: \" { meta }\"}])
}

scalar context__ContextFieldValue

type Coupon
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  amount: Int @join__field(graph: A, contextArguments: [{context: \"a__shop\", name: \"currency\", type: \"String\", selection: \" { currency }\"}]) @join__field(graph: B)
}

input join__ContextArgument {
  name: String!
  type: String!
  context: String!
  selection: join__FieldValue!
}

scalar join__DirectiveArguments

scalar join__FieldSet

scalar join__FieldValue

enum join__Graph {
  A @join__graph(name: \"a\", url: \"http://a\")
  B @join__graph(name: \"b\", url: \"http://b\")
}

scalar JSON
  @join__type(graph: A)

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

type Member
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
  @context(name: \"a__member\")
{
  id: ID!
  plan: String! @join__field(graph: A, external: true) @join__field(graph: B)
  wallet: Wallet @join__field(graph: A)
}

type Offer
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  value: Int @join__field(graph: A, contextArguments: [{context: \"a__plan\", name: \"tier\", type: \"String\", selection: \" { tier }\"}]) @join__field(graph: B, external: true)
}

type Plan
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
  @context(name: \"a__plan\")
{
  id: ID!
  tier: String! @join__field(graph: A)
  offer: Offer @join__field(graph: A) @join__field(graph: B, external: true)
  discount: Int @join__field(graph: B, requires: \"offer { value }\")
}

type Query
  @join__type(graph: A)
  @join__type(graph: B)
{
  member: Member @join__field(graph: A)
  store: Store @join__field(graph: A)
  plan: Plan @join__field(graph: A)
  shop: Shop @join__field(graph: A)
  account: Account @join__field(graph: A)
  user: User @join__field(graph: A)
  coupon: Coupon @join__field(graph: B)
}

type Shelf
  @join__type(graph: A, key: \"id\")
  @join__type(graph: B, key: \"id\")
{
  id: ID!
  label: String @join__field(graph: A, external: true) @join__field(graph: B)
  price: Int @join__field(graph: A, contextArguments: [{context: \"a__store\", name: \"region\", type: \"String\", selection: \" { region }\"}])
}

type Shop
  @join__type(graph: A, key: \"id\")
  @context(name: \"a__shop\")
{
  id: ID!
  currency: String
  coupon: Coupon
}

type Store
  @join__type(graph: A, key: \"id\")
  @context(name: \"a__store\")
{
  id: ID!
  region: String!
  shelf: Shelf @join__field(graph: A, provides: \"label\")
}

enum Tier
  @join__type(graph: A)
{
  GOLD @join__enumValue(graph: A)
  SILVER @join__enumValue(graph: A)
}

type User
  @join__type(graph: A, key: \"id\")
  @context(name: \"a__user\")
{
  id: ID!
  secret: String @authenticated
  vault: Vault
}

type Vault
  @join__type(graph: A, key: \"id\")
{
  id: ID!
  balance: Int @join__field(graph: A, contextArguments: [{context: \"a__user\", name: \"secret\", type: \"String\", selection: \" { secret }\"}]) @authenticated
}

type Wallet
  @join__type(graph: A, key: \"id\")
{
  id: ID!
  apply: Int @join__field(graph: A, contextArguments: [{context: \"a__member\", name: \"plan\", type: \"String\", selection: \" { plan }\"}])
}
"""
    )
    assert_equal(
        _plan(
            sdl,
            """{
  plan {
    discount
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        plan {
          __typename
          id
          tier
          offer {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"plan.offer\") {
      Fetch(service: \"a\") {
        {
          ... on Offer {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Offer {
            value(tier: $__context_0)
          }
        }
      },
    },
    Flatten(path: \"plan\") {
      Fetch(service: \"b\") {
        {
          ... on Plan {
            __typename
            offer {
              value
            }
            id
          }
        } =>
        {
          ... on Plan {
            discount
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
  plan {
    discount
    offer {
      value
    }
  }
}""",
        ),
        """QueryPlan {
  Sequence {
    Fetch(service: \"a\") {
      {
        plan {
          __typename
          id
          tier
          offer {
            __typename
            id
          }
        }
      }
    },
    Flatten(path: \"plan.offer\") {
      Fetch(service: \"a\") {
        {
          ... on Offer {
            __typename
            id
          }
        } =>
        ($__context_0:String) {
          ... on Offer {
            value(tier: $__context_0)
          }
        }
      },
    },
    Flatten(path: \"plan\") {
      Fetch(service: \"b\") {
        {
          ... on Plan {
            __typename
            offer {
              value
            }
            id
          }
        } =>
        {
          ... on Plan {
            discount
          }
        }
      },
    },
  },
},""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
