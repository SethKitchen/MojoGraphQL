# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the small helpers of `gql_server`: `HeaderMap.delete`,
`new_http_graphql_head`, `GraphQLRequest.set_extensions`,
`GraphQLResponse.to_json`, `is_sha256_hash`, `accepts_media_type`,
`search_from_request_url` and `remove_suggestions`.

Apollo Server 5.5.1 tests these through whole requests. Each expected
value here is what the upstream JavaScript expression gives in Node.js:
the regular expression of the persisted query hash, `url.parse`, and the
messages of graphql-js 17.1.0 with `hideSuggestions`.
"""

from std.testing import TestSuite, assert_equal, assert_false, assert_true
from gql_json.parser import parse as parse_json
from gql_server.error_normalize import FormattedError
from gql_execution.value import Values
from gql_server.http_types import (
    HTTPGraphQLRequest,
    HeaderMap,
    new_http_graphql_head,
)
from gql_server.negotiator import accepts_media_type
from gql_server.request_pipeline import (
    is_sha256_hash,
    remove_suggestions,
)
from gql_server.server import ServerPhase, default_context
from gql_server.standalone import search_from_request_url
from gql_server.types import GraphQLRequest, GraphQLResponse


def test_header_map_delete() raises:
    var headers = HeaderMap()
    headers.set("Content-Type", "a/b")
    headers.set("x-foo", "1")
    assert_true(headers.delete("CONTENT-TYPE"))
    assert_false(headers.delete("content-type"))
    assert_equal(len(headers), 1)
    assert_equal(headers.get("x-foo").value(), "1")


def test_new_http_graphql_head() raises:
    var head = new_http_graphql_head(201)
    assert_equal(head.status, 201)
    assert_equal(len(head.headers), 0)
    assert_equal(new_http_graphql_head().status, 0)


def test_request_extensions() raises:
    var request = GraphQLRequest(String("{ a }"))
    request.set_extensions('{"x": [1, 2]}')
    assert_equal(
        request.json.kind(request.json.find(request.extensions, "x")).value,
        parse_json("[]").kind(0).value,
    )


def test_response_with_errors() raises:
    var response = GraphQLResponse()
    response.has_errors = True
    response.errors.append(FormattedError("a"))
    response.errors.append(FormattedError("b"))
    assert_equal(
        response.to_json(), '{"errors":[{"message":"a"},{"message":"b"}]}'
    )


def test_is_sha256_hash() raises:
    assert_true(is_sha256_hash("0123456789abcdef" * 4))
    assert_true(is_sha256_hash("0123456789ABCDEF" * 4))
    assert_false(is_sha256_hash("abc"))
    var digits = String("0" * 63)
    for bad in ["/", ":", "@", "g", "`", "é"]:
        assert_false(is_sha256_hash(digits + bad))


def test_remove_suggestions() raises:
    assert_equal(
        remove_suggestions('Cannot query field "a". Did you mean "b"?'),
        'Cannot query field "a".',
    )
    # The last question is the suggestion.
    assert_equal(
        remove_suggestions('Unknown " Did you mean ". Did you mean "b"?'),
        'Unknown " Did you mean ".',
    )
    for text in [
        "No suggestion.",
        'Did you mean "b"? No.',
        "Is it?",
        'Field "q" must have subfields. Did you mean "q { ... }"?',
    ]:
        assert_equal(remove_suggestions(String(text)), text)


def test_accepts_media_type() raises:
    comptime MIXED = "multipart/mixed"
    assert_true(accepts_media_type("a/b, Multipart/Mixed; x=1", MIXED))
    assert_false(accepts_media_type("multipart/mixed; q=0", MIXED))
    assert_false(accepts_media_type("*/*, multipart/*", MIXED))


def test_search_from_request_url() raises:
    # The answers of `url.parse(url).search` in Node.js.
    for pair in [
        ("/a", ""),
        ("/a?", "?"),
        ("/a?b=[&c=http://[", "?b=[&c=http://["),
        ("/a://[?b", "?b"),
        ("*", ""),
        ("a?b=http://[", "?b=http://["),
        ("http://a", ""),
        ("http://a/b?c", "?c"),
        ("http://[::1]/?a", "?a"),
        ("http://[::1]:80/", ""),
        ("http://u@[::1]?a", "?a"),
        ("http://a/[?b", "?b"),
    ]:
        assert_equal(search_from_request_url(pair[0]).value(), pair[1])
    for url in [
        "http://[",
        "http://]/",
        "http://a@[/",
        "http://a[b]/",
        "http://[::1/",
        "http://[::1]x/",
        "http://[::1]:x/",
        "http://[::1/x]?y",
        "http://[:80/",
    ]:
        assert_false(search_from_request_url(url))


def test_server_phase_and_default_context() raises:
    assert_equal(String(ServerPhase(0)), "initialized")
    assert_equal(String(ServerPhase(1)), "started")
    assert_equal(String(ServerPhase(2)), "failed to start")
    assert_equal(String(ServerPhase(3)), "stopped")
    assert_equal(String(ServerPhase(4)), "<invalid>")
    assert_true(ServerPhase(3).is_valid())
    assert_false(ServerPhase(4).is_valid())
    var values = Values()
    var context = default_context(values, HTTPGraphQLRequest("GET"))
    assert_equal(values.length(context), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
