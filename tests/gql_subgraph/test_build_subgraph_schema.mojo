# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `build_subgraph_schema`.

The cases are those of `@apollo/subgraph` 2.14.4
`src/__tests__/buildSubgraphSchema.test.ts` about the schema and `_service`.
`@apollo/subgraph` 2.17.1 ships no tests. The expected SDL comes from
`@apollo/subgraph` 2.17.1 itself, run in Node.js with the same SDL. The
`_entities` cases are in `test_entities.mojo`, and the versions are in
`test_federation_versions.mojo`.
"""

from std.testing import TestSuite, assert_equal
from _helpers import assert_service_sdl, run, sdl_document, subgraph, type_sdl
from gql_execution.execute import ResolveInfo
from gql_execution.value import Values
from gql_language.ast import Document
from gql_schema.definition import NO_TYPE
from gql_subgraph.build_subgraph_schema import (
    SchemaModule,
    SubgraphResolvers,
    build_subgraph_schema,
)


def test_marks_a_type_with_a_key_field_as_an_entity() raises:
    var schema = subgraph(
        'type Product @key(fields: "upc") { upc: String! name: String price:'
        " Int }"
    )
    assert_equal(
        type_sdl(schema, "Product"),
        "type Product {\n  upc: String!\n  name: String\n  price: Int\n}",
    )
    assert_equal(type_sdl(schema, "_Entity"), "union _Entity = Product")


def test_marks_a_type_with_multiple_key_fields_as_an_entity() raises:
    var schema = subgraph(
        'type Product @key(fields: "upc") @key(fields: "sku") { upc: String!'
        " sku: String! name: String price: Int }"
    )
    assert_equal(
        type_sdl(schema, "Product"),
        (
            "type Product {\n  upc: String!\n  sku: String!\n  name: String\n"
            "  price: Int\n}"
        ),
    )
    assert_equal(type_sdl(schema, "_Entity"), "union _Entity = Product")


def test_does_not_mark_a_type_without_a_key_field_as_an_entity() raises:
    var schema = subgraph("type Money { amount: Int! currencyCode: String! }")
    assert_equal(
        type_sdl(schema, "Money"),
        "type Money {\n  amount: Int!\n  currencyCode: String!\n}",
    )
    assert_equal(schema.schema.type_named("_Entity"), NO_TYPE)


def test_adds_entities_to_a_query_root_with_the_default_name() raises:
    var schema = subgraph(
        'type Query { rootField: String } type Product @key(fields: "upc") {'
        " upc: ID! }"
    )
    assert_equal(
        type_sdl(schema, "Query"),
        (
            "type Query {\n  rootField: String\n  _entities(representations:"
            " [_Any!]!): [_Entity]!\n  _service: _Service!\n}"
        ),
    )


def test_adds_entities_to_a_query_root_with_another_name() raises:
    var schema = subgraph(
        "schema { query: QueryRoot } type QueryRoot { rootField: String } type"
        ' Product @key(fields: "upc") { upc: ID! }'
    )
    assert_equal(
        type_sdl(schema, "QueryRoot"),
        (
            "type QueryRoot {\n  rootField: String\n "
            " _entities(representations: [_Any!]!): [_Entity]!\n  _service:"
            " _Service!\n}"
        ),
    )


def test_does_not_add_entities_when_no_query_root_type_is_defined() raises:
    var schema = build_subgraph_schema(Document())
    assert_equal(
        type_sdl(schema, "Query"), "type Query {\n  _service: _Service!\n}"
    )


def test_does_not_add_entities_when_no_types_with_keys_are_found() raises:
    var schema = subgraph("type Query { rootField: String }")
    assert_equal(
        type_sdl(schema, "Query"),
        "type Query {\n  rootField: String\n  _service: _Service!\n}",
    )


def test_does_not_add_entities_when_only_an_interface_has_keys() raises:
    var schema = subgraph(
        'type Query { rootField: String } interface Product @key(fields: "upc")'
        " { upc: ID! }"
    )
    assert_equal(
        type_sdl(schema, "Query"),
        "type Query {\n  rootField: String\n  _service: _Service!\n}",
    )


def test_preserves_description_text_in_generated_sdl() raises:
    assert_service_sdl(
        subgraph(
            '''"Description text on 'SchemaDefinition' nodes supported as per the October 2021 Edition of the spec."
schema {
  query: Query
}

"A user. This user is very complicated and requires so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so much description text"
type User @key(fields: "id") {
  """
  The unique ID of the user.
  """
  id: ID!
  "The user's name."
  name: String
  username: String
  foo(
    "Description 1"
    arg1: String
    "Description 2"
    arg2: String
    "Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3"
    arg3: String
  ): String
}

extend type Query {
  _dummyField: Boolean
}'''
        ),
        '''"Description text on 'SchemaDefinition' nodes supported as per the October 2021 Edition of the spec."
schema {
  query: Query
}

"A user. This user is very complicated and requires so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so so much description text"
type User @key(fields: "id") {
  """The unique ID of the user."""
  id: ID!
  "The user's name."
  name: String
  username: String
  foo(
    "Description 1"
    arg1: String
    "Description 2"
    arg2: String
    "Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3 Description 3"
    arg3: String
  ): String
}

extend type Query {
  _dummyField: Boolean
}

type Query''',
    )


def test_keeps_extension_types_when_owner_type_is_not_present() raises:
    assert_service_sdl(
        subgraph(
            """type Review { id: ID } extend type Review { title: String } extend type Product @key(fields: "upc") { upc: String @external reviews: [Review] }"""
        ),
        """type Review {
  id: ID
}

