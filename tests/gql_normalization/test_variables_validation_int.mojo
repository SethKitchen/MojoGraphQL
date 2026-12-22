# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `gql_normalization.variables_validation`, ported from
graphql-go-tools v2 `pkg/variablesvalidation/variablesvalidation_test.go`
`TestVariablesValidation`: the range of the `Int` scalar. Each docstring is
the upstream subtest name.
"""

from _vv_helpers import expect_hidden, run_with_options
from gql_normalization.variables_validation import VariablesValidatorOptions
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime COUNT_SCHEMA = "type Query{ count(arg: Int!): Int! }"
"""The schema with a required Int argument."""
comptime COUNT_QUERY = "query Count($count: Int!) { count(arg: $count) }"
"""The operation that takes `$count: Int!`."""


def test_correct_float_value_for_int_variable_sent_as_float_with_fractional_0() raises:
    """Correct Float value for Int variable (sent as Float with fractional 0).
    """
    expect_hidden(COUNT_SCHEMA, COUNT_QUERY, '{"count":1.0}', "")


def test_wrong_float_value_for_int_variable_sent_as_float_with_fractional_0() raises:
    """Wrong Float value for Int variable (sent as Float with fractional !=0).
    """
    expect_hidden(
        COUNT_SCHEMA,
        COUNT_QUERY,
        '{"count":1.1}',
        (
            'Variable "$count" got invalid value; Int cannot represent'
            " non-integer value"
        ),
    )


def test_correct_float_value_for_int_variable_sent_as_exponential() raises:
    """Correct Float value for Int variable (sent as exponential)."""
    expect_hidden(COUNT_SCHEMA, COUNT_QUERY, '{"count":1e3}', "")


def test_positive_edge_value_for_int32() raises:
    """Positive edge value for Int32."""
    expect_hidden(COUNT_SCHEMA, COUNT_QUERY, '{"count":2147483647}', "")


def test_negative_edge_value_for_int32() raises:
    """Negative edge value for Int32."""
    expect_hidden(COUNT_SCHEMA, COUNT_QUERY, '{"count":-2147483648}', "")


def test_wrong_int_value_for_int_variable_overflows_int32_positively() raises:
    """Wrong Int value for Int variable (overflows int32 positively)."""
    expect_hidden(
        COUNT_SCHEMA,
        COUNT_QUERY,
        '{"count":2147483648}',
        (
            'Variable "$count" got invalid value; Int cannot represent non'
            " 32-bit signed integer value"
        ),
    )


def test_wrong_int_value_for_int_variable_overflows_int32_negatively() raises:
    """Wrong Int value for Int variable (overflows int32 negatively)."""
    expect_hidden(
        COUNT_SCHEMA,
        COUNT_QUERY,
        '{"count":-2147483649}',
        (
            'Variable "$count" got invalid value; Int cannot represent non'
            " 32-bit signed integer value"
        ),
    )


def test_wrong_int_value_passed_as_list() raises:
    """Wrong Int value passed as list."""
    expect_hidden(
        "type Query{ count(arg: [Int!]!): Int! }",
        "query Count($count: [Int!]!) { count(arg: $count) }",
        '{"count":[1.5]}',
        (
            'Variable "$count" got invalid value at "count.[0]"; Int cannot'
            " represent non-integer value"
        ),
    )


def test_wrong_int_value_passed_as_object() raises:
    """Wrong Int value passed as object."""
    expect_hidden(
        "type Query{ count(in: Input!): Int! } input Input { count: Int! }",
        "query Count($in: Input!) { count(in: $in) }",
        '{"in":{"count":1.2}}',
        (
            'Variable "$in" got invalid value at "in.count"; Int cannot'
            " represent non-integer value"
        ),
    )


def _int64_error(variables: String) raises -> String:
    """Validate with 64-bit integers and hidden values, and return the
    message or an empty string."""
    var options = VariablesValidatorOptions()
    options.disable_exposing_variables_content = True
    options.allow_int64_values = True
    var error = run_with_options(COUNT_SCHEMA, COUNT_QUERY, variables, options)
    if not error:
        return String()
    return error.value().message.copy()


def test_int_values_with_allow_int64_values_accepts() raises:
    """Int values with AllowInt64Values: accepts."""
    assert_false(VariablesValidatorOptions().allow_int64_values)
    assert_equal(_int64_error('{"count":2147483648}'), "")
    assert_equal(_int64_error('{"count":-2147483649}'), "")
    assert_equal(_int64_error('{"count":-9223372036854775808}'), "")
    assert_equal(_int64_error('{"count":9e18}'), "")


def test_int_values_with_allow_int64_values_rejects() raises:
    """Int values with AllowInt64Values: rejects."""
    comptime PREFIX = 'Variable "$count" got invalid value; '
    comptime RANGE = PREFIX + "Int cannot represent non 64-bit signed integer value"
    assert_equal(_int64_error('{"count":9223372036854775808}'), RANGE)
    assert_equal(_int64_error('{"count":-1e19}'), RANGE)
    assert_equal(
        _int64_error('{"count":2147483648.5}'),
        PREFIX + "Int cannot represent non-integer value",
    )


def test_rejects_int64_overflow_nested_in_input_object_with_variable_content() raises:
    """Rejects int64 overflow nested in input object with variable content."""
    var options = VariablesValidatorOptions()
    options.allow_int64_values = True
    var error = run_with_options(
        "type Query{ count(in: Input!): Int! } input Input { count: [Int!]! }",
        "query Count($in: Input!) { count(in: $in) }",
        '{"in":{"count":[1,9223372036854775808]}}',
        options,
    )
    assert_true(Bool(error))
    assert_equal(
        error.value().message,
        (
            'Variable "$in" got invalid value 9223372036854775808 at'
            ' "in.count.[1]"; Int cannot represent non 64-bit signed integer'
            " value: 9223372036854775808"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
