# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `gql_forge.schema_view`."""

from gql_forge.schema_view import (
    root_type_name,
    schema_index_from_sdl,
    schema_index_json,
    type_ref_text,
    user_type_names,
    write_type_names,
    write_user_types,
)
from gql_json.writer import JsonWriter
from gql_schema.build import build_schema
from gql_schema.definition import NO_TYPE, TypeRef
from std.testing import TestSuite, assert_equal, assert_true


comptime SDL = """type Query {
  product(id: ID!): Product
}

type Product implements Node {
  id: ID!
  tags: [String!]!
}

interface Node {
  id: ID!
}

union Search = Product

enum Status {
  HOT
}

input Filter {
  q: String
}
"""


def test_type_ref_and_roots() raises:
    var schema = build_schema(SDL)
    var product = schema.type_named("Product")
    assert_equal(type_ref_text(schema, TypeRef.of(product)), "Product")
    var unknown = TypeRef.of(-3)
    assert_equal(type_ref_text(schema, unknown), "Unknown")
    assert_equal(root_type_name(schema, schema.query_type), "Query")
    assert_equal(root_type_name(schema, NO_TYPE), "")
    assert_equal(root_type_name(schema, Int32(-2)), "")
    assert_equal(root_type_name(schema, Int32(9999)), "")
    var json = schema_index_from_sdl(SDL)
    assert_true("[String!]!" in json)


def test_schema_index() raises:
    var json = schema_index_from_sdl(SDL)
    assert_true('"queryType":"Query"' in json)
    assert_true('"name":"Product"' in json)
    assert_true('"kind":"INTERFACE"' in json)
    assert_true('"kind":"UNION"' in json)
    assert_true('"kind":"ENUM"' in json)
    assert_true('"kind":"INPUT_OBJECT"' in json)
    assert_true("HOT" in json)
    var names = user_type_names(build_schema(SDL))
    assert_true(len(names) >= 5)
    _ = schema_index_json(build_schema("type Query { a: String }"))
    var schema = build_schema(SDL)
    schema.type_map.append(Int32(-1))
    schema.type_map.append(Int32(9999))
    _ = user_type_names(schema)
    var types_writer = JsonWriter()
    write_user_types(types_writer, schema)
    _ = types_writer^.take_string()
    schema.type_lists.append(Int32(-1))
    schema.type_lists.append(Int32(9999))
    var writer = JsonWriter()
    write_type_names(writer, schema, len(schema.type_lists) - 2, 2)
    assert_true(writer^.take_string().find("Unknown").or_else(-1) >= 0)
    _ = schema_index_json(
        build_schema(
            "type Query { a: String }\ntype Mutation { b: String }\n"
            + "type Subscription { c: String }\n"
        )
    )


def test_types_that_are_not_user_types() raises:
    var schema = build_schema(SDL)
    assert_equal(
        type_ref_text(schema, TypeRef.of(len(schema.types))), "Unknown"
    )
    var count = len(user_type_names(schema))
    # An introspection name that is not marked as built in.
    var hidden = schema.types[schema.type_named("Product")].copy()
    hidden.name = String("__Directive")
    schema.types.append(hidden^)
    schema.type_map.append(Int32(len(schema.types) - 1))
    assert_equal(len(user_type_names(schema)), count)
    var writer = JsonWriter()
    write_user_types(writer, schema)
    assert_true("__Directive" not in writer^.take_string())
    schema.type_map.clear()
    assert_equal(len(user_type_names(schema)), 0)
    var empty = JsonWriter()
    write_user_types(empty, schema)
    assert_equal(empty^.take_string(), "[]")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
