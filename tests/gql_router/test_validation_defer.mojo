# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.
"""Tests of the validation rules of `@defer`.

Ports the cases of graphql-tools 0.5.15
`validation/rules/defer_directive_on_root_field.rs` and
`defer_directive_label.rs`, and of hive-router 0.6.2
`pipeline/validation/`.
"""

from _stream_supergraph import sdl
from gql_json.value import NO_NODE, JsonDocument
from gql_language.parser import parse
from gql_router.consumer_schema import add_defer_directive
from gql_router.exec_http import CannedTransport
from gql_router.pipeline import Router, RouterSchema
from gql_router.validation_defer import defer_errors
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _errors(query: String, limit: Int = 100) raises -> List[String]:
    """Return `CODE line:column,... message` of each error."""
    var document = parse(query)
    var found = List[String]()
    for error in defer_errors(document, "Mutation", "Subscription", limit):
        var text = error.code + " "
        for index in range(len(error.lines)):
            text += String(error.lines[index]) + ":"
            text += String(error.columns[index]) + " "
        found.append(text + error.message)
    return found^


comptime ROOT = "DeferDirectiveOnRootField 1:"


def _root(column: Int, type: String) -> String:
    return (
        ROOT
        + String(column)
        + " Defer directive cannot be used on root "
        + type
        + "."
    )


def test_defer_on_a_root_field() raises:
    assert_equal(_errors("{ ... @defer { a } }"), List[String]())
    assert_equal(_errors("mutation { a { ... @defer { b } } }"), List[String]())
    assert_equal(
        _errors("mutation { ... @defer { a } }"),
        [_root(16, 'mutation type "Mutation"')],
    )
    # A literal `if: false` counts too, and a fragment is read once.
    assert_equal(
        _errors(
            "mutation { ...F ...F ...Gone ... { ...F } } fragment F on Mutation"
            " { ... @defer(if: false) { a } ...F }"
        ),
        [_root(74, 'mutation type "Mutation"')],
    )
    assert_equal(
        _errors("subscription { ...F @defer } fragment F on S { a }"),
        [_root(21, 'subscription type "Subscription"')],
    )


def test_other_directives_are_not_defers() raises:
    assert_equal(
        _errors(
            "mutation { ... @include(if: true) @defer { a @skip(if: true) } }"
        ),
        [_root(35, 'mutation type "Mutation"')],
    )


def test_a_schema_without_the_root_type() raises:
    var document = parse(
        "mutation { ... @defer { a } } subscription { ... @defer { a } }"
        " fragment F on T { a }"
    )
    assert_equal(len(defer_errors(document, "", "")), 0)


def test_documents_with_missing_parts() raises:
    var texts: List[String] = [
        # No operation, no `@defer`, and a spread of a fragment that is not
        # there: other rules report that one.
        "fragment F on T { a }",
        "{ a }",
        '{ ...Gone @defer(label: "x") }',
    ]
    for text in texts:
        assert_equal(len(defer_errors(parse(text), "Mutation", "")), 0)


def test_defer_in_a_subscription() raises:
    var text = " `@defer` is not supported in subscriptions."
    assert_equal(
        _errors("subscription { a { ... @defer { b } } }"),
        ["DEFER_IN_SUBSCRIPTION 1:24" + text],
    )
    assert_equal(
        _errors("subscription { a { ... @defer(if: false) { b } } }"),
        List[String](),
    )
    assert_equal(
        _errors("subscription { a { ... @defer(if: true) { b } } }"),
        ["DEFER_IN_SUBSCRIPTION 1:24" + text],
    )
    assert_equal(
        _errors(
            "subscription($v: Boolean!) { a { ... @defer(if: $v) { b } } }"
        ),
        ["DEFER_IN_SUBSCRIPTION 1:38" + text],
    )
    # A fragment is read once at the root, and once below it.
    assert_equal(
        _errors(
            "subscription { ...F a { ...F ...F ...Gone } } fragment F on T"
            " { b { ... @defer { c } } }"
        ),
        [
            "DEFER_IN_SUBSCRIPTION 1:73" + text,
            "DEFER_IN_SUBSCRIPTION 1:73" + text,
        ],
    )


