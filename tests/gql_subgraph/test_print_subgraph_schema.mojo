# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `print_subgraph_schema` and `_service.sdl`.

The cases are those of the upstream suites of `@apollo/subgraph` 2.14.4,
`src/__tests__/printSubgraphSchema.test.ts` and the `@tag directive` cases of
`src/__tests__/buildSubgraphSchema.test.ts`. `@apollo/subgraph` 2.17.1 ships
no tests. The expected text comes from `@apollo/subgraph` 2.17.1 itself, run
in Node.js with the same SDL.
"""

from std.testing import TestSuite, assert_equal
from _helpers import assert_service_sdl, subgraph
from gql_schema.build import BuildOptions, build_schema
from gql_subgraph.print_subgraph_schema import (
    print_schema_with_directives,
    print_subgraph_schema,
)


def test_adds_tag_for_fed1_schema() raises:
    assert_service_sdl(
        subgraph(
            """type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}"""
        ),
        """type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}""",
    )
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}"""
            )
        ),
        """schema {
  query: Query
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}

scalar _FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = User

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}""",
    )


def test_adds_tag_for_fed2_schema() raises:
    assert_service_sdl(
        subgraph(
            """extend schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", "@tag"])
type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}"""
        ),
        '''extend schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", "@tag"])

type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY
  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}

scalar federation__FieldSet

directive @key(fields: federation__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @federation__requires(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__provides(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__external on OBJECT | FIELD_DEFINITION

directive @federation__extends on OBJECT | INTERFACE

directive @federation__inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @federation__shareable on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!) on FIELD_DEFINITION

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type _Service {
  sdl: String
}

scalar _Any

union _Entity = User

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}''',
    )
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", "@tag"])
type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", "@tag"]) {
  query: Query
}

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

