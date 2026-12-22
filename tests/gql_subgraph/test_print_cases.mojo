# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `print_schema_with_directives`: each kind of definition, value and
directive.

`@apollo/subgraph` 2.17.1 and `@graphql-tools/utils` 12.1.0 ship no tests.
The expected text comes from `printSubgraphSchema` and `_service.sdl` of
`@apollo/subgraph` 2.17.1 itself, run in Node.js with the same SDL.
"""

from std.testing import TestSuite, assert_equal
from _helpers import assert_service_sdl, subgraph, type_sdl
from gql_subgraph.print_subgraph_schema import print_subgraph_schema


def test_a_directive_on_each_definition() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                '''directive @d(a: J, b: [E], c: In, d: ID, e: Float, f: Boolean, g: [Int!], h: Int) repeatable on SCHEMA | OBJECT | FIELD_DEFINITION | ARGUMENT_DEFINITION | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | UNION | SCALAR | INTERFACE
"""
A
 B
"""
schema @d(a: {x: [1, "s", null, true, false, 1.5, ENUM]}) { query: Query }
extend schema @d(b: A)
"  " scalar J @specifiedBy(url: "u") @d(d: "12", g: 1) @deprecated2
directive @deprecated2 on SCALAR
enum E @d(b: [A, B]) { A @d(e: 5) @deprecated @d(f: true) B }
input In @oneOf @d(c: {b: "x", a: [1]}) { a: [Int] @d(d: "x1") b: String }
input In2 { c: J = {a: 1, b: [2]} e: E = A }
interface I @d(g: [1, 2], h: null) { a(x: Int @d, y: J = "a\\nb"): Int @d }
type Query implements I @d { a(x: Int, """
multi
 line
""" y: J): Int } union Un @d = Query'''
            )
        ),
        '''"""
A
 B
"""
schema @d(a: {x: [1, "s", null, true, false, 1.5, "ENUM"]}) @d(b: A) {
  query: Query
}

directive @d(a: J, b: [E], c: In, d: ID, e: Float, f: Boolean, g: [Int!], h: Int) repeatable on SCHEMA | OBJECT | FIELD_DEFINITION | ARGUMENT_DEFINITION | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION | UNION | SCALAR | INTERFACE

directive @deprecated2 on SCALAR

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

scalar J @specifiedBy(url: "u") @d(d: 12, g: 1) @deprecated2

enum E @d(b: [A, B]) {
  A @d(e: 5) @d(f: true) @deprecated
  B
}

input In @d(c: {a: [1], b: "x"}) @oneOf {
  a: [Int] @d(d: "x1")
  b: String
}

input In2 {
  c: J = {a: 1, b: [2]}
  e: E = A
}

interface I @d(g: [1, 2], h: null) {
  a(x: Int @d, y: J = "a\\nb"): Int @d
}

type Query implements I @d {
  a(
    x: Int
    """
    multi
     line
    """
    y: J
  ): Int
  _service: _Service!
}

union Un @d = Query

scalar _FieldSet

type _Service {
  sdl: String
}''',
    )


def test_values_and_descriptions() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """"q" type Query { "f" a(x: Int = 1, "d" y: [String!] = ["a"]): Int @deprecated b(x: Int, y: In = {a: 1, b: A}): String @deprecated(reason: "no") } input In { a: Int = 5 b: E = A c: Float = 5 d: ID = "7" } enum E { "va" A B @deprecated }
type User @key(fields: "id") @key(fields: "email name") { id: ID! email: String name: String }
interface I { a: Int } type X implements I @extends { a: Int } union U = X | User scalar Date @specifiedBy(url: "http://x")"""
            )
        ),
        '''schema {
  query: Query
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

"""q"""
type Query {
  """f"""
  a(
    x: Int = 1
    """d"""
    y: [String!] = ["a"]
  ): Int @deprecated
  b(x: Int, y: In = {a: 1, b: A, c: 5, d: 7}): String @deprecated(reason: "no")
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

input In {
  a: Int = 5
  b: E = A
  c: Float = 5
  d: ID = 7
}

enum E {
  """va"""
  A
  B @deprecated
}

type User @key(fields: "id") @key(fields: "email name") {
  id: ID!
  email: String
  name: String
}

interface I {
  a: Int
}

type X implements I @extends {
  a: Int
}

union U = X | User

scalar Date @specifiedBy(url: "http://x")

scalar _FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = User''',
    )


def test_repeated_directives() raises:
    # The same application prints once.
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """type T @tag(name: "a") @key(fields: "id") @tag(name: "a") @tag(name: "b") { id: ID! }"""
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

type T @tag(name: "a") @tag(name: "b") @key(fields: "id") {
  id: ID!
}

scalar _FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = T

type Query {
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}""",
    )


