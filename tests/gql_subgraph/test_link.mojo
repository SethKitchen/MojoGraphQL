# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `gql_subgraph.link`: which `@link` counts, and the names that
the imports give.

`@apollo/subgraph` 2.17.1 ships no tests. The expected SDL comes from
`@apollo/subgraph` 2.17.1 itself, run in Node.js with the same SDL.
"""

from std.testing import TestSuite, assert_equal
from _helpers import assert_service_sdl, subgraph
from gql_subgraph.link import LinkImports
from gql_subgraph.print_subgraph_schema import print_subgraph_schema


def test_imports_with_and_without_an_alias() raises:
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", {name: "@shareable", as: "@share"}, "FieldSet"])
type Query { a: T } type T @key(fields: "id") @share { id: ID! @federation__tag(name: "x") }"""
        ),
        '''extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", {name: "@shareable", as: "@share"}, "FieldSet"])

type Query {
  a: T
}

type T @key(fields: "id") @share {
  id: ID! @federation__tag(name: "x")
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

scalar FieldSet

directive @key(fields: FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @federation__requires(fields: FieldSet!) on FIELD_DEFINITION

directive @federation__provides(fields: FieldSet!) on FIELD_DEFINITION

directive @federation__external on OBJECT | FIELD_DEFINITION

directive @federation__extends on OBJECT | INTERFACE

directive @federation__inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @share on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!) on FIELD_DEFINITION

directive @federation__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type _Service {
  sdl: String
}

scalar _Any

union _Entity = T

extend type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}''',
    )


def test_the_last_import_of_a_name_wins() raises:
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", {name: "@key", as: "@k1"}, {name: "@key"}, {name: "@key", as: "@k2"}])
type T @k2(fields: "id") { id: ID! }"""
        ),
        '''extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key", {name: "@key", as: "@k1"}, {name: "@key"}, {name: "@key", as: "@k2"}])

type T @k2(fields: "id") {
  id: ID!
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

directive @k2(fields: federation__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @federation__requires(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__provides(fields: federation__FieldSet!) on FIELD_DEFINITION

directive @federation__external on OBJECT | FIELD_DEFINITION

directive @federation__extends on OBJECT | INTERFACE

directive @federation__inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @federation__shareable on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!) on FIELD_DEFINITION

directive @federation__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type _Service {
  sdl: String
}

scalar _Any

union _Entity = T

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}''',
    )


def test_an_empty_alias_is_no_alias() raises:
    # A directive name loses its first character, which is `@` in a correct
    # alias.
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{name: "@key", as: "ékey"}, {name: "@tag", as: ""}])
type Query { a: T } type T @key(fields: "id") { id: ID! @federation__tag(name: "a") }"""
        ),
        '''extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{name: "@key", as: "ékey"}, {name: "@tag", as: ""}])

type Query {
  a: T
}

type T @key(fields: "id") {
  id: ID! @federation__tag(name: "a")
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

directive @federation__shareable repeatable on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!) on FIELD_DEFINITION

directive @federation__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | SCHEMA

directive @federation__composeDirective(name: String) repeatable on SCHEMA

directive @federation__interfaceObject on OBJECT

scalar federation__Scope

directive @federation__authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__requiresScopes(scopes: [[federation__Scope!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

type _Service {
  sdl: String
}

scalar _Any

union _Entity = T

extend type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}''',
    )


def test_a_namespace() raises:
    assert_service_sdl(
        subgraph(
            '''schema @link(url: "https://specs.apollo.dev/link/v1.0", import: ["Purpose", {name: "Import", as: "Imp"}, {name: "@link", as: "@foo"}]) @link(url: "https://specs.apollo.dev/federation/v2.15", as: "fed", import: ["@key", "@key"]) { mutation: M }
type M { x: Int } type T @key(fields: """id""", resolvable: false) @key(resolvable: false, fields: "id") @fed__requiresScopes(scopes: [["a","b"],["c"]]) { id: ID! @fed__cost(weight: 5) }'''
        ),
        '''schema @link(url: "https://specs.apollo.dev/link/v1.0", import: ["Purpose", {name: "Import", as: "Imp"}, {name: "@link", as: "@foo"}]) @link(url: "https://specs.apollo.dev/federation/v2.15", as: "fed", import: ["@key", "@key"]) {
  mutation: M
}

type M {
  x: Int
}

type T @key(fields: """id""", resolvable: false) @key(resolvable: false, fields: "id") @fed__requiresScopes(scopes: [["a", "b"], ["c"]]) {
  id: ID! @fed__cost(weight: 5)
}

directive @link(url: String, as: String, for: Purpose, import: [Imp]) repeatable on SCHEMA

scalar Imp

enum Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY
  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}

scalar fed__FieldSet

directive @key(fields: fed__FieldSet!, resolvable: Boolean = true) repeatable on OBJECT | INTERFACE

directive @fed__requires(fields: fed__FieldSet!) on FIELD_DEFINITION

directive @fed__provides(fields: fed__FieldSet!) on FIELD_DEFINITION

directive @fed__external on OBJECT | FIELD_DEFINITION

directive @fed__extends on OBJECT | INTERFACE

directive @fed__inaccessible on FIELD_DEFINITION | OBJECT | INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @fed__shareable repeatable on OBJECT | FIELD_DEFINITION

directive @fed__override(from: String!, label: String) on FIELD_DEFINITION

directive @fed__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | SCHEMA

directive @fed__composeDirective(name: String) repeatable on SCHEMA

directive @fed__interfaceObject on OBJECT

scalar fed__Scope

directive @fed__authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @fed__requiresScopes(scopes: [[fed__Scope!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

scalar fed__Policy

directive @fed__policy(policies: [[fed__Policy!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

scalar fed__ContextFieldValue

directive @fed__context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @fed__fromContext(field: fed__ContextFieldValue) on ARGUMENT_DEFINITION

directive @fed__cost(weight: Int!) on ARGUMENT_DEFINITION | ENUM | FIELD_DEFINITION | INPUT_FIELD_DEFINITION | OBJECT | SCALAR

directive @fed__listSize(assumedSize: Int, slicingArguments: [String!], sizedFields: [String!], requireOneSlicingArgument: Boolean = true) on FIELD_DEFINITION

directive @fed__cacheTag(format: String!) repeatable on OBJECT | FIELD_DEFINITION

type _Service {
  sdl: String
}

scalar _Any

union _Entity = T

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

extend schema {
  query: Query
}''',
    )