directive @key(fields: federation__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @federation__requires(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__provides(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__external on OBJECT | FIELD_DEFINITION

directive @federation__extends on OBJECT | INTERFACE

directive @federation__inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @federation__shareable on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!) on FIELD_DEFINITION

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type User @key(fields: "email") @tag(name: "tagOnType") {
  email: String @tag(name: "tagOnField")
}

interface Thing @tag(name: "tagOnInterface") {
  name: String
}

union UserButAUnion @tag(name: "tagOnUnion") = User

scalar CustomScalar @tag(name: "tagOnCustomScalar")

enum Enum @tag(name: "tagOnEnum") {
  ENUM_VALUE @tag(name: "tagOnEnumValue")
}

scalar link__Import

enum link__Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY
  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}

scalar federation__FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = User

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}''',
    )


def test_prints_a_scalar_without_a_directive_correctly() raises:
    assert_equal(
        print_subgraph_schema(subgraph("""scalar JSON""")),
        """schema {
  query: Query
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

scalar JSON

scalar _FieldSet

type _Service {
  sdl: String
}

type Query {
  _service: _Service!
}""",
    )


def test_prints_types_in_schema_order() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """type Review { id: ID } extend type Review { title: String } extend type Product @key(fields: "upc") { upc: String @external reviews: [Review] } extend type Query { a: Int }"""
            )
        ),
        """schema {
  query: Query
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type Review {
  id: ID
  title: String
}

type Product @key(fields: "upc") {
  upc: String @external
  reviews: [Review]
}

type Query {
  a: Int
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

scalar _FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = Product""",
    )


def test_prints_a_subgraph_correctly() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """schema {
  query: RootQuery
  mutation: Mutation
}

extend schema
  @link(url: "https://specs.apollo.dev/federation/v2.14", import: ["@key", "@requires", "@provides", "@external", "@tag", "@extends", "@shareable", "@inaccessible", "@override", "@composeDirective", "@interfaceObject"])

directive @stream on FIELD

directive @transform(from: String!) on FIELD

directive @cacheControl(maxAge: Int, scope: CacheControlScope, inheritMaxAge: Boolean) on FIELD_DEFINITION | OBJECT | INTERFACE | UNION

enum CacheControlScope
  @tag(name: "from-reviews")
{
  PUBLIC @tag(name: "from-reviews")
  PRIVATE
}

scalar JSON
  @tag(name: "from-reviews")
  @specifiedBy(url: "https://json-spec.dev")

type RootQuery {
  user(id: ID!): User
  me: User @cacheControl(maxAge: 1000, scope: PRIVATE)
}

type PasswordAccount
  @key(fields: "email")
{
  email: String!
}

type SMSAccount
  @key(fields: "number")
{
  number: String
}

union AccountType
  @tag(name: "from-accounts")
 = PasswordAccount | SMSAccount

type UserMetadata {
  name: String
  address: String
  description: String
}

type User
  @key(fields: "id")
  @key(fields: "username name { first last }")
  @tag(name: "from-accounts")
{
  id: ID! @tag(name: "accounts")
  name: Name @cacheControl(inheritMaxAge: true)
  username: String @shareable
  birthDate(locale: String @tag(name: "admin")): String @tag(name: "admin") @tag(name: "dev")
  account: AccountType
  metadata: [UserMetadata]
  ssn: String
}

type Name {
  first: String
  last: String
}

type Mutation {
  login(username: String!, password: String!, userId: String @deprecated(reason: "Use username instead")): User
}

type Library
  @key(fields: "id")
{
  id: ID!
  name: String @external
  userAccount(id: ID! = 1): User @requires(fields: "name")
  description: String @override(from: "books")
}
"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/federation/v2.14", import: ["@key", "@requires", "@provides", "@external", "@tag", "@extends", "@shareable", "@inaccessible", "@override", "@composeDirective", "@interfaceObject"]) {
  query: RootQuery
  mutation: Mutation
}

directive @stream on FIELD

directive @transform(from: String!) on FIELD

directive @cacheControl(maxAge: Int, scope: CacheControlScope, inheritMaxAge: Boolean) on FIELD_DEFINITION | OBJECT | INTERFACE | UNION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

directive @key(fields: federation__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @requires(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @provides(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @external on OBJECT | FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @shareable repeatable on OBJECT | FIELD_DEFINITION

directive @override(from: String!, label: String) on FIELD_DEFINITION

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | SCHEMA

directive @composeDirective(name: String) repeatable on SCHEMA

directive @interfaceObject on OBJECT

directive @federation__authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__requiresScopes(scopes: [[federation__Scope!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__policy(policies: [[federation__Policy!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @federation__fromContext(field: federation__ContextFieldValue) on ARGUMENT_DEFINITION

directive @federation__cost(weight: Int!) on ARGUMENT_DEFINITION | ENUM | FIELD_DEFINITION | INPUT_FIELD_DEFINITION | OBJECT | SCALAR

directive @federation__listSize(assumedSize: Int, slicingArguments: [String!], sizedFields: [String!], requireOneSlicingArgument: Boolean = true) on FIELD_DEFINITION

directive @federation__cacheTag(format: String!) repeatable on OBJECT | FIELD_DEFINITION

enum CacheControlScope @tag(name: "from-reviews") {
  PUBLIC @tag(name: "from-reviews")
  PRIVATE
}

scalar JSON @tag(name: "from-reviews") @specifiedBy(url: "https://json-spec.dev")

type RootQuery {
  user(id: ID!): User
  me: User @cacheControl(maxAge: 1000, scope: PRIVATE)
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

type PasswordAccount @key(fields: "email") {
  email: String!
}

type SMSAccount @key(fields: "number") {
  number: String
}

union AccountType @tag(name: "from-accounts") = PasswordAccount | SMSAccount

type UserMetadata {
  name: String
  address: String
  description: String
}

type User @key(fields: "id") @key(fields: "username name { first last }") @tag(name: "from-accounts") {
  id: ID! @tag(name: "accounts")
  name: Name @cacheControl(inheritMaxAge: true)
  username: String @shareable
  birthDate(locale: String @tag(name: "admin")): String @tag(name: "admin") @tag(name: "dev")
  account: AccountType
  metadata: [UserMetadata]
  ssn: String
}

type Name {
  first: String
  last: String
}

type Mutation {
  login(username: String!, password: String!, userId: String @deprecated(reason: "Use username instead")): User
}

type Library @key(fields: "id") {
  id: ID!
  name: String @external
  userAccount(id: ID! = 1): User @requires(fields: "name")
  description: String @override(from: "books")
}

scalar link__Import

enum link__Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY
  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}

scalar federation__FieldSet

scalar federation__Scope

scalar federation__Policy

scalar federation__ContextFieldValue

type _Service {
  sdl: String
}

scalar _Any

union _Entity = Library | PasswordAccount | SMSAccount | User''',
    )