extend type Review {
  title: String
}

extend type Product @key(fields: "upc") {
  upc: String @external
  reviews: [Review]
}

type Product""",
    )


def test_keeps_extension_interface_when_owner_interface_is_not_present() raises:
    assert_service_sdl(
        subgraph(
            """type Review { id: ID } extend type Review { title: String } interface Node @key(fields: "id") { id: ID! } extend interface Product @key(fields: "upc") { upc: String @external reviews: [Review] }"""
        ),
        """type Review {
  id: ID
}

extend type Review {
  title: String
}

interface Node @key(fields: "id") {
  id: ID!
}

extend interface Product @key(fields: "upc") {
  upc: String @external
  reviews: [Review]
}

interface Product""",
    )


def test_returns_valid_sdl_for_multiple_key_directives() raises:
    assert_service_sdl(
        subgraph(
            """type Product @key(fields: "upc") @key(fields: "name") { upc: String! name: String price: Int }"""
        ),
        """type Product @key(fields: "upc") @key(fields: "name") {
  upc: String!
  name: String
  price: Int
}""",
    )


def test_supports_all_federation_directives() raises:
    assert_service_sdl(
        subgraph(
            """type Review @key(fields: "id") { id: ID! body: String author: User @provides(fields: "email") product: Product @provides(fields: "upc") } extend type User @key(fields: "email") { email: String @external reviews: [Review] } extend type Product @key(fields: "upc") { upc: String @external reviews: [Review] }"""
        ),
        """type Review @key(fields: "id") {
  id: ID!
  body: String
  author: User @provides(fields: "email")
  product: Product @provides(fields: "upc")
}

extend type User @key(fields: "email") {
  email: String @external
  reviews: [Review]
}

extend type Product @key(fields: "upc") {
  upc: String @external
  reviews: [Review]
}

type User

type Product""",
    )


def test_keeps_custom_directives() raises:
    assert_service_sdl(
        subgraph(
            """directive @custom on FIELD extend type User @key(fields: "email") { email: String @external }"""
        ),
        """directive @custom on FIELD

extend type User @key(fields: "email") {
  email: String @external
}

type User""",
    )


# --- modules -------------------------------------------------------------

comptime MODULE_FIRST = """type Query {
  product: Product
}
type Product @key(fields: "upc") {
  upc: String!
  name: String
}"""

comptime MODULE_SECOND = "extend type Product { price: Int }"


def _product(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    return values.add_object()


def _upc(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    return values.add_string("1234")


def _price(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    return values.add_number(10)


def _documents() raises -> List[Document]:
    var documents = List[Document]()
    documents.append(sdl_document(MODULE_FIRST))
    documents.append(sdl_document(MODULE_SECOND))
    return documents^


def test_modules_with_resolvers() raises:
    var first = SubgraphResolvers()
    first.field("Query", "product", _product)
    first.field("Product", "upc", _price)
    var second = SubgraphResolvers()
    second.field("Product", "upc", _upc)
    second.field("Product", "price", _price)
    var modules = List[SchemaModule]()
    modules.append(SchemaModule(sdl_document(MODULE_FIRST), first^))
    modules.append(SchemaModule(sdl_document(MODULE_SECOND), second^))
    var schema = build_subgraph_schema(modules^)
    assert_equal(type_sdl(schema, "_Entity"), "union _Entity = Product")
    # The resolver of the later module wins.
    assert_equal(
        run(schema, "{ product { price upc } }"),
        '{"data":{"product":{"price":10,"upc":"1234"}}}',
    )


def test_an_array_of_documents() raises:
    var schema = build_subgraph_schema(_documents())
    assert_equal(
        type_sdl(schema, "Product"),
        "type Product {\n  upc: String!\n  name: String\n  price: Int\n}",
    )
    assert_equal(type_sdl(schema, "_Entity"), "union _Entity = Product")


def test_defines_the_resolve_type_resolver_on_the_entity_union() raises:
    var schema = build_subgraph_schema(_documents())
    ref resolvers = schema.resolvers.resolvers
    assert_equal(resolvers.type_names[len(resolvers.type_names) - 1], "_Entity")


def test_an_empty_array_of_documents() raises:
    var schema = build_subgraph_schema(List[Document]())
    assert_equal(
        type_sdl(schema, "Query"), "type Query {\n  _service: _Service!\n}"
    )
    assert_service_sdl(schema, "")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
