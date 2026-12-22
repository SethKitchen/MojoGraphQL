# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests ported from graphql-go-tools v2
`v2/pkg/astnormalization/limits_test.go`.

A test that upstream writes with `op.Selections` counts the selection nodes
of the document. `test_extra_*` tests are not from upstream.
"""

from _norm import *
from gql_language.ast import Document, Kind
from gql_normalization.limits import Limits, SelectionBudget
from gql_normalization.normalize import NormalizerOptions, OperationNormalizer
from gql_schema.definition import Schema
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime LIMITS_DEFINITION = """
		type Query {
		  hello: String
		  child: Child
		  other: Child
		}

		type Child {
		  a: String
		  b: String
		  c: String
		}
	"""

comptime LIMIT_SOURCE_QUERY = "{ hello hello }"

comptime LIMIT_FRAGMENT_QUERY = "{ ...F } fragment F on Query { hello }"

comptime DEFER_QUERY = "query Q { child { ... @defer { a b } } }"


def _repeated_fragment_document(levels: Int, leaf: StringSpan) -> String:
    """Return fragments that each spread the one before it two times:
    `repeatedFragmentDocument`."""
    var out = String("query Q { ...F", levels, " } fragment F0 on Query { ")
    out += leaf
    out += " }"
    var level = 1
    while level <= levels:
        out += " fragment F"
        out += String(level)
        out += " on Query { ...F"
        out += String(level - 1)
        out += " ...F"
        out += String(level - 1)
        out += " }"
        level += 1
    return out^


def _selections(document: Document) -> Int:
    """Return the number of the selections of a document, with the removed
    ones: `len(op.Selections)`."""
    var count = 0
    var node = 0
    while node < len(document.nodes):
        if document.kind(node).is_selection():
            count += 1
        node += 1
    return count


def _inline_options(max_selections: Int) -> NormalizerOptions:
    """Return the options of `TestNormalizationLimits`."""
    var options = NormalizerOptions()
    options.inline_fragment_spreads = True
    options.remove_fragment_definitions = True
    options.limits = Limits(max_selections)
    return options^


def _limit_error(
    options: NormalizerOptions, mut document: Document, name: StringSpan = ""
) raises -> String:
    """Normalize a document, and return the error or an empty string."""
    var schema = schema_of(LIMITS_DEFINITION)
    var variables = String()
    try:
        if name == "":
            OperationNormalizer(options).normalize_operation(
                document, schema, variables
            )
        else:
            OperationNormalizer(options).normalize_named_operation(
                document, schema, name, variables
            )
    except error:
        return String(error)
    return String()


def _expect(query: StringSpan, max_selections: Int, exceeded: Bool) raises:
    """Check one case of `TestNormalizationLimits`."""
    var document = parse(query)
    var error = _limit_error(_inline_options(max_selections), document)
    if exceeded:
        assert_equal(
            error,
            String(
                'normalization limit "max_selections" of ',
                max_selections,
                " exceeded",
            ),
        )
    else:
        assert_equal(error, "")


def test_source_selections_exact() raises:
    _expect(LIMIT_SOURCE_QUERY, 2, False)


def test_source_selections_exceeded() raises:
    _expect(LIMIT_SOURCE_QUERY, 1, True)


def test_document_scope() raises:
    _expect("query A { hello } query B { hello }", 1, True)


def test_expansion_exact() raises:
    _expect(LIMIT_FRAGMENT_QUERY, 4, False)


def test_expansion_exceeded() raises:
    _expect(LIMIT_FRAGMENT_QUERY, 3, True)


def test_doubling_bomb() raises:
    _expect(_repeated_fragment_document(16, "__typename"), 10000, True)


def test_deep_bomb() raises:
    _expect(_repeated_fragment_document(198, "hello"), 10000, True)


def test_selection_limit_stops_and_reuses() raises:
    var document = parse(
        """
			{
			  ...F
			}

			fragment F on Query {
			  ...G
			  ...G
			}

			fragment G on Query {
			  hello
			  hello
			  hello
			  hello
			  hello
			}
		"""
    )
    var before = _selections(document)
    var options = _inline_options(10)
    assert_equal(
        _limit_error(options, document),
        'normalization limit "max_selections" of 10 exceeded',
    )
    # Only the first spread is a copy: an inline fragment with two spreads.
    assert_equal(before, 8)
    assert_equal(_selections(document), 11)
    var next = parse("{ hello }")
    assert_equal(_limit_error(options, next), "")


def test_limits_default() raises:
    assert_true(NormalizerOptions().limits == Limits())
    assert_equal(Limits().max_selections, 0)
    assert_true(Limits() != Limits(1))


def test_limits_preserve_disabled_fragment_inlining() raises:
    var options = NormalizerOptions()
    options.limits = Limits(10)
    var document = parse(LIMIT_FRAGMENT_QUERY)
    assert_equal(_limit_error(options, document), "")
    assert_equal(print_ast(document), printed(LIMIT_FRAGMENT_QUERY))


def test_limits_only_expand_selected_operation() raises:
    var document = parse(
        "query Small { hello hello } "
        + _repeated_fragment_document(18, "hello")
    )
    var original = _selections(document)
    var options = _inline_options(64)
    options.remove_not_matching_operation_definitions = True
    assert_equal(_limit_error(options, document, "Small"), "")
    assert_equal(_selections(document), original)
    assert_equal(print_ast(document), printed("query Small { hello }"))


def test_selection_limit_includes_generated_placeholders() raises:
    for name in ["", "Q"]:
        var document = parse(DEFER_QUERY)
        var original = _selections(document)
        var options = NormalizerOptions()
        options.enable_defer = True
        options.limits = Limits(original)
        assert_equal(
            _limit_error(options, document, name),
            'normalization limit "max_selections" of 4 exceeded',
        )
        assert_equal(_selections(document), original + 1)


def test_extra_budget_counts_only_new_nodes() raises:
    var document = parse(LIMIT_SOURCE_QUERY)
    var budget = SelectionBudget(Limits(2))
    budget.check(document)
    assert_equal(budget.selections, 2)
    budget.check(document)
    assert_equal(budget.selections, 2)
    assert_equal(budget.next, len(document.nodes))
    var off = SelectionBudget(Limits())
    off.check(document)
    assert_equal(off.next, 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