def test_urls_that_do_not_link_federation() raises:
    # Only the last segment can be the version.
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/federation/extra/v2.9")
type Query { a: Int }"""
        ),
        """extend schema @link(url: "https://specs.apollo.dev/federation/extra/v2.9")

type Query {
  a: Int
}""",
    )


def test_a_link_without_a_url() raises:
    # It links nothing.
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: 5) @link(as: "x")
type Query { a: Int }"""
        ),
        """extend schema @link(url: 5) @link(as: "x")

type Query {
  a: Int
}""",
    )


def test_a_link_to_the_link_specification_alone() raises:
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/link/v1.0") type Query { a: Int }"""
        ),
        """extend schema @link(url: "https://specs.apollo.dev/link/v1.0")

type Query {
  a: Int
}""",
    )


def test_the_definitions_of_the_user_replace_those_of_the_link() raises:
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key"])
directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA
scalar link__Import
enum link__Purpose { SECURITY EXECUTION }
type Query { a: Int }"""
        ),
        """extend schema @link(url: "https://specs.apollo.dev/link/v1.0") @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["@key"])

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

scalar link__Import

enum link__Purpose {
  SECURITY
  EXECUTION
}

type Query {
  a: Int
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

directive @federation__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type _Service {
  sdl: String
}

extend type Query {
  _service: _Service!
}""",
    )


def test_connectors_with_federation() raises:
    # The SDL of a subgraph with connectors has no router fields.
    assert_service_sdl(
        subgraph(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.12", import: ["@key"]) @link(url: "https://specs.apollo.dev/connect/v0.4", import: ["@connect", "@source"]) @source(name: "s", http: {baseURL: "http://x"})
type Query { t: T @connect(source: "s", http: {GET: "/a"}, selection: "id") } type T @key(fields: "id") { id: ID! }"""
        ),
        '''extend schema @link(url: "https://specs.apollo.dev/federation/v2.12", import: ["@key"]) @link(url: "https://specs.apollo.dev/connect/v0.4", import: ["@connect", "@source"]) @source(name: "s", http: {baseURL: "http://x"})

type Query {
  t: T @connect(source: "s", http: {GET: "/a"}, selection: "id")
}

type T @key(fields: "id") {
  id: ID!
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

directive @federation__shareable repeatable on OBJECT | FIELD_DEFINITION

directive @federation__override(from: String!, label: String) on FIELD_DEFINITION

directive @federation__tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | SCHEMA

directive @federation__composeDirective(name: String) repeatable on SCHEMA

directive @federation__interfaceObject on OBJECT

scalar federation__Scope

directive @federation__authenticated on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

directive @federation__requiresScopes(scopes: [[federation__Scope!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

scalar federation__Policy

directive @federation__policy(policies: [[federation__Policy!]!]!) on FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM

scalar federation__ContextFieldValue

directive @federation__context(name: String!) repeatable on INTERFACE | OBJECT | UNION

directive @federation__fromContext(field: federation__ContextFieldValue) on ARGUMENT_DEFINITION

directive @federation__cost(weight: Int!) on ARGUMENT_DEFINITION | ENUM | FIELD_DEFINITION | INPUT_FIELD_DEFINITION | OBJECT | SCALAR

directive @federation__listSize(assumedSize: Int, slicingArguments: [String!], sizedFields: [String!], requireOneSlicingArgument: Boolean = true) on FIELD_DEFINITION

directive @federation__cacheTag(format: String!) repeatable on OBJECT | FIELD_DEFINITION

directive @connect(source: String, id: String, http: connect__ConnectHTTP, batch: connect__ConnectBatch, errors: connect__ConnectorErrors, selection: connect__JSONSelection!, entity: Boolean = false, isSuccess: connect__JSONSelection) repeatable on FIELD_DEFINITION | OBJECT

directive @source(name: String!, http: connect__SourceHTTP!, errors: connect__ConnectorErrors, isSuccess: connect__JSONSelection) repeatable on SCHEMA

scalar connect__JSONSelection

scalar connect__URLTemplate

input connect__ConnectorErrors {
  message: connect__JSONSelection
  extensions: connect__JSONSelection
}

input connect__HTTPHeaderMapping {
  name: String!
  from: String
  value: String
}

input connect__ConnectBatch {
  maxSize: Int
}

input connect__SourceHTTP {
  baseURL: String!
  headers: [connect__HTTPHeaderMapping!]
  path: connect__JSONSelection
  queryParams: connect__JSONSelection
}

input connect__ConnectHTTP {
  GET: connect__URLTemplate
  POST: connect__URLTemplate
  PUT: connect__URLTemplate
  PATCH: connect__URLTemplate
  DELETE: connect__URLTemplate
  body: connect__JSONSelection
  headers: [connect__HTTPHeaderMapping!]
  path: connect__JSONSelection
  queryParams: connect__JSONSelection
}''',
    )


