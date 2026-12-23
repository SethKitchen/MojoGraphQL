# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The `x-mcp-header` annotations of operation variables.

From the upstream tests in `src/operations/param_headers.rs` and from the
module `param_headers` of the tests in `src/operations/operation.rs`.
"""

from gql_mcp.custom_scalar_map import CustomScalarMap
from gql_mcp.json_tree import JsonTree
from gql_mcp.operation import Operation, RawOperation
from gql_mcp.param_headers import ParamHeaders
from gql_mcp.tool import AnnotationOverrides, MutationMode
from gql_schema.build import build_schema
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime _SCHEMA = """
scalar Handle
scalar Json
scalar Slug
scalar Loose
scalar One
scalar All
scalar Ref
scalar Number
scalar Mixed
scalar Count
scalar Flag
scalar Unmapped
scalar Any
enum Region { US EU }
input Filter { id: ID }
type Query {
  workflow(
    id: ID, count: Int, flag: Boolean, region: Region, handle: Handle,
    json: Json, slug: Slug, ratio: Float, ids: [ID], filter: Filter
  ): String
}
"""
comptime _SCALARS = """{
  "Handle": {"type": "string", "pattern": "^wf-"},
  "Json": {"type": "object"},
  "Slug": {"type": "string", "anyOf": [{"pattern": "^a"}, {"pattern": "^b"}]},
  "Loose": {"pattern": "^a"},
  "One": {"type": "string", "oneOf": []},
  "All": {"type": "string", "allOf": []},
  "Ref": {"type": "string", "$ref": "#"},
  "Number": {"type": "number"},
  "Mixed": {"type": ["string", "null"]},
  "Count": {"type": "integer"},
  "Flag": {"type": "boolean"},
  "Any": true
}"""


def _headers(var pairs: List[Tuple[String, String]]) raises -> ParamHeaders:
    var names = Dict[String, String]()
    for pair in pairs:
        names[pair[0]] = pair[1]
    return ParamHeaders(names)


def _operation(variables: String, name: String = "v") raises -> Operation:
    """`GetWorkflow` with some variables, one of them in a header field."""
    var raw = RawOperation(
        "query GetWorkflow(" + variables + ") { workflow }", None
    )
    var fixed = JsonTree()
    fixed.root = fixed.add_object()
    fixed.set(fixed.root, "fixed", fixed.add_string("value"))
    raw.variables = fixed^
    var headers = Dict[String, ParamHeaders]()
    headers["GetWorkflow"] = _headers([(name, String("Value"))])
    return (
        Operation.from_raw(
            raw^,
            build_schema(_SCHEMA),
            CustomScalarMap.parse(_SCALARS),
            MutationMode.NONE,
            False,
            False,
            False,
            Dict[String, AnnotationOverrides](),
            Dict[String, String](),
            headers,
        )
        .value()
        .copy()
    )


def _schema(variables: String) raises -> String:
    """The JSON Schema of the variable `v`."""
    var operation = _operation(variables)
    ref input = operation.tool.input_schema
    var properties = input.find(input.root, "properties")
    return input.to_string(input.find(properties, "v"))


def _rejection(variables: String, name: String = "v") -> String:
    try:
        _ = _operation(variables, name)
    except e:
        return String(e)
    return "no error"


def test_primitive_variable_gets_flat_annotated_schema() raises:
    assert_equal(_schema("$v: ID!"), '{"type":"string","x-mcp-header":"Value"}')
    assert_equal(
        _schema("$v: String"), '{"type":"string","x-mcp-header":"Value"}'
    )
    assert_equal(
        _schema("$v: Int"), '{"type":"integer","x-mcp-header":"Value"}'
    )
    assert_equal(
        _schema("$v: Boolean = true"),
        '{"type":"boolean","default":true,"x-mcp-header":"Value"}',
    )
    assert_equal(
        _schema("$v: Region"),
        '{"type":"string","enum":["US","EU"],"x-mcp-header":"Value"}',
    )
    assert_equal(
        _schema("$v: Handle!"),
        '{"type":"string","pattern":"^wf-","x-mcp-header":"Value"}',
    )
    assert_equal(
        _schema("$v: Count"), '{"type":"integer","x-mcp-header":"Value"}'
    )
    assert_equal(
        _schema("$v: Flag"), '{"type":"boolean","x-mcp-header":"Value"}'
    )


def test_no_annotations() raises:
    var headers = _headers([])
    assert_equal(len(headers.variables()), 0)
    # An operation in the map with no annotation is as one that is not in it.
    var raw = RawOperation("query GetWorkflow { workflow }", None)
    var by_operation = Dict[String, ParamHeaders]()
    by_operation["GetWorkflow"] = headers^
    var operation = Operation.from_raw(
        raw^,
        build_schema(_SCHEMA),
        CustomScalarMap.parse(_SCALARS),
        MutationMode.NONE,
        False,
        False,
        False,
        Dict[String, AnnotationOverrides](),
        Dict[String, String](),
        by_operation,
    )
    assert_true(Bool(operation))


def test_nullable_variable_stays_optional() raises:
    var operation = _operation("$v: String, $id: ID!")
    ref input = operation.tool.input_schema
    assert_equal(input.to_string(input.find(input.root, "required")), '["id"]')


comptime _PREFIX = (
    "Operation GetWorkflow: variable `$v` can't be mirrored into a header: "
)


def _custom(name: String) -> String:
    return (
        _PREFIX
        + "custom scalar `"
        + name
        + "` needs a flat `custom_scalars` schema with type string, integer,"
        + " or boolean, and no anyOf, oneOf, allOf, or $ref"
    )


def test_non_primitive_variable_is_rejected() raises:
    assert_equal(
        _rejection("$v: Float"),
        _PREFIX
        + "Float maps to JSON Schema `number`, which header parameters don't"
        + " allow",
    )
    assert_equal(
        _rejection("$v: [ID]"),
        _PREFIX + "list types can't be mirrored into a header",
    )
    assert_equal(
        _rejection("$v: Filter"),
        _PREFIX + "`Filter` is not a scalar or enum type",
    )
    assert_equal(
        _rejection("$v: Nope"),
        _PREFIX + "`Nope` is not a scalar or enum type",
    )


def test_custom_scalar_needs_a_flat_schema() raises:
    for name in [
        "Json",
        "Slug",
        "Loose",
        "One",
        "All",
        "Ref",
        "Number",
        "Mixed",
        "Unmapped",
        "Any",
    ]:
        assert_equal(_rejection("$v: " + String(name)), _custom(String(name)))


def test_undeclared_and_fixed_variables_are_rejected() raises:
    assert_equal(
        _rejection("$other: ID"),
        _PREFIX + "the operation declares no such variable",
    )
    assert_equal(
        _rejection("$fixed: ID", "fixed"),
        (
            "Operation GetWorkflow: variable `$fixed` can't be mirrored into a"
            " header: the operation's `variables` fix its value, so it is not"
            " a tool parameter"
        ),
    )


def test_param_headers_accepts_token_header_names() raises:
    var headers = _headers(
        [
            (String("handle"), String("Workflow-Handle")),
            (String("region"), String("x_1~")),
        ]
    )
    assert_equal(headers.get("handle").value(), "Workflow-Handle")
    assert_false(headers.get("other"))
    assert_equal(len(headers.variables()), 2)


def _names_error(var pairs: List[Tuple[String, String]]) -> String:
    try:
        _ = _headers(pairs^)
    except e:
        return String(e)
    return "no error"


def test_param_headers_rejects_other_header_names() raises:
    assert_equal(
        _names_error([(String("handle"), String())]),
        "header name for variable `handle` must not be empty",
    )
    for name in ["Workflow Handle", "bad:name", "A\r\nX-Injected", "Régión"]:
        assert_equal(
            _names_error([(String("handle"), String(name))]),
            "header name `"
            + String(name)
            + "` for variable `handle` is not a valid HTTP token",
        )
    assert_true(
        "more than one variable"
        in _names_error(
            [
                (String("a"), String("Region")),
                (String("b"), String("region")),
            ]
        )
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
