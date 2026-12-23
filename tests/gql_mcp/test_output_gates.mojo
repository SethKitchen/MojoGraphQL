# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The required fields of an output schema when `@include` and `@skip` can
leave a field out.

From the upstream tests in `src/operations/schema_walker/output.rs`. The
upstream tests check values with the `jsonschema` crate; these tests check
the `required` keywords.
"""

from gql_language.ast import Role
from gql_language.parser import parse
from gql_mcp.custom_scalar_map import CustomScalarMap
from gql_mcp.json_tree import JsonTree
from gql_mcp.output_schema import selection_set_to_schema
from gql_schema.build import build_schema
from std.testing import TestSuite, assert_equal

comptime _SCHEMA = (
    "type Query { user: User }"
    + " type User { id: ID! staffNumber: String! manager: User! }"
)


def _user(selection: String) raises -> String:
    """The schema of `user` in the result of a query."""
    var schema = build_schema(_SCHEMA)
    var document = parse(
        "query GetUser($flag: Boolean!) { "
        + selection
        + " } fragment Staff on User { staffNumber }"
    )
    var operation = document.definitions()[0]
    var tree = JsonTree()
    var root = selection_set_to_schema(
        tree,
        schema,
        document,
        document.child(operation, Role.SELECTION_SET),
        schema.root_type(document.operation(operation).value),
        CustomScalarMap(),
    )
    var data = tree.find(tree.find(root, "properties"), "data")
    return tree.to_string(tree.find(tree.find(data, "properties"), "user"))


def _required(selection: String) raises -> String:
    """The `required` keyword of a user with `id` and a selection."""
    var text = _user("user { id " + selection + " }")
    var at = text.find('"required":').or_else(0)
    var end = text.find("]", at).or_else(0) + 1
    return String(text[byte=at:end])


comptime _ID_ONLY = '"required":["id"]'
comptime _BOTH = '"required":["id","staffNumber"]'


def test_conditionally_selected_non_null_fields_are_not_required() raises:
    assert_equal(_required("staffNumber @include(if: $flag)"), _ID_ONLY)
    assert_equal(_required("staffNumber @skip(if: $flag)"), _ID_ONLY)
    assert_equal(_required("... @include(if: $flag) { staffNumber }"), _ID_ONLY)
    assert_equal(_required("...Staff @skip(if: $flag)"), _ID_ONLY)
    assert_equal(_required("...Staff"), _BOTH)
    assert_equal(
        _required("staffNumber @include(if: $flag) staffNumber"), _BOTH
    )


def test_literal_conditions() raises:
    assert_equal(_required("staffNumber @include(if: true)"), _BOTH)
    assert_equal(_required("staffNumber @skip(if: false)"), _BOTH)
    assert_equal(_required("staffNumber @include(if: false)"), _ID_ONLY)
    assert_equal(_required("staffNumber @skip(if: true)"), _ID_ONLY)


def test_other_directives_and_arguments() raises:
    assert_equal(_required("staffNumber @other(if: false)"), _BOTH)
    assert_equal(_required("staffNumber @include"), _ID_ONLY)
    assert_equal(_required("staffNumber @skip(a: 1, if: false)"), _BOTH)


comptime _GATED = "@include(if: $flag)"


def test_gated_duplicate_selections_do_not_require_nested_fields() raises:
    # gated_duplicate_omits_nested, ungated_occurrence_keeps_its_requirements
    assert_equal(
        _user("user { id } user " + _GATED + " { staffNumber }"),
        (
            '{"allOf":[{"anyOf":[{"type":"object","properties":{"id":{"'
            'oneOf":[{"type":"string"},{"type":"integer"}]}},"required"'
            ':["id"]},{"type":"null"}]},{"anyOf":[{"type":"object","pro'
            'perties":{"staffNumber":{"type":"string"}}},{"type":"null"'
            "}]}]}"
        ),
    )
    # gated_duplicate_omits_deeply_nested
    assert_equal(
        _user(
            "user { id manager { id } } user "
            + _GATED
            + " { manager { staffNumber } }"
        ),
        (
            '{"allOf":[{"anyOf":[{"type":"object","properties":{"id":{"'
            'oneOf":[{"type":"string"},{"type":"integer"}]},"manager":{'
            '"type":"object","properties":{"id":{"oneOf":[{"type":"stri'
            'ng"},{"type":"integer"}]}},"required":["id"]}},"required":'
            '["id","manager"]},{"type":"null"}]},{"anyOf":[{"type":"obj'
            'ect","properties":{"manager":{"type":"object","properties"'
            ':{"staffNumber":{"type":"string"}}}}},{"type":"null"}]}]}'
        ),
    )
    # single_gated_occurrence_keeps_nested
    assert_equal(
        _user("user " + _GATED + " { id staffNumber }"),
        (
            '{"anyOf":[{"type":"object","properties":{"id":{"oneOf":[{"'
            'type":"string"},{"type":"integer"}]},"staffNumber":{"type"'
            ':"string"}},"required":["id","staffNumber"]},{"type":"null'
            '"}]}'
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
