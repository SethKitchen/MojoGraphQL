# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of the answer to one HTTP request of a router that streams.

Follows `handle_pipeline_error` and the request tests of Hive Router
`0.6.2` `pipeline/mod.rs` and `pipeline/header.rs`: an
`Accept` that the router cannot serve is 415, a stream-only client gets
its errors in the stream format, and a query that the client wants only as
a stream is 415. The subgraphs answer in the same process.
"""

from std.memory import ArcPointer

from _supergraph import sdl
from gql_http.status import Method
from gql_router.exec_http import CannedTransport
from gql_router.pipeline import Router, RouterSchema
from gql_router_stream.config import SubscriptionsConfig
from gql_router_stream.http import StreamAnswer, answer_request
from gql_router_stream.subscription import StreamHub
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _hub() raises -> ArcPointer[StreamHub[CannedTransport]]:
    var transport = CannedTransport()
    transport.add(
        "products", "{topProducts{upc}}", '{"data":{"topProducts":[]}}'
    )
    return ArcPointer(
        StreamHub(
            Router(RouterSchema(sdl("http://x"), max_defers=4), transport^),
            SubscriptionsConfig(),
        )
    )


def _answer(
    method: Method, accept: String, body: String, query_string: String = ""
) raises -> StreamAnswer[CannedTransport]:
    return answer_request(
        _hub(),
        method,
        query_string,
        String("application/json"),
        accept,
        List[UInt8](body.as_bytes()),
    )


def _body(answer: StreamAnswer[CannedTransport]) -> String:
    return String(unsafe_from_utf8=Span(answer.body))


def test_an_accept_that_the_router_cannot_serve_is_406() raises:
    var answer = _answer(Method.POST, "text/html", '{"query":"{ a }"}')
    assert_equal(answer.status, 406)
    assert_false(answer.is_stream)
    assert_true("application/json" in answer.content_type)


def test_a_method_that_is_not_get_or_post_is_405() raises:
    var answer = _answer(Method.PUT, "application/json", "")
    assert_equal(answer.status, 405)
    assert_true("METHOD_NOT_ALLOWED" in _body(answer))


def test_a_request_without_a_query_is_an_error() raises:
    var answer = _answer(Method.POST, "application/json", "{}")
    assert_true("MISSING_QUERY_PARAM" in _body(answer))
    var get = _answer(
        Method.GET, "application/json", "", "query=%7BtopProducts%7Bupc%7D%7D"
    )
    assert_equal(get.status, 200)
    assert_equal(_body(get), '{"data":{"topProducts":[]}}')


def test_a_query_for_a_stream_only_client_is_one_part() raises:
    var query = '{"query":"{ topProducts { upc } }"}'
    var answer = _answer(Method.POST, "text/event-stream", query)
    assert_false(answer.is_stream)
    assert_equal(answer.status, 200)
    assert_equal(answer.content_type, "text/event-stream")
    assert_equal(
        _body(answer),
        'event: next\ndata: {"data":{"topProducts":[]}}\n\n'
        + "event: complete\n\n",
    )
    # Apollo multipart HTTP is for subscriptions.
    var apollo = _answer(
        Method.POST, 'multipart/mixed;subscriptionSpec="1.0"', query
    )
    assert_false(apollo.is_stream)
    assert_true("NOT_ACCEPTABLE" in _body(apollo))


def test_defer_needs_a_client_that_takes_it() raises:
    var query = '{"query":"{ topProducts { upc ... @defer { name } } }"}'
    for accept in [
        "application/json",
        'application/json, multipart/mixed;subscriptionSpec="1.0"',
    ]:
        var answer = _answer(Method.POST, accept, query)
        assert_equal(answer.status, 406)
        assert_false(answer.is_stream)
        assert_equal(
            _body(answer),
            '{"errors":[{"message":"The operation uses @defer, but the client'
            + " doesn't accept an incremental response. Accept"
            + ' multipart/mixed or text/event-stream.","extensions":{"code":'
            + '"DEFER_TRANSPORT_NOT_SUPPORTED"}}]}',
        )
    var both = _answer(Method.POST, "", query)
    assert_true(both.is_stream)
    assert_true(Bool(both.deferred))
    assert_false(both.deferred.value().legacy)
    assert_equal(
        both.content_type, 'multipart/mixed;boundary="-";incrementalSpec=v0.2'
    )
    # A client that takes one response gets one when nothing is deferred.
    var inactive = _answer(
        Method.POST,
        "",
        '{"query":"{ topProducts { upc ... @defer(if: false) { upc } } }"}',
    )
    assert_false(inactive.is_stream)
    assert_equal(inactive.content_type, "application/json")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