def test_extensions_without_a_definition() raises:
    assert_service_sdl(
        subgraph(
            """extend type Query { a: Int } extend type User @key(fields: "id") { id: ID! @external } extend enum E { A } extend scalar S @tag(name: "x") extend input In { a: Int } extend union U = User extend interface I { a: Int }
extend type User { b: Int @requires(fields: "id") }
directive @tag(name: String!) repeatable on SCALAR
directive @mine on OBJECT"""
        ),
        """extend type Query {
  a: Int
}

extend type User @key(fields: "id") {
  id: ID! @external
}

extend enum E {
  A
}

extend scalar S @tag(name: "x")

extend input In {
  a: Int
}

extend union U = User

extend interface I {
  a: Int
}

extend type User {
  b: Int @requires(fields: "id")
}

directive @mine on OBJECT

type Query

type User

enum E

scalar S

input In

union U

interface I""",
    )
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend type Query { a: Int } extend type User @key(fields: "id") { id: ID! @external } extend enum E { A }"""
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

type Query {
  a: Int
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

type User @key(fields: "id") {
  id: ID! @external
}

enum E {
  A
}

scalar _FieldSet

type _Service {
  sdl: String
}

scalar _Any

union _Entity = User""",
    )


def test_extensions_before_their_definitions() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """directive @custom on SCALAR | INTERFACE | UNION | ENUM | INPUT_OBJECT
extend scalar X @custom
scalar X
extend interface I @custom
interface I { a: Int }
extend union U @custom
union U = Query
extend enum E @custom
enum E { A }
extend input In @custom
input In { a: Int }
type Query { a: Int x: X i: I u: U e: E f(in: In): Int }"""
            )
        ),
        """schema {
  query: Query
}

directive @custom on SCALAR | INTERFACE | UNION | ENUM | INPUT_OBJECT

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

scalar X @custom

interface I @custom {
  a: Int
}

union U @custom = Query

enum E @custom {
  A
}

input In @custom {
  a: Int
}

type Query {
  a: Int
  x: X
  i: I
  u: U
  e: E
  f(in: In): Int
  _service: _Service!
}

scalar _FieldSet

type _Service {
  sdl: String
}""",
    )


def test_definitions_of_the_graphql_directives() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """directive @skip(if: Boolean!) on FIELD | FRAGMENT_SPREAD | INLINE_FRAGMENT
directive @specifiedBy(url: String!) on SCALAR
directive @oneOf on INPUT_OBJECT
directive @deprecated(reason: String = "No longer supported") on FIELD_DEFINITION | ENUM_VALUE | ARGUMENT_DEFINITION | INPUT_FIELD_DEFINITION
type Query { a: Int @deprecated }"""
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

type Query {
  a: Int @deprecated
  _service: _Service!
}

scalar _FieldSet

