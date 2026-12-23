# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the limits and the options that graphql-js 16.15.0 adds to
validation: the work on fragments, the work on overlapping fields, the size
of a conflict message, and `hideSuggestions`.

The npm package of graphql-js ships no tests, so these tests come from the
changed behavior. Each limit is tested with the largest document that
graphql-js accepts and the smallest one that it aborts. Both sizes and the
expected errors are the output of graphql-js 16.15.0 for the same documents.
"""

from _harness import format_errors, parse_query, schema_of
from gql_schema.definition import Schema
from gql_validation.rules import ValidationRule, specified_rules
from gql_validation.validate import ValidationOptions, validate
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime OVERLAP_SDL = (
    "type Query { hello(a: Int, s: String): String other: String obj: Obj"
    " objs: [Obj] i: I u: U name: String } type Obj { x: Int y: String z:"
    " Int o: Obj f(a: Int, b: Int): Int } interface I { x: X } type A"
    " implements I { x: X y: Int obj: Obj } type B implements I { x: X y: Int"
    " name: String } type X { v: Int w: Int } union U = A | B"
)
comptime FRAGMENT_SDL = (
    "type Query { f(a: Int, e: E, i: I): Int g: Query u: U } enum E { RED"
    " GREEN } input I { size: Int } type A { name: String } type B { name:"
    " String } union U = A | B directive @d(depth: Int) on FIELD type"
    " Subscription { a: Int b: Int }"
)
comptime ABORTED = "Validation aborted. ()"
comptime OVERLAP = ValidationRule.OVERLAPPING_FIELDS_CAN_BE_MERGED


def _errors(
    schema: Schema, query: String, rule: ValidationRule
) raises -> String:
    """Return the errors of one rule."""
    return format_errors(
        validate(schema, parse_query(query), [rule], ValidationOptions())
    )


def _expect_limit(
    schema: Schema, rule: ValidationRule, accepted: String, aborted: String
) raises:
    """Check a document at a limit, and one past it."""
    assert_false(ABORTED in _errors(schema, accepted, rule))
    assert_equal(_errors(schema, aborted, rule), ABORTED)


def _numbered(before: String, count: Int, after: String) -> String:
    """Repeat a text, with the index between its two parts."""
    var out = String("")
    for index in range(count):
        out += before + String(index) + after
    return out^


# --- overlapping fields -------------------------------------------------------


def test_equal_leaf_fields() raises:
    var schema = schema_of(OVERLAP_SDL)
    _expect_limit(
        schema,
        OVERLAP,
        "{ " + String("hello ") * 707 + "}",
        "{ " + String("hello ") * 708 + "}",
    )
    # The arguments count too.
    _expect_limit(
        schema,
        OVERLAP,
        "{ " + String("hello(a: 1) ") * 577 + "}",
        "{ " + String("hello(a: 1) ") * 578 + "}",
    )


def test_classes_of_fields() raises:
    var schema = schema_of(OVERLAP_SDL)
    var three = String("a: obj { x } a: obj { x y } a: obj { z } ")
    _expect_limit(
        schema, OVERLAP, "{ " + three * 154 + "}", "{ " + three * 155 + "}"
    )
    # The cost of two fields depends on which one is first.
    var order = String("a: obj { f(a: 1, b: 1) } a: obj { f(b: 1, a: 1) x } ")
    _expect_limit(
        schema, OVERLAP, "{ " + order * 177 + "}", "{ " + order * 178 + "}"
    )
    # Two object types exclude each other, and one pair of units is left.
    var types = String("... on A { y } ... on B { y } ")
    _expect_limit(
        schema,
        OVERLAP,
        "{ u { " + types * 353 + "} }",
        "{ u { " + types * 354 + "} }",
    )


def _twice(count: Int) -> String:
    """Return a document that compares the same fields more than once."""
    return (
        "{ i { "
        + String("... on A { obj { f(a: 1, b: 2) o { x } } } ") * count
        + "... on A { x { v } } ... on B { x { ...X } } ...X2 } } fragment X"
        " on X { v w } fragment X2 on I { x { v ...X } }"
    )


def _spread(count: Int) -> String:
    """Return a document of fields next to many fragments."""
    return (
        "{ "
        + String("hello(a: 1) ") * 20
        + _numbered("...F", count, " ")
        + "} "
        + _numbered(
            "fragment F", count, " on Query { hello(a: 1) hello(a: 1) } "
        )
    )


def test_fragments_with_fields() raises:
    var schema = schema_of(OVERLAP_SDL)
    _expect_limit(schema, OVERLAP, _twice(277), _twice(278))
    _expect_limit(schema, OVERLAP, _spread(250), _spread(251))
    # Unknown fragments count as well.
    _expect_limit(
        schema,
        OVERLAP,
        "{ " + _numbered("...F", 707, " ") + "}",
        "{ " + _numbered("...F", 708, " ") + "}",
    )


def test_a_conflict_before_an_abort() raises:
    # An abort drops the conflicts of its own selection set, and keeps the
    # errors that were reported before.
    var schema = schema_of(OVERLAP_SDL)
    var many = String("hello ") * 708
    assert_equal(
        _errors(schema, "{ name: other name " + many + "}", OVERLAP), ABORTED
    )
    assert_equal(
        _errors(
            schema, "{ name: other name } query Q { " + many + "}", OVERLAP
        ),
        'Fields "name" conflict because "other" and "name" are different'
        " fields. Use different aliases on the fields to fetch both if this"
        " was intentional. (1:3, 1:15)\n"
        + ABORTED,
    )
    # The error limit does not apply to the abort.
    var options = ValidationOptions()
    options.max_errors = 0
    assert_equal(
        format_errors(
            validate(schema, parse_query("{ " + many + "}"), [OVERLAP], options)
        ),
        ABORTED,
    )


comptime USE_ALIASES = (
    ". Use different aliases on the fields to fetch both if this was"
    " intentional. "
)


def test_a_long_name_is_abbreviated() raises:
    var schema = schema_of(OVERLAP_SDL)
    var fits = String("n") * 1000
    var long = fits + "n"
    assert_equal(
        _errors(schema, "{ " + long + ": hello " + long + ": other }", OVERLAP),
        'Fields "'
        + fits
        + '..." conflict because "hello" and "other" are different fields'
        + USE_ALIASES
        + "(1:3, 1:1012)",
    )
    assert_equal(
        _errors(schema, "{ x: " + long + " x: " + fits + " }", OVERLAP),
        'Fields "x" conflict because "'
        + fits
        + '..." and "'
        + fits
        + '" are different fields'
        + USE_ALIASES
        + "(1:3, 1:1008)",
    )
    # The reason of the outer field is cut too.
    var reason = 'subfields "' + fits
    assert_equal(
        _errors(
            schema,
            "{ obj { " + fits + ": x } obj { " + fits + ": y } }",
            OVERLAP,
        ),
        'Fields "obj" conflict because '
        + String(reason[byte=:1000])
        + "..."
        + USE_ALIASES
        + "(1:3, 1:9, 1:1015, 1:1021)",
    )


def test_a_conflict_with_many_fields() raises:
    # At most 1,000 characters of the reason, and 20 fields on each side.
    var schema = schema_of(OVERLAP_SDL)
    var errors = _errors(
        schema,
        "{ obj { "
        + _numbered("a", 25, ": x ")
        + "} obj { "
        + _numbered("a", 25, ": y ")
        + "} }",
        OVERLAP,
    )
    assert_true(errors.startswith('Fields "obj" conflict because subfields'))
    assert_true(
        errors.endswith(
            'and subfields "a14" conflict becau...'
            + USE_ALIASES
            + "(1:3, 1:9, 1:15, 1:21, 1:27, 1:33, 1:39, 1:45, 1:51, 1:57,"
            " 1:63, 1:69, 1:76, 1:83, 1:90, 1:97, 1:104, 1:111, 1:118, 1:125,"
            " 1:176, 1:182, 1:188, 1:194, 1:200, 1:206, 1:212, 1:218, 1:224,"
            " 1:230, 1:236, 1:242, 1:249, 1:256, 1:263, 1:270, 1:277, 1:284,"
            " 1:291, 1:298)"
        )
    )
    # A deeper field gives its last fields first: `o` is left out.
    errors = _errors(
        schema,
        "{ a: obj { o { "
        + _numbered("a", 22, ": x ")
        + "} } a: obj { o { "
        + _numbered("a", 22, ": y ")
        + "} } }",
        OVERLAP,
    )
    assert_true(
        "(1:3, 1:16, 1:22, 1:28, 1:34, 1:40, 1:46, 1:52, 1:58, 1:64, 1:70,"
        in errors
    )


def test_an_inline_fragment_reports_once() raises:
    var schema = schema_of(OVERLAP_SDL)
    var conflict = String(
        'Fields "a" conflict because "hello" and "other" are different fields'
    )
    assert_equal(
        _errors(schema, "{ ... { a: hello a: other } }", OVERLAP),
        conflict + USE_ALIASES + "(1:9, 1:18)",
    )
    assert_equal(
        _errors(schema, "{ ... on Query { a: hello } a: other }", OVERLAP),
        conflict + USE_ALIASES + "(1:18, 1:29)",
    )
    assert_equal(
        _errors(
            schema,
            "{ ...F } fragment F on Query { a: hello ...F a: other }",
            OVERLAP,
        ),
        conflict + USE_ALIASES + "(1:32, 1:46)",
    )


# --- work on fragments --------------------------------------------------------


def _chained(count: Int) -> String:
    """Return operations that each use a different set of 200 fragments that
    form a chain."""
    var out = String("")
    for index in range(count):
        out += (
            "query Q"
            + String(index)
            + " { ...F"
            + String(index % 200)
            + " ...F"
            + String(index * 7 % 200)
            + " } "
        )
    for index in range(199):
        out += (
            "fragment F"
            + String(index)
            + " on Query { f ...F"
            + String(index + 1)
            + " } "
        )
    return out + "fragment F199 on Query { f }"


def _dense(count: Int) -> String:
    """Return 100 fragments with `count` spreads each."""
    var spreads = String("")
    for index in range(count):
        spreads += "...F" + String(index % 100) + " "
    return "{ ...F0 } " + _numbered(
        "fragment F", 100, " on Query { " + spreads + "} "
    )


def test_referenced_fragments() raises:
    var schema = schema_of(FRAGMENT_SDL)
    _expect_limit(
        schema,
        ValidationRule.NO_UNUSED_VARIABLES,
        _chained(184),
        _chained(185),
    )
    _expect_limit(
        schema,
        ValidationRule.NO_UNUSED_FRAGMENTS,
        _dense(499),
        _dense(500),
    )


def test_operations_that_share_variable_usages() raises:
    var schema = schema_of(FRAGMENT_SDL)
    var fragment = (
        "fragment F on Query { " + _numbered("a", 100, ": f(a: $v) ") + "}"
    )
    _expect_limit(
        schema,
        ValidationRule.NO_UNDEFINED_VARIABLES,
        _numbered("query Q", 498, "($v: Int) { ...F } ") + fragment,
        _numbered("query Q", 499, "($v: Int) { ...F } ") + fragment,
    )


def _local(count: Int) -> String:
    """Return 300 operations with one fragment each, and `count` variables in
    each fragment."""
    var fields = _numbered("a", count, ": f(a: $v) ")
    var out = String("")
    for index in range(300):
        var name = String(index)
        out += "query Q" + name + "($v: Int) { ...F" + name + " } "
    return out + _numbered("fragment F", 300, " on Query { " + fields + "} ")


def test_operations_with_their_own_fragments() raises:
    _expect_limit(
        schema_of(FRAGMENT_SDL),
        ValidationRule.NO_UNDEFINED_VARIABLES,
        _local(82),
        _local(83),
    )


def test_single_field_subscriptions() raises:
    var schema = schema_of(FRAGMENT_SDL)
    var rule = ValidationRule.SINGLE_FIELD_SUBSCRIPTIONS
    # A field costs one unit, each directive one, and the arguments of
    # `@skip` and `@include` one each.
    var field = String("a @skip(if: false, x: 1) @include(if: true) @d ")
    _expect_limit(
        schema,
        rule,
        "subscription { " + field * 7142 + "}",
        "subscription { " + field * 7143 + "}",
    )
    var inline = String("... { a } ")
    _expect_limit(
        schema,
        rule,
        "subscription { " + inline * 24_999 + "}",
        "subscription { " + inline * 25_000 + "}",
    )
    # An abort comes before the error of a `@skip` with no argument.
    assert_equal(
        _errors(
            schema,
            "subscription { " + String("a ") * 50_000 + "a @skip }",
            rule,
        ),
        ABORTED,
    )
    assert_equal(
        _errors(
            schema,
            (
                "subscription A { a } subscription B { ...F ...F } fragment F"
                " on Subscription { a }"
            ),
            rule,
        ),
        "",
    )


# --- hideSuggestions ----------------------------------------------------------


def _expect_suggestion(
    query: String, message: String, suggestion: String, at: String
) raises:
    """Check an error with its suggestion, and with `hide_suggestions`."""
    var schema = schema_of(FRAGMENT_SDL)
    var document = parse_query(query)
    var options = ValidationOptions()
    var rules = specified_rules()
    assert_equal(
        format_errors(validate(schema, document, rules, options)),
        message + " Did you mean " + suggestion + "? " + at,
    )
    options.hide_suggestions = True
    assert_equal(
        format_errors(validate(schema, document, rules, options)),
        message + " " + at,
    )


def test_hide_suggestions() raises:
    _expect_suggestion(
        "{ ff }", 'Cannot query field "ff" on type "Query".', '"f"', "(1:3)"
    )
    _expect_suggestion(
        "{ u { name } }",
        'Cannot query field "name" on type "U".',
        'to use an inline fragment on "A" or "B"',
        "(1:7)",
    )
    _expect_suggestion(
        "{ f(b: 1) }",
        'Unknown argument "b" on field "Query.f".',
        '"a", "e", or "i"',
        "(1:5)",
    )
    _expect_suggestion(
        "{ f @d(dept: 1) }",
        'Unknown argument "dept" on directive "@d".',
        '"depth"',
        "(1:8)",
    )
    _expect_suggestion(
        "{ f(e: GREN) }",
        'Value "GREN" does not exist in "E" enum.',
        'the enum value "GREEN" or "RED"',
        "(1:8)",
    )
    _expect_suggestion(
        '{ f(e: "RED") }',
        'Enum "E" cannot represent non-enum value: "RED".',
        'the enum value "RED" or "GREEN"',
        "(1:8)",
    )
    _expect_suggestion(
        "{ f(i: {siz: 1}) }",
        'Field "siz" is not defined by type "I".',
        '"size"',
        "(1:9)",
    )
    _expect_suggestion(
        "query ($v: Quer) { f(a: $v) }",
        'Unknown type "Quer".',
        '"Query"',
        "(1:12)",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