def test_the_label_of_a_defer() raises:
    assert_equal(
        _errors(
            '{ ... @defer(label: "a") { a } ... @defer(label: "b") { a }'
            " ... @defer { a } ... @defer(label: null) { a } }"
        ),
        List[String](),
    )
    assert_equal(
        _errors(
            '{ ... @defer(label: "b") { a } ... @defer(label: "a") { a }'
            ' ... @defer(label: "a") { a } }'
        ),
        [
            "DeferDirectiveLabel 1:36 1:65 Value for argument"
            + ' "defer(label:)" must be unique across all Defer directive'
            + " usages."
        ],
    )
    assert_equal(
        _errors("query($l: String) { ... @defer(label: $l) { a } }"),
        [
            "DeferDirectiveLabel 1:25 Argument"
            + ' "@defer(label:)" must be a static string.'
        ],
    )


def _count(query: String) raises -> Int:
    """Return the lowest limit that a query keeps."""
    var limit = 0
    while len(_errors(query, limit)) > 0:
        limit += 1
    return limit


def test_the_limit_of_defers() raises:
    var two = "{ a ... @defer { b ... @defer { c } } }"
    assert_equal(_errors(two, 2), List[String]())
    assert_equal(
        _errors(two, 1), ["MAX_DEFERS_EXCEEDED 1:24 Defer limit exceeded."]
    )
    # Each operation has its own count.
    assert_equal(
        _errors("query A { ... @defer { a } } query B { ... @defer { a } }", 1),
        List[String](),
    )
    # A fragment counts for each spread; the error is at the spread.
    var spreads = (
        "{ ...F ...F ...Gone } fragment F on Query { ... @defer { a } ...F }"
    )
    assert_equal(_count(spreads), 2)
    assert_equal(
        _errors(spreads, 1), ["MAX_DEFERS_EXCEEDED 1:8 Defer limit exceeded."]
    )
    assert_equal(
        _count("{ ...F @defer } fragment F on Query { ... @defer { a } }"), 2
    )
    # A `@defer` with a variable counts its contents twice.
    var open = "query($v: Boolean!) "
    assert_equal(
        _count(open + "{ ... @defer(if: $v) { a ... @defer { b } } }"), 3
    )
    assert_equal(
        _count(
            open
            + "{ ...F @defer(if: $v) } fragment F on Query"
            + " { a { ... @defer { b } } }"
        ),
        3,
    )
    # A doubling chain stops at a bound, and does not overflow.
    var chain = open + "{ ...F0 }"
    for index in range(70):
        var next = "...F" + String(index + 1) + " @defer(if: $v)"
        chain += " fragment F" + String(index) + " on Query { " + next + " }"
    chain += " fragment F70 on Query { ... @defer { a } }"
    assert_equal(len(_errors(chain, 4)), 1)


def test_the_directive_of_the_schema() raises:
    var document = parse("type Query { a: Int }")
    add_defer_directive(document)
    var count = len(document.definitions())
    assert_equal(count, 2)
    add_defer_directive(document)
    assert_equal(len(document.definitions()), count)


def _codes(max_defers: Int, query: String) raises -> String:
    var router = Router(
        RouterSchema(sdl("http://x"), max_defers=max_defers), CannedTransport()
    )
    try:
        _ = router.prepare_request(
            query, None, JsonDocument(), NO_NODE, False, False
        )
    except error:
        return error.body()
    return String()


def test_the_router_turns_defer_on() raises:
    var query = "{ topProducts { upc ... @defer { name } } }"
    assert_true('Unknown directive \\"@defer\\"' in _codes(-1, query))
    assert_equal(_codes(1, query), "")
    assert_true("MAX_DEFERS_EXCEEDED" in _codes(0, query))
    assert_false(
        "DeferDirectiveOnRootField"
        in _codes(4, "mutation { reentryTest { ... @defer { ok } } }")
    )
    assert_true(
        "DeferDirectiveOnRootField"
        in _codes(4, "mutation { ... @defer { upload } }")
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
