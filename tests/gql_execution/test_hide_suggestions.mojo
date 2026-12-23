# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `ExecutionArgs.hide_suggestions`, the graphql-js 16.15.0
`hideSuggestions`. The npm package ships no tests, so each expected message
is the output of graphql-js 16.15.0 in Node.js.
"""

from std.testing import TestSuite, assert_equal, assert_false

from _helpers import json_value
from gql_execution.execute import ExecutionArgs, execute
from gql_execution.incremental import experimental_execute_incrementally
from gql_execution.subscribe import create_source_event_stream
from gql_language.parser import parse
from gql_schema.build import build_schema

comptime _SDL = """
enum Color { RED GREEN }
input Filter { size: Int color: Color }
type Query { f(filter: [Filter!], color: Color): Int }
type Subscription { f(filter: [Filter!]): Int }
"""


def _message(variables: String, hide: Bool) raises -> String:
    """Return the message of the one error of a query."""
    var args = ExecutionArgs()
    args.hide_suggestions = hide
    args.variable_values = json_value(args.values, variables)
    var result = execute(
        build_schema(_SDL),
        parse("query ($filter: [Filter!], $color: Color) { f }"),
        args,
    )
    assert_equal(len(result.errors), 1)
    return result.errors[0].message


def _expect(variables: String, message: String, suggestion: String) raises:
    """Check a message with its suggestion, and without it."""
    assert_equal(_message(variables, False), message + suggestion)
    assert_equal(_message(variables, True), message)


def test_enum_values() raises:
    _expect(
        '{"color": "GREN"}',
        (
            'Variable "$color" got invalid value "GREN"; Value "GREN" does not'
            ' exist in "Color" enum.'
        ),
        ' Did you mean the enum value "GREEN" or "RED"?',
    )
    _expect(
        '{"color": 1}',
        (
            'Variable "$color" got invalid value 1; Enum "Color" cannot'
            " represent non-string value: 1."
        ),
        "",
    )


def test_input_fields() raises:
    _expect(
        '{"filter": [{"siz": 1}]}',
        (
            'Variable "$filter" got invalid value { siz: 1 } at "filter[0]";'
            ' Field "siz" is not defined by type "Filter".'
        ),
        ' Did you mean "size"?',
    )
    # An item, a single value as a list, and a nested field.
    _expect(
        '{"filter": {"color": "RD"}}',
        (
            'Variable "$filter" got invalid value "RD" at "filter.color"; Value'
            ' "RD" does not exist in "Color" enum.'
        ),
        ' Did you mean the enum value "RED"?',
    )


def test_subscriptions() raises:
    for hide in [False, True]:
        var args = ExecutionArgs()
        args.hide_suggestions = hide
        args.variable_values = json_value(args.values, '{"v": [{"siz": 1}]}')
        var source = create_source_event_stream(
            build_schema(_SDL),
            parse("subscription ($v: [Filter!]) { f(filter: $v) }"),
            args,
        )
        assert_false(source.is_stream())
        assert_equal(
            "Did you mean" in source.result.value().errors[0].message, not hide
        )


def test_incremental_delivery() raises:
    for hide in [False, True]:
        var args = ExecutionArgs()
        args.hide_suggestions = hide
        args.variable_values = json_value(args.values, '{"v": "GREN"}')
        var results = experimental_execute_incrementally(
            build_schema(_SDL),
            parse("query ($v: Color) { f(color: $v) }"),
            args^,
        )
        assert_equal("Did you mean" in results.to_json(), not hide)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