type _Service {
  sdl: String
}""",
    )


def test_root_types() raises:
    # A subgraph with no operation type but another root type gets a query
    # root.
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """schema @link(url: "https://specs.apollo.dev/federation/v2.3", import: ["@key"], for: EXECUTION) { query: Q subscription: S }
type Q { x: Int } type S { x: Int }"""
            )
        ),
        '''schema @link(url: "https://specs.apollo.dev/federation/v2.3", import: ["@key"], for: EXECUTION) {
  query: Q
  subscription: S
}

directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA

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

type Q {
  x: Int
  _service: _Service!
}

type S {
  x: Int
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
}''',
    )
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """extend schema { mutation: M } type Query { a: Int } type M { b: Int }"""
            )
        ),
        """schema {
  query: Query
  mutation: M
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

type Query {
  a: Int
  _service: _Service!
}

type M {
  b: Int
}

scalar _FieldSet

type _Service {
  sdl: String
}""",
    )


def test_the_order_of_the_entities() raises:
    # JavaScript sorts the names by code unit. An object that implements an
    # interface with a `@key` is an entity.
    assert_service_sdl(
        subgraph(
            """type Query { a: Int } type b1 @key(fields: "id") { id: ID } type B1 @key(fields: "id") { id: ID } type _b @key(fields: "id") { id: ID } type B0 @key(fields: "id") { id: ID } extend type b1 @key(fields: "id") { x: Int }"""
        ),
        """type Query {
  a: Int
}

type b1 @key(fields: "id") {
  id: ID
}

type B1 @key(fields: "id") {
  id: ID
}

type _b @key(fields: "id") {
  id: ID
}

type B0 @key(fields: "id") {
  id: ID
}

extend type b1 @key(fields: "id") {
  x: Int
}""",
    )
    assert_equal(
        type_sdl(
            subgraph(
                """extend schema @link(url: "https://specs.apollo.dev/federation/v2.3", import: ["@key"])
type Query { x: Int } interface K @key(fields: "id") { id: ID! } type T implements K { id: ID! } type B implements Z & K { id: ID! } interface Z { id: ID! } type a @key(fields: "id") { id: ID! }
type C implements Z { id: ID! } extend interface K2 @key(fields: "id") { id: ID! } type _K implements K2 { id: ID! }"""
            ),
            "_Entity",
        ),
        """union _Entity = B | T | _K | a""",
    )


def test_the_router_types_of_the_user() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """type _Service { sdl: String } scalar _Any union _Entity = T type T @key(fields: "id") { id: ID! } type Query { x: Int } extend type _Service { y: Int }"""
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

type _Service {
  sdl: String
  y: Int
}

scalar _Any

union _Entity = T

type T @key(fields: "id") {
  id: ID!
}

type Query {
  x: Int
  _entities(representations: [_Any!]!): [_Entity]!
  _service: _Service!
}

scalar _FieldSet""",
    )
    assert_service_sdl(
        subgraph(
            """type _Service { sdl: String } scalar _Any union _Entity = T type T @key(fields: "id") { id: ID! } type Query { x: Int } extend type _Service { y: Int }"""
        ),
        """type T @key(fields: "id") {
  id: ID!
}

type Query {
  x: Int
}""",
    )


def test_the_federation_1_definitions_of_the_user() raises:
    assert_service_sdl(
        subgraph(
            """scalar _FieldSet directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE
type T @key(fields: "id") { id: ID! }"""
        ),
        """type T @key(fields: "id") {
  id: ID!
}""",
    )


def test_descriptions_that_a_block_string_cannot_hold() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """"\\nschema description"
schema { query: Q }
"\\ndirective description"
directive @d("\\narg" a: Int) on FIELD_DEFINITION
"\\nenum"
enum E { "\\nvalue" A }
type Q { "\\nfield" a: E @d }"""
            )
        ),
        '''"""

schema description
"""
schema {
  query: Q
}

"""

directive description
"""
directive @d(
  """
  
  arg
  """
  a: Int
) on FIELD_DEFINITION

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

"""

enum
"""
enum E {
  """
  
  value
  """
  A
}

type Q {
  """
  
  field
  """
  a: E @d
  _service: _Service!
}

scalar _FieldSet

type _Service {
  sdl: String
}''',
    )


def test_executable_definitions() raises:
    # Upstream keeps them in the SDL.
    assert_service_sdl(
        subgraph("""type Query { a: Int } query { a }"""),
        """type Query {
  a: Int
}

{
  a
}""",
    )


def test_a_description_with_a_control_character() raises:
    assert_equal(
        print_subgraph_schema(
            subgraph(
                """"a\\u0001b"
type Query { a("a\\u0001b" x: Int): Int }"""
            )
        ),
        '''schema {
  query: Query
}

directive @key(fields: _FieldSet!) repeatable on OBJECT | INTERFACE

directive @requires(fields: _FieldSet!) on FIELD_DEFINITION

directive @provides(fields: _FieldSet!) on FIELD_DEFINITION

directive @external on FIELD_DEFINITION

directive @extends on OBJECT | INTERFACE

directive @tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION

"""a\x01b"""
type Query {
  a(
    """a\x01b"""
    x: Int
  ): Int
  _service: _Service!
}

scalar _FieldSet

type _Service {
  sdl: String
}''',
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
