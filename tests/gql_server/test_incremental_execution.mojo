# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of incremental delivery with real executions, ported from Apollo
Server `packages/integration-testsuite/src/httpServerTests.ts`, the
`incremental delivery` cases, and the cases of `formatSubsequentResult` in
`requestPipeline.ts`. The npm package of 6.0.1 has no tests: the expected
406 errors, batches and aborts come from Apollo Server 6.0.1 with
graphql-js 17.1.0 in Node.js.
"""

from std.os import getenv, setenv
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)
from gql_execution.abort import AbortController
from gql_execution.execute import ResolveInfo, Resolvers
from gql_execution.value import Values
from gql_http.body import BodyPoll
from gql_language.ast import Document
from gql_server.errors import ServerError
from gql_server.http_types import HTTPGraphQLResponse
from gql_server.incremental import SubsequentPayload
from gql_server.inline_trace import InlineTraceOptions
from gql_server.plugin import NoPlugin, PluginPair, ServerPlugin
from gql_server.server import ApolloServer, ApolloServerOptions
from gql_server.types import GraphQLRequest, GraphQLRequestContext
from gql_stream.poll import EventStream, Poll
from gql_stream.stream import AnyStream
from gql_stream.waker import Waker
from _helpers import check, error_body, http_request
from _incremental import (
    LEGACY_ACCEPT,
    INCREMENTAL_ACCEPT,
    INCREMENTAL_SDL,
    LEGACY,
    NOT_ACCEPTED,
    OTHER_SPEC,
    PART,
    body_of,
    incremental_resolvers,
    test_string,
)
from _plugins import Recorder, joined

comptime NOT_JSON = (
    "An 'accept' header was provided for this request which does not accept"
    " application/json; charset=utf-8 or application/graphql-response+json;"
    " charset=utf-8"
)
"""The 406 error of `runHttpQuery` for a single result."""


def _options() -> ApolloServerOptions:
    var out = ApolloServerOptions()
    out.node_env = String("test")
    return out^


def _server[
    P: ServerPlugin
](var options: ApolloServerOptions, var plugin: P) raises -> ApolloServer[P]:
    var server = ApolloServer.from_type_defs(
        INCREMENTAL_SDL, incremental_resolvers(), options^, plugin^
    )
    server.start()
    return server^


def _server() raises -> ApolloServer[NoPlugin]:
    return _server(_options(), NoPlugin())


def _post[
    P: ServerPlugin
](
    mut server: ApolloServer[P],
    accept: String,
    body: String,
    extra: String = "",
) raises -> HTTPGraphQLResponse:
    var headers: List[String] = ["content-type", "application/json"]
    if accept.byte_length() > 0:
        headers.append("accept")
        headers.append(accept)
    if extra.byte_length() > 0:
        headers.append(extra)
        headers.append("ftv1")
    return server.execute_http_graphql_request(
        http_request("POST", "", headers, body)
    )


def _query(query: String) -> String:
    return '{"query":"' + query + '"}'


def _body(*parts: String) -> String:
    var out = String("\r\n---\r\n")
    var index = 0
    while index < len(parts):
        out += PART + parts[index]
        out += "\r\n-----\r\n" if index == len(parts) - 1 else "\r\n---\r\n"
        index += 1
    return out^


def test_errors_when_defer_is_used_without_multipart() raises:
    var cases = [
        ("", NOT_ACCEPTED),
        ("application/json", NOT_ACCEPTED),
        ("*/*", NOT_ACCEPTED),
        ("application/json, multipart/*", NOT_ACCEPTED),
        ("multipart/mixed, application/json", OTHER_SPEC),
        ("application/json, Multipart/Mixed; incrementalSpec=v0.3", OTHER_SPEC),
        ("application/json, multipart/mixed; deferSpec=12345", OTHER_SPEC),
        (LEGACY_ACCEPT + ", application/json", LEGACY),
        ("application/json, " + LEGACY_ACCEPT, LEGACY),
        # `multipart/mixed` without a parameter takes the legacy format
        # too, and gets the other message.
        (LEGACY_ACCEPT + ", multipart/mixed, application/json", OTHER_SPEC),
    ]
    for item in cases:
        var server = _server()
        var response = _post(
            server,
            String(item[0]),
            _query("{ first: testString ... @defer { testString } }"),
        )
        check(response, 406, "", error_body(String(item[1]), "BAD_REQUEST"))
        assert_false(response.is_chunked())


def test_client_that_accepts_both_formats() raises:
    var server = _server()
    var response = _post(
        server,
        LEGACY_ACCEPT + ", " + INCREMENTAL_ACCEPT + "; q=0.5",
        _query("{ testString ... @defer { barrierString } }"),
    )
    assert_true(response.is_chunked())


comptime _CLOSED = "GQL_SERVER_TEST_CLOSED"


struct _Endless(EventStream):
    """A stream that waits, and tells the test about its `close()`."""

    var polls: Int

    def __init__(out self):
        self.polls = 0

    def poll_next(mut self, mut waker: Waker) -> Poll:
        self.polls += 1
        return Poll.pending()

    def close(mut self):
        _ = setenv(_CLOSED, "yes")


def _counted(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    return values.add_stream(AnyStream(_Endless()))


def test_rejected_streams_are_closed() raises:
    # Upstream `closeAbandonedIncrementalResults`.
    for batched in [False, True]:
        var resolvers = Resolvers()
        resolvers.field("Query", "testStrings", _counted)
        var options = _options()
        options.allow_batched_http_requests = True
        var server = ApolloServer.from_type_defs(
            INCREMENTAL_SDL, resolvers^, options^, NoPlugin()
        )
        server.start()
        var body = _query("{ testStrings @stream }")
        _ = setenv(_CLOSED, "no")
        var response = _post(
            server,
            "application/json" + (", " + INCREMENTAL_ACCEPT if batched else ""),
            "[" + body + "]" if batched else body,
        )
        assert_equal(response.status, 400 if batched else 406)
        assert_equal(getenv(_CLOSED), "yes")


def test_basic_defer_working() raises:
    var accepts: List[String] = [
        INCREMENTAL_ACCEPT,
        INCREMENTAL_ACCEPT + ", application/json",
        "application/json, " + INCREMENTAL_ACCEPT,
    ]
    for ref accept in accepts:
        var server = _server()
        var response = _post(
            server,
            accept,
            _query("{ first: testString ... @defer { testString } }"),
        )
        assert_equal(response.status, 0)
        assert_equal(
            response.headers.get("content-type").value(),
            'multipart/mixed; boundary="-"; incrementalSpec=v0.2',
        )
        assert_equal(
            body_of(server, response),
            _body(
                (
                    '{"data":{"first":"it'
                    ' works"},"pending":[{"id":"0","path":[]}],"hasNext":true}'
                ),
                (
                    '{"hasNext":false,"incremental":[{"id":"0","data":'
                    '{"testString":"it works"}}],"completed":[{"id":"0"}]}'
                ),
            ),
        )


def test_basic_stream_working() raises:
    var server = _server()
    var response = _post(
        server, INCREMENTAL_ACCEPT, _query("{ testStrings @stream }")
    )
    assert_equal(
        body_of(server, response),
        _body(
            (
                '{"data":{"testStrings":[]},"pending":[{"id":"0","path":'
                '["testStrings"]}],"hasNext":true}'
            ),
            '{"hasNext":true,"incremental":[{"id":"0","items":["it works"]}]}',
            (
                '{"hasNext":true,"incremental":[{"id":"0","items":["it works'
                ' again"]}]}'
            ),
            (
                '{"hasNext":true,"incremental":[{"id":"0","items":["it works'
                ' again again"]}]}'
            ),
            '{"hasNext":false,"completed":[{"id":"0"}]}',
        ),
    )


def test_first_payload_sent_while_deferred_field_is_blocking() raises:
    var server = _server()
    var response = _post(
        server,
        INCREMENTAL_ACCEPT + ", application/json",
        _query("{ testString ... @defer { barrierString } }"),
    )
    var initial = String(
        '{"data":{"testString":"it works"},"pending":[{"id":"0","path":[]}],'
        '"hasNext":true}'
    )
    # The deferred field runs on the first poll of the later parts.
    assert_equal(response.body, "\r\n---\r\n" + PART + initial + "\r\n---\r\n")
    assert_equal(
        body_of(server, response),
        _body(
            initial,
            (
                '{"hasNext":false,"incremental":[{"id":"0","data":'
                '{"barrierString":"we waited"}}],"completed":[{"id":"0"}]}'
            ),
        ),
    )


def test_subsequent_errors_are_formatted() raises:
    var plugin = PluginPair(Recorder("a:"), Recorder("b:"))
    var server = _server(_options(), plugin^)
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query("{ testString ... @defer { failing } ... @defer { nonNull } }"),
    )
    var text = body_of(server, response)
    assert_true(
        '"incremental":[{"id":"0","data":{"failing":null},"errors":[{"message":'
        '"boom","locations":[{"line":1,"column":27}],"path":["failing"],'
        '"extensions":{"code":"INTERNAL_SERVER_ERROR"}}]}]'
        in text,
        text,
    )
    assert_true(
        '{"id":"1","errors":[{"message":"boom","locations":[{"line":1,'
        '"column":50}],"path":["nonNull"],"extensions":{"code":'
        '"INTERNAL_SERVER_ERROR"}}]}'
        in text,
        text,
    )
    var log = joined(server.plugin.first.log)
    assert_true("a:didEncounterSubsequentErrors(1)" in log, log)
    assert_true("a:willSendSubsequentPayload" in log, log)
    assert_true(
        "b:willSendSubsequentPayload" in joined(server.plugin.second.log)
    )


def test_will_send_subsequent_payload_can_change_it() raises:
    var server = _server(_options(), Recorder("rewrite:"))
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query("{ testString ... @defer { barrierString } }"),
    )
    var text = body_of(server, response)
    assert_true(
        text.endswith(PART + '{"hasNext":false,"rewritten":true}\r\n-----\r\n'),
        text,
    )


def test_hook_that_raises_ends_the_body() raises:
    var server = _server(_options(), Recorder("", "willSendSubsequentPayload"))
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query("{ testString ... @defer { barrierString } }"),
    )
    assert_equal(body_of(server, response), response.body)


def test_no_inline_trace_and_no_cache_header_for_incremental() raises:
    var options = _options()
    options.inline_trace = InlineTraceOptions()
    var server = _server(options^, NoPlugin())
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query("{ testString ... @defer { barrierString } }"),
        "apollo-federation-include-trace",
    )
    assert_false("extensions" in response.body, response.body)
    assert_equal(response.headers.get("cache-control").or_else(""), "no-store")


def test_batch_with_incremental_delivery() raises:
    var options = _options()
    options.allow_batched_http_requests = True
    var server = _server(options^, NoPlugin())
    var accepts: List[String] = [
        INCREMENTAL_ACCEPT,
        INCREMENTAL_ACCEPT + ", application/json",
    ]
    for ref accept in accepts:  # pragma: no branch - the list has two items
        check(
            _post(
                server,
                accept,
                "["
                + _query("{ testString ... @defer { barrierString } }")
                + "]",
            ),
            400,
            "",
            error_body(
                "Incremental delivery is not implemented for batch requests",
                "BAD_REQUEST",
            ),
        )
    # A deferred fragment that is not delivered gives a single result,
    # which needs `application/json`.
    var batch = (
        "["
        + _query("{ testString ... @defer(if: false) { barrierString } }")
        + ","
        + _query("{ testString }")
        + "]"
    )
    var response = _post(server, INCREMENTAL_ACCEPT, batch)
    check(response, 406, "", error_body(NOT_JSON, "BAD_REQUEST"))
    response = _post(server, INCREMENTAL_ACCEPT + ", application/json", batch)
    check(
        response,
        0,
        "no-store",
        (
            '[{"data":{"testString":"it works","barrierString":"we waited"}}\n,'
            '{"data":{"testString":"it works"}}\n]'
        ),
        final_newline=False,
    )


def test_execute_operation_with_defer() raises:
    var server = _server()
    var response = server.execute_operation(
        GraphQLRequest(String("{ testString ... @defer { barrierString } }"))
    )
    assert_true(response.is_incremental())
    assert_equal(
        response.to_json(),
        (
            '{"data":{"testString":"it'
            ' works"},"pending":[{"id":"0","path":[]}],"hasNext":true}'
        ),
    )
    var waker = Waker.noop()
    var payload = server.next_subsequent_payload(response, waker)
    assert_equal(
        payload.value().json,
        (
            '{"hasNext":false,"incremental":[{"id":"0","data":'
            '{"barrierString":"we waited"}}],"completed":[{"id":"0"}]}'
        ),
    )
    assert_false(payload.value().has_next)
    assert_false(server.next_subsequent_payload(response, waker))
    var single = server.execute_operation(
        GraphQLRequest(String("{ testString }"))
    )
    assert_false(single.is_incremental())
    with assert_raises(contains="not incremental"):
        _ = server.next_subsequent_payload(single, waker)


def _failing_root(mut values: Values, document: Document) raises -> Int:
    raise Error("no root")


def test_root_value_that_raises() raises:
    # The same error response, with or without incremental delivery.
    var options = _options()
    options.root_value = _failing_root
    var server = _server(options^, NoPlugin())
    var queries: List[String] = [
        "{ testString ... @defer { barrierString } }",
        "{ testString }",
    ]
    for ref query in queries:
        var response = server.execute_operation(GraphQLRequest(query))
        assert_equal(response.http.status, 500)
        assert_equal(response.errors[0].message, "no root")


def test_unknown_operation_with_defer() raises:
    var server = _server()
    var request = GraphQLRequest(
        String("query A { ... @defer { testString } }")
    )
    request.operation_name = String("B")
    var response = server.execute_operation(request^)
    assert_equal(response.http.status, 400)
    assert_equal(response.errors[0].message, 'Unknown operation named "B".')


comptime HERO_SDL = """
directive @defer(if: Boolean! = true, label: String) on FRAGMENT_SPREAD | INLINE_FRAGMENT
type Query {
  hero: Hero
}
type Hero {
  id: ID
  name: String
}
"""
"""A schema with a nested object, for the `subPath` of an entry."""


def _hero_root(mut values: Values, document: Document) raises -> Int:
    var hero = values.add_object()
    var id = values.add_string("1")
    values.add_member(hero, "id", id)
    var name = values.add_string("Luke")
    values.add_member(hero, "name", name)
    var root = values.add_object()
    values.add_member(root, "hero", hero)
    return root


def test_entry_with_sub_path_labels_and_variables() raises:
    # graphql-js `Separately emits defer fragments with varying subfields of
    # same priorities but different level of defers`, through the server.
    var options = _options()
    options.root_value = _hero_root
    var server = ApolloServer.from_type_defs(
        HERO_SDL, Resolvers(), options^, NoPlugin()
    )
    server.start()
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        (
            '{"query":"query Q($w: Boolean!) { hero { ... @defer(label:'
            ' \\"DeferID\\") { id } } ... @defer(label: \\"DeferName\\") {'
            ' hero { name @include(if: $w) } } }","variables":{"w":true}}'
        ),
    )
    assert_equal(
        body_of(server, response),
        _body(
            (
                '{"data":{"hero":{}},"pending":[{"id":"0","path":["hero"],'
                '"label":"DeferID"},{"id":"1","path":[],"label":"DeferName"}],'
                '"hasNext":true}'
            ),
            (
                '{"hasNext":false,"incremental":[{"id":"0","data":{"id":"1"}},'
                '{"id":"1","data":{"name":"Luke"},"subPath":["hero"]}],'
                '"completed":[{"id":"0"},{"id":"1"}]}'
            ),
        ),
    )


def test_other_directive_before_defer() raises:
    # A directive that is not `@defer` or `@stream` does not end the search.
    var server = _server()
    var response = server.execute_operation(
        GraphQLRequest(
            String("{ testString @include(if: true) ... @defer { failing } }")
        )
    )
    assert_true(response.is_incremental())


def test_nested_defers_and_errors_without_hooks() raises:
    # Two pending entries in a later payload, and two errors in one entry,
    # with a plugin that keeps the default hooks.
    var server = _server()
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query(
            "{ testString ... @defer { barrierString ... @defer(label:"
            ' \\"a\\") { failing again: failing } ... @defer(label: \\"b\\")'
            " { nonNull } } }"
        ),
    )
    comptime BOOM = '{"message":"boom","locations":[{"line":1,"column":'
    comptime CODE = '"extensions":{"code":"INTERNAL_SERVER_ERROR"}}'
    assert_equal(
        body_of(server, response),
        _body(
            (
                '{"data":{"testString":"it works"},"pending":[{"id":"0",'
                '"path":[]}],"hasNext":true}'
            ),
            '{"hasNext":false,"pending":[{"id":"1","path":[],"label":"a"},'
            + '{"id":"2","path":[],"label":"b"}],"incremental":[{"id":"0",'
            + '"data":{"barrierString":"we waited"}},{"id":"1","data":'
            + '{"failing":null,"again":null},"errors":['
            + BOOM
            + '66}],"path":["failing"],'
            + CODE
            + ","
            + BOOM
            + '74}],"path":["again"],'
            + CODE
            + ']}],"completed":[{"id":"0"},{"id":"1"},{"id":"2","errors":['
            + BOOM
            + '116}],"path":["nonNull"],'
            + CODE
            + "]}]}",
        ),
    )


def _false(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    return values.add_bool(False)


def test_has_next_does_not_come_from_the_data() raises:
    # An alias `hasNext` in `data` does not end the body.
    var resolvers = Resolvers()
    resolvers.field("Query", "flag", _false)
    resolvers.field("Query", "testString", test_string)
    var server = ApolloServer.from_type_defs(
        (
            "directive @defer(if: Boolean! = true, label: String) on"
            " FRAGMENT_SPREAD | INLINE_FRAGMENT type Query { flag: Boolean"
            " testString: String }"
        ),
        resolvers^,
        _options(),
        NoPlugin(),
    )
    server.start()
    var response = _post(
        server,
        INCREMENTAL_ACCEPT,
        _query("{ hasNext: flag ... @defer { testString } }"),
    )
    var body = body_of(server, response)
    assert_true('{"data":{"hasNext":false}' in body, body)
    assert_equal(body.find("\r\n-----\r\n").or_else(-1), body.byte_length() - 9)
    assert_true("it works" in body, body)


comptime _ABORTED = (
    '{"message":"The request was aborted before it finished.","extensions":'
    '{"code":"REQUEST_ABORTED"}}'
)


struct _Aborts(ServerPlugin):
    """Aborts the signal of the request in one hook."""

    var controller: AbortController
    var at: String
    var log: List[String]

    def __init__(out self, at: String):
        self.controller = AbortController()
        self.at = at
        self.log = List[String]()

    def _hook(mut self, name: String):
        self.log.append(name)
        if name == self.at:
            self.controller.abort()

    def did_resolve_source(mut self, mut ctx: GraphQLRequestContext) raises:
        self._hook("didResolveSource")

    def parsing_did_end(
        mut self, mut ctx: GraphQLRequestContext, error: Optional[ServerError]
    ) raises:
        self._hook("parsingDidEnd")

    def did_resolve_operation(
        mut self, mut ctx: GraphQLRequestContext
    ) raises ServerError:
        self._hook("didResolveOperation")

    def execution_did_end(
        mut self, mut ctx: GraphQLRequestContext, error: Optional[ServerError]
    ) raises:
        self._hook("executionDidEnd" + ("(error)" if error else ""))

    def did_encounter_subsequent_errors(
        mut self, errors: List[ServerError]
    ) raises:
        self._hook("didEncounterSubsequentErrors")

    def will_send_subsequent_payload(
        mut self, mut payload: SubsequentPayload
    ) raises:
        self._hook("willSendSubsequentPayload")


def _with_signal(
    mut server: ApolloServer[_Aborts], query: String
) raises -> HTTPGraphQLResponse:
    var headers: List[String] = [
        "content-type",
        "application/json",
        "accept",
        INCREMENTAL_ACCEPT + ", application/json",
    ]
    var request = http_request("POST", "", headers, _query(query))
    request.signal = server.plugin.controller.signal()
    return server.execute_http_graphql_request(request^)


def test_abort_before_the_execution() raises:
    for at in ["didResolveSource", "parsingDidEnd", "didResolveOperation"]:
        var server = _server(_options(), _Aborts(String(at)))
        var response = _with_signal(server, "{ testString }")
        assert_equal(response.status, 500)
        assert_equal(response.body, '{"errors":[' + _ABORTED + "]}\n")
        assert_equal(
            server.plugin.log[len(server.plugin.log) - 1],
            "executionDidEnd(error)" if at
            == "didResolveOperation" else String(at),
        )


def test_signal_that_does_not_abort() raises:
    var server = _server(_options(), _Aborts(""))
    var response = _with_signal(server, "{ testString }")
    assert_equal(response.body, '{"data":{"testString":"it works"}}\n')
    response = _with_signal(server, "{ ... @defer { testString } }")
    assert_true("it works" in body_of(server, response))


def test_abort_completes_what_is_pending() raises:
    # Upstream `completePendingOnAbort`. The deferred fragment completes,
    # and its two streams are pending when the request aborts.
    var server = _server(_options(), _Aborts(""))
    var response = _with_signal(
        server,
        (
            "{ testStrings @stream ... @defer { barrierString a: testStrings"
            " @stream } }"
        ),
    )
    var chunks = response.chunks.value()
    var out = List[UInt8]()
    _ = server.poll_chunk(chunks, out)
    var first = String(unsafe_from_utf8=out)
    assert_true("we waited" in first, first)
    server.plugin.controller.abort()
    server.plugin.log.clear()
    out.clear()
    _ = server.poll_chunk(chunks, out)
    assert_equal(
        String(unsafe_from_utf8=out),
        PART
        + '{"hasNext":false,"completed":[{"id":"1","errors":['
        + _ABORTED
        + ']},{"id":"2","errors":['
        + _ABORTED
        + "]}]}\r\n-----\r\n",
    )
    assert_equal(
        joined(server.plugin.log),
        joined(
            [
                "didEncounterSubsequentErrors",
                "didEncounterSubsequentErrors",
                "willSendSubsequentPayload",
            ]
        ),
    )
    out.clear()
    assert_equal(server.poll_chunk(chunks, out), BodyPoll.DONE)
    assert_equal(len(out), 0)


def test_streams_that_complete_in_another_order() raises:
    # The second stream has fewer items left, so it completes first. Some
    # payloads complete nothing.
    var server = _server(_options(), _Aborts(""))
    var response = _with_signal(
        server,
        "{ a: testStrings @stream b: testStrings @stream(initialCount: 2) }",
    )
    var body = body_of(server, response)
    var second = body.find('"completed":[{"id":"1"').value()
    assert_true(second < body.find('"completed":[{"id":"0"').value(), body)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