def test_connectors_with_a_namespace() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend schema @link(url: "https://specs.apollo.dev/connect/v0.1", as: "c")
type Query { t: Int @c(selection: "$") }"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/connect/v0.1", as: "c") {
  query: Query
}

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @c(source: String, id: String, http: c__ConnectHTTP, batch: c__ConnectBatch, errors: c__ConnectorErrors, selection: c__JSONSelection!, entity: Boolean = false, isSuccess: c__JSONSelection) repeatable on FIELD_DEFINITION | OBJECT

directive @c__source(name: String!, http: c__SourceHTTP!, errors: c__ConnectorErrors, isSuccess: c__JSONSelection) repeatable on SCHEMA

type Query {
  t: Int @c(selection: "$")
  _service: _Service!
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

scalar _FieldSet

scalar c__JSONSelection

scalar c__URLTemplate

input c__ConnectorErrors {
  message: c__JSONSelection
  extensions: c__JSONSelection
}

input c__HTTPHeaderMapping {
  name: String!
  from: String
  value: String
}

input c__ConnectBatch {
  maxSize: Int
}

input c__SourceHTTP {
  baseURL: String!
  headers: [c__HTTPHeaderMapping!]
  path: c__JSONSelection
  queryParams: c__JSONSelection
}

input c__ConnectHTTP {
  GET: c__URLTemplate
  POST: c__URLTemplate
  PUT: c__URLTemplate
  PATCH: c__URLTemplate
  DELETE: c__URLTemplate
  body: c__JSONSelection
  headers: [c__HTTPHeaderMapping!]
  path: c__JSONSelection
  queryParams: c__JSONSelection
}

type _Service {
  sdl: String
}''',
    )


def test_connectors_with_a_definition_of_the_user() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend schema @link(url: "https://specs.apollo.dev/connect/v0.2") @link(url: "https://other.dev/x/v1.0", import: ["@y"])
directive @connect(a: Int) on FIELD_DEFINITION
directive @y on FIELD_DEFINITION
type Query { t: Int @connect(a: 1) @y }"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/connect/v0.2") @link(url: "https://other.dev/x/v1.0", import: ["@y"]) {
  query: Query
}

directive @connect(a: Int) on FIELD_DEFINITION

directive @y on FIELD_DEFINITION

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

directive @connect__source(name: String!, http: connect__SourceHTTP!, errors: connect__ConnectorErrors, isSuccess: connect__JSONSelection) repeatable on SCHEMA

type Query {
  t: Int @connect(a: 1) @y
  _service: _Service!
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

scalar _FieldSet

scalar connect__JSONSelection

scalar connect__URLTemplate

input connect__ConnectorErrors {
  message: connect__JSONSelection
  extensions: connect__JSONSelection
}

input connect__HTTPHeaderMapping {
  name: String!
  from: String
  value: String
}

input connect__ConnectBatch {
  maxSize: Int
}

input connect__SourceHTTP {
  baseURL: String!
  headers: [connect__HTTPHeaderMapping!]
  path: connect__JSONSelection
  queryParams: connect__JSONSelection
}

input connect__ConnectHTTP {
  GET: connect__URLTemplate
  POST: connect__URLTemplate
  PUT: connect__URLTemplate
  PATCH: connect__URLTemplate
  DELETE: connect__URLTemplate
  body: connect__JSONSelection
  headers: [connect__HTTPHeaderMapping!]
  path: connect__JSONSelection
  queryParams: connect__JSONSelection
}

type _Service {
  sdl: String
}''',
    )


def test_the_directive_name_drops_the_first_character() raises:
    # Upstream `linkedDirectiveName` calls `slice(1)`.
    var imports = LinkImports()
    imports.set("@key", "@primary")
    imports.set("@tag", "\u00e9")
    assert_equal(imports.linked_directive_name("federation", "key"), "primary")
    assert_equal(imports.linked_directive_name("federation", "tag"), "")
    assert_equal(
        imports.linked_directive_name("federation", "requires"),
        "federation__requires",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