def test_prints_reviews_subgraph_correctly() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend schema
  @link(url: "https://specs.apollo.dev/federation/v2.14", import: ["@key", "@requires", "@provides", "@external", "@tag", "@extends", "@shareable", "@inaccessible", "@override", "@composeDirective", "@interfaceObject"])

directive @stream on FIELD

directive @transform(from: String!) on FIELD

type Query {
  topReviews(first: Int = 5): [Review]
}

type Review
  @key(fields: "id")
{
  id: ID!
  body(format: Boolean = false): String
  author: User @provides(fields: "username")
  product: Product
  metadata: [MetadataOrError]
}

input UpdateReviewInput
  @tag(name: "from-reviews")
{
  id: ID!
  body: String @tag(name: "from-reviews")
}

type UserMetadata {
  address: String @external
}

type User
  @key(fields: "id")
  @tag(name: "from-reviews")
{
  id: ID!
  username: String @external
  reviews: [Review]
  numberOfReviews: Int!
  metadata: [UserMetadata] @external
  goodAddress: Boolean @requires(fields: "metadata { address }")
}

interface Product
  @tag(name: "from-reviews")
{
  reviews: [Review] @tag(name: "from-reviews")
}

type Furniture implements Product
  @key(fields: "upc")
{
  upc: String!
  reviews: [Review]
}

type Book implements Product
  @key(fields: "isbn")
{
  isbn: String!
  reviews: [Review]
  similarBooks: [Book]! @external
  relatedReviews: [Review!]! @requires(fields: "similarBooks { isbn }")
}

interface Vehicle {
  retailPrice: String
}

type Car implements Vehicle
  @key(fields: "id")
{
  id: String!
  price: String @external
  retailPrice: String @requires(fields: "price")
}

type Van implements Vehicle
  @key(fields: "id")
{
  id: String!
  price: String @external
  retailPrice: String @requires(fields: "price")
}

input ReviewProduct {
  upc: String!
  body: String!
  stars: Int @deprecated(reason: "Stars are no longer in use")
}

type Mutation {
  reviewProduct(input: ReviewProduct!): Product
  updateReview(review: UpdateReviewInput! @tag(name: "from-reviews")): Review
  deleteReview(id: ID!): Boolean
}

type KeyValue
  @shareable
  @tag(name: "from-reviews")
{
  key: String! @tag(name: "from-reviews")
  value: String!
}

type Error
  @shareable
{
  code: Int
  message: String
}

union MetadataOrError = KeyValue | Error
"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/federation/v2.14", import: ["@key", "@requires", "@provides", "@external", "@tag", "@extends", "@shareable", "@inaccessible", "@override", "@composeDirective", "@interfaceObject"]) {
  query: Query
  mutation: Mutation
}

directive @stream on FIELD

directive @transform(from: String!) on FIELD

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

