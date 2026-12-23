# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The arguments that `Operation.variables` sends to the endpoint: a `null`
for a variable with a default value, and JSON in a string.

From the upstream tests in `src/operations/operation.rs`.
"""

from gql_json.parser import parse as parse_json
from gql_language.error import GraphQLError
from gql_mcp.json_tree import JsonTree
from gql_mcp.operation import (
    client_operation_defs,
    Operation,
    OperationErrorKind,
)
from _operation_fixtures import make_operation, test_schema
from std.testing import TestSuite, assert_equal, assert_true

comptime _STRUCTURED = (
    "query QueryName($input: RealInputObject!, $ids: [ID!], $name: String,"
    + " $any: Nope) { id }"
)
comptime _DEFAULTS = (
    'query QueryName($id: ID = "abc", $flag: Boolean! = true,'
    + " $name: String) { id }"
)


def _tree(json: String) raises -> JsonTree:
    var document = parse_json(json)
    var tree = JsonTree()
    tree.root = tree.add_document(document, document.root)
    return tree^


def _sent(operation: Operation, json: String) raises -> String:
    var input = _tree(json)
    var out = operation.variables(input, input.root)
    return out.to_string(out.root)


def _kept(operation: Operation, json: String) raises:
    assert_equal(_sent(operation, json), json)


def test_stringified_structures_are_parsed() raises:
    var operation = make_operation(_STRUCTURED, test_schema())
    assert_equal(
        _sent(operation, '{"input":" {\\"required\\": \\"abc\\"}"}'),
        '{"input":{"required":"abc"}}',
    )
    assert_equal(
        _sent(operation, '{"ids":"[\\"1\\", \\"2\\"]"}'), '{"ids":["1","2"]}'
    )


def test_other_strings_are_kept() raises:
    var operation = make_operation(_STRUCTURED, test_schema())
    _kept(operation, '{"name":"{\\"required\\": \\"abc\\"}"}')
    _kept(operation, '{"any":"[1]"}')
    _kept(operation, '{"input":"{required: abc"}')
    _kept(operation, '{"ids":"42"}')
    _kept(operation, '{"input":{"required":"abc"},"ids":["1"]}')
    _kept(operation, "null")


def test_null_argument_for_variable_with_default() raises:
    var operation = make_operation(_DEFAULTS, test_schema())
    assert_equal(_sent(operation, '{"id":null,"flag":null}'), "{}")
    _kept(operation, '{"name":null}')
    _kept(operation, '{"flag":"null"}')
    _kept(operation, '{"id":"xyz","flag":false}')


def test_null_argument_and_configured_variables() raises:
    var operation = make_operation(_DEFAULTS, test_schema())
    operation.raw.variables = _tree('{"name":"configured"}')
    assert_equal(
        _sent(operation, '{"id":null,"flag":false}'),
        '{"flag":false,"name":"configured"}',
    )
    operation.raw.variables = _tree('{"id":"configured"}')
    assert_equal(_sent(operation, '{"id":null}'), '{"id":"configured"}')


def _tokens(count: Int) -> String:
    """An operation with a number of tokens; four of them are around the
    fields."""
    return "query Q {" + String(" secret") * (count - 4) + " }"


def test_operation_over_client_token_limit_loads() raises:
    # The upstream test uses commas, which are tokens there but not here.
    var kind = OperationErrorKind.INTERNAL
    try:
        _ = client_operation_defs(_tokens(100_001), True)
    except e:
        kind = e.kind
    assert_true(kind == OperationErrorKind.TOKEN_LIMIT)
    assert_true(Bool(client_operation_defs(_tokens(100_000), True)))
    _ = make_operation(_tokens(100_001), test_schema())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
