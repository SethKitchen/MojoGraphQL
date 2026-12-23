# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests ported from graphql-go-tools v2
`v2/pkg/astnormalization/defer_directive_arguments_test.go`.

Upstream also checks the path and the location of the error, which this port
does not give. `test_extra_*` tests are not from upstream.
"""

from _norm import *
from _norm_fixtures import TEST_DEFINITION
from gql_normalization.defer import IfArgumentCoercion
from gql_normalization.normalize import NormalizerOptions, OperationNormalizer
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _normalize(operation: StringSpan, variables: StringSpan) raises -> String:
    """Normalize with `WithInlineFragmentSpreads()` and `WithEnableDefer()`,
    and return the printed operation."""
    var options = NormalizerOptions()
    options.inline_fragment_spreads = True
    options.enable_defer = True
    var schema = schema_of(TEST_DEFINITION)
    var document = parse(operation)
    var values = String(variables)
    OperationNormalizer(options).normalize_operation(document, schema, values)
    return print_ast(document)


def _expect(
    operation: StringSpan, variables: StringSpan, expected: StringSpan
) raises:
    """Check a normalization without an error."""
    assert_equal(_normalize(operation, variables), printed(expected))


def _expect_null_error(operation: StringSpan, variables: StringSpan) raises:
    """Check the error of a null `if` argument."""
    var message = String()
    try:
        _ = _normalize(operation, variables)
    except error:
        message = String(error)
    assert_equal(
        message, 'Argument "if" of non-null type "Boolean!" must not be null.'
    )


def test_a1_absent_variable_without_default_is_true() raises:
    _expect(
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        "{}",
        (
            "query Q($d: Boolean) { dog { name nickname @__defer_internal(id:"
            " 1) } }"
        ),
    )


def test_a2_absent_variable_without_variables_is_true() raises:
    _expect(
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        "",
        (
            "query Q($d: Boolean) { dog { name nickname @__defer_internal(id:"
            " 1) } }"
        ),
    )


def test_a3_absent_variable_uses_the_variable_default() raises:
    _expect(
        (
            "query Q($d: Boolean = false) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
        "{}",
        "query Q($d: Boolean = false) { dog { name nickname } }",
    )


def test_a4_true_overrides_the_variable_default() raises:
    _expect(
        (
            "query Q($d: Boolean = false) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
        '{"d":true}',
        (
            "query Q($d: Boolean = false) { dog { name nickname"
            " @__defer_internal(id: 1) } }"
        ),
    )


def test_a5_false_disables_the_defer() raises:
    _expect(
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        '{"d":false}',
        "query Q($d: Boolean) { dog { name nickname } }",
    )


def test_n1_null_is_an_error() raises:
    _expect_null_error(
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        '{"d":null}',
    )


def test_n2_null_is_an_error_with_a_default() raises:
    _expect_null_error(
        (
            "query Q($d: Boolean = false) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
        '{"d":null}',
    )


def test_n3_null_default_is_an_error() raises:
    _expect_null_error(
        (
            "query Q($d: Boolean = null) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
        "{}",
    )


def test_n4_null_variable_in_a_fragment_is_an_error() raises:
    _expect_null_error(
        (
            "fragment F on Dog { ... @defer(if: $d) { nickname } }"
            " query Q($d: Boolean) { dog { ...F } }"
        ),
        '{"d":null}',
    )


def test_k1_absent_non_null_variable_keeps_the_directive() raises:
    _expect(
        (
            "query Q($d: Boolean!) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
        "{}",
        (
            "query Q($d: Boolean!) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
    )


def test_k2_null_non_null_variable_keeps_the_directive() raises:
    _expect(
        (
            "query Q($d: Boolean!) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
        '{"d":null}',
        (
            "query Q($d: Boolean!) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
    )


def test_k3_literal_null_keeps_the_directive() raises:
    _expect(
        "query Q { dog { name ... @defer(if: null) { nickname } } }",
        "",
        "query Q { dog { name ... @defer(if: null) { nickname } } }",
    )


def test_k4_non_boolean_value_keeps_the_directive() raises:
    _expect(
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        '{"d":"yes"}',
        "query Q($d: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
    )


def test_k5_non_boolean_type_keeps_the_directive() raises:
    _expect(
        "query Q($d: String) { dog { name ... @defer(if: $d) { nickname } } }",
        '{"d":"yes"}',
        "query Q($d: String) { dog { name ... @defer(if: $d) { nickname } } }",
    )


def test_l1_null_label_gives_an_unlabeled_defer() raises:
    _expect(
        "query Q { dog { name ... @defer(label: null) { nickname } } }",
        "",
        "query Q { dog { name nickname @__defer_internal(id: 1) } }",
    )


def test_extra_list_type_keeps_the_directive() raises:
    _expect(
        (
            "query Q($d: [Boolean]) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
        '{"d":true}',
        (
            "query Q($d: [Boolean]) { dog { name ... @defer(if: $d) { nickname"
            " } } }"
        ),
    )


def test_extra_undeclared_variable_keeps_the_directive() raises:
    _expect(
        "query Q($e: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
        '{"d":true}',
        "query Q($e: Boolean) { dog { name ... @defer(if: $d) { nickname } } }",
    )


def test_extra_second_variable_is_found() raises:
    _expect(
        (
            "query Q($e: Boolean, $d: Boolean!) { dog { name ... @defer(if: $d)"
            " { nickname } } }"
        ),
        '{"d":true}',
        (
            "query Q($e: Boolean, $d: Boolean!) { dog { name nickname"
            " @__defer_internal(id: 1) } }"
        ),
    )


def test_extra_default_that_is_not_a_boolean_keeps_the_directive() raises:
    _expect(
        (
            "query Q($d: Boolean = 1) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
        "{}",
        (
            "query Q($d: Boolean = 1) { dog { name ... @defer(if: $d) {"
            " nickname } } }"
        ),
    )


def test_extra_nothing_changes_after_a_null_condition() raises:
    _expect_null_error(
        (
            "query Q($d: Boolean) { dog { ... @defer(if: $d) { name }"
            " ... @defer { nickname } } }"
        ),
        '{"d":null}',
    )


def test_extra_coercion_is_valid() raises:
    assert_true(IfArgumentCoercion.TRUE.is_valid())
    assert_true(IfArgumentCoercion.INVALID.is_valid())
    assert_false(IfArgumentCoercion(4).is_valid())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