directive @key(fields: federation__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @requires(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @provides(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @external on OBJECT | FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @shareable repeatable on OBJECT | FIELD_DEFINITION

directive @override(from: String!, label: String) on FIELD_DEFINITION

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | SCHEMA

directive @composeDirective(name: String) repeatable on SCHEMA

directive @interfaceObject on OBJECT

directive @federation__authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__requiresScopes(scopes: [[federation__Scope!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__policy(policies: [[federation__Policy!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @federation__fromContext(field: federation__ContextFieldValue) on ARGUMENT_DEFINITION

directive @federation__cost(weight: Int!) on ARGUMENT_DEFINITION | ENUM | FIELD_DEFINITION | INPUT_FIELD_DEFINITION | OBJECT | SCALAR

directive @federation__listSize(assumedSize: Int, slicingArguments: [String!], sizedFields: [String!], requireOneSlicingArgument: Boolean = true) on FIELD_DEFINITION

directive @federation__cacheTag(format: String!) repeatable on OBJECT | FIELD_DEFINITION

type Query {
  topReviews(first: Int = 5): [Review]
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

type Review @key(fields: "id") {
  id: ID!
  body(format: Boolean = false): String
  author: User @provides(fields: "username")
  product: Product
  metadata: [MetadataOrError]
}

input UpdateReviewInput @tag(name: "from-reviews") {
  id: ID!
  body: String @tag(name: "from-reviews")
}

type UserMetadata {
  address: String @external
}

type User @key(fields: "id") @tag(name: "from-reviews") {
  id: ID!
  username: String @external
  reviews: [Review]
  numberOfReviews: Int!
  metadata: [UserMetadata] @external
  goodAddress: Boolean @requires(fields: "metadata { address }")
}

interface Product @tag(name: "from-reviews") {
  reviews: [Review] @tag(name: "from-reviews")
}

type Furniture implements Product @key(fields: "upc") {
  upc: String!
  reviews: [Review]
}

type Book implements Product @key(fields: "isbn") {
  isbn: String!
  reviews: [Review]
  similarBooks: [Book]! @external
  relatedReviews: [Review!]! @requires(fields: "similarBooks { isbn }")
}

interface Vehicle {
  retailPrice: String
}

type Car implements Vehicle @key(fields: "id") {
  id: String!
  price: String @external
  retailPrice: String @requires(fields: "price")
}

type Van implements Vehicle @key(fields: "id") {
  id: String!
  price: String @external
  retailPrice: String @requires(fields: "price")
}

input ReviewProduct {
  upc: String!
  body: String!
  stars: Int @deprecated(reason: "Stars are no longer in use")
}

type Mutation {
  reviewProduct(input: ReviewProduct!): Product
  updateReview(review: UpdateReviewInput! @tag(name: "from-reviews")): Review
  deleteReview(id: ID!): Boolean
}

type KeyValue @shareable @tag(name: "from-reviews") {
  key: String! @tag(name: "from-reviews")
  value: String!
}

type Error @shareable {
  code: Int
  message: String
}

union MetadataOrError = KeyValue | Error

scalar link__Import

enum link__Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY
  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}

scalar federation__FieldSet

scalar federation__Scope

scalar federation__Policy

scalar federation__ContextFieldValue

type _Service {
  sdl: String
}

scalar _Any

union _Entity = Book | Car | Furniture | Review | User | Van''',
    )


def _print(sdl: String) raises -> String:
    """Print a schema that is not checked, as `buildASTSchema` with
    `assumeValid` and `assumeValidSDL` gives it."""
    var options = BuildOptions()
    options.assume_valid_sdl = True
    return print_schema_with_directives(build_schema(sdl, options))


def test_types_with_no_elements_and_no_root_type() raises:
    assert_equal(
        _print("type T { a: Int }\nenum E\ninterface I"),
        "type T {\n  a: Int\n}\n\nenum E\n\ninterface I",
    )


def test_schema_with_directives_and_no_root_type() raises:
    assert_equal(
        _print(
            "directive @d repeatable on SCHEMA\nextend schema @d\ntype T {"
            " a: Int }"
        ),
        (
            "extend schema @d\n\ndirective @d repeatable on SCHEMA\n\ntype"
            " T {\n  a: Int\n}"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
