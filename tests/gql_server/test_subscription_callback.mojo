# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `SubscriptionCallbackPlugin`, ported from Apollo Server 5.5.1
`src/__tests__/plugin/subscriptionCallback/subscriptionCallbackPlugin.test.ts`.
"""

from std.memory import ArcPointer
from std.testing import TestSuite, assert_equal, assert_false, assert_true
from gql_execution.subscribe import MapSourceToResponse, ResponseStream
from gql_execution.execute import ExecutionArgs, ResolveInfo, Resolvers
from gql_execution.value import Values
from gql_http.server import (
    Handler,
    Request,
    ResponseWriter,
    ServerConfig,
    start_workers,
)
from gql_http.socket import IPv4Address
from gql_http.status import Status
from gql_schema.build import build_schema
from gql_language.parser import parse
from gql_server.http_types import HTTPGraphQLHead
from gql_server.server import ApolloServer, ApolloServerOptions
from gql_server.subscription_callback import (
    _ActiveSubscription,
    _is_success,
    _now_ms,
    SubscriptionCallbackOptions,
    SubscriptionCallbackPlugin,
)
from gql_server.types import GraphQLRequest, GraphQLRequestContext
from gql_stream.poll import Event
from gql_stream.pubsub import PubSub
from gql_stream.stream import AnyStream, ListStream

comptime SDL = """
type Query { hello: String }
type Subscription {
  countdown(from: Int): Int
  failing: Int
  broken: Int
}
"""


struct CallbackHandler(Handler):
    """A mock router HTTP server that answers 204 or 404."""

    var status: Status

    def __init__(out self, status: Status = Status.NO_CONTENT):
        self.status = status

    def handle(mut self, request: Request, mut response: ResponseWriter):
        response.status = self.status


def _subscribe_countdown(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    var items: List[String] = [
        '{"countdown":2}',
        '{"countdown":1}',
    ]
    return values.add_stream(AnyStream(ListStream.of_json(items)))


def _subscribe_failing(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    var items = List[String]()
    return values.add_stream(
        AnyStream(ListStream.of_json(items, "stream exploded"))
    )


def _subscribe_broken(
    mut values: Values, source: Int, args: Int, info: ResolveInfo
) raises -> Int:
    raise Error("subscribe resolver failed")


def _worker_config() -> ServerConfig:
    var cfg = ServerConfig()
    cfg.host = IPv4Address.LOOPBACK
    cfg.port = 0
    cfg.workers = 1
    return cfg^


def _make_server() raises -> ApolloServer[SubscriptionCallbackPlugin]:
    var schema = build_schema(SDL)
    var resolvers = Resolvers()
    resolvers.subscribe("Subscription", "countdown", _subscribe_countdown)
    resolvers.subscribe("Subscription", "failing", _subscribe_failing)
    resolvers.subscribe("Subscription", "broken", _subscribe_broken)
    var cb_opts = SubscriptionCallbackOptions(0, 0)
    var plugin = SubscriptionCallbackPlugin(schema, resolvers, cb_opts)
    var server = ApolloServer(
        schema.copy(), resolvers.copy(), ApolloServerOptions(), plugin^
    )
    server.start()
    return server^


def test_subscription_callback_next_and_complete() raises:
    var pool = start_workers(
        CallbackHandler(Status.NO_CONTENT), _worker_config()
    )
    var cb_url = "http://127.0.0.1:" + String(pool.port) + "/callback"
    var server = _make_server()

    # Non-subscription operation ignores the callback plugin.
    var req_plain = GraphQLRequest(String("{ hello }"))
    var resp_plain = server.execute_operation(req_plain^)
    assert_false(resp_plain.has_errors)

    # Successful subscription handshake and next + complete events.
    var req_ok = GraphQLRequest(String("subscription { countdown }"))
    req_ok.set_extensions(
        '{"subscription":{"callbackUrl":"'
        + cb_url
        + '","subscriptionId":"sub-ok","verifier":"ver-ok","heartbeatIntervalMs":0}}'
    )
    var resp_ok = server.execute_operation(req_ok^)
    assert_false(resp_ok.has_errors)
    assert_equal(resp_ok.to_json(), '{"data":null}')
    assert_equal(
        resp_ok.http.headers.get("content-type").value(),
        "application/json; callbackSpec=1.0; charset=utf-8",
    )
    assert_equal(len(server.plugin.active), 1)
    assert_equal(server.plugin.poll(), 3)
    assert_equal(len(server.plugin.active), 0)

    # Stream that emits an error sends complete with errors.
    var req_err_stream = GraphQLRequest(String("subscription { failing }"))
    req_err_stream.set_extensions(
        '{"subscription":{"callbackUrl":"'
        + cb_url
        + '","subscriptionId":"sub-fail"}}'
    )
    var resp_err_stream = server.execute_operation(req_err_stream^)
    assert_false(resp_err_stream.has_errors)
    assert_equal(server.plugin.poll(), 1)
    assert_equal(len(server.plugin.active), 0)

    server.stop()
    assert_equal(server.plugin.poll(), 0)
    assert_equal(pool.stop(), 0)


def test_subscription_callback_errors() raises:
    var server = _make_server()

    # A subscription against an unreachable port fails the handshake check.
    var req_fail = GraphQLRequest(String("subscription { countdown }"))
    req_fail.set_extensions(
        '{"subscription":{"callbackUrl":"http://127.0.0.1:1/cb",'
        '"subscriptionId":"sub-1","verifier":"v-1","heartbeatIntervalMs":10}}'
    )
    var resp_fail = server.execute_operation(req_fail^)
    assert_true(resp_fail.has_errors)
    assert_equal(resp_fail.http.status, 500)
    assert_true("SUBSCRIPTION_HANDSHAKE_FAILED" in resp_fail.to_json())

    # A subscription resolver that throws returns the error in the response.
    var req_broken = GraphQLRequest(String("subscription { broken }"))
    req_broken.set_extensions(
        '{"subscription":{"callbackUrl":"http://127.0.0.1:1/cb",'
        '"subscriptionId":"sub-err"}}'
    )
    var resp_broken = server.execute_operation(req_broken^)
    assert_true(resp_broken.has_errors)
    assert_true("subscribe resolver failed" in resp_broken.to_json())
    server.stop()


def test_subscription_callback_helpers() raises:
    var schema = build_schema(SDL)
    var resolvers = Resolvers()
    var plugin = SubscriptionCallbackPlugin(schema, resolvers)

    assert_equal(
        plugin._check_body("id1", "ver1"),
        '{"kind":"subscription","action":"check","id":"id1","verifier":"ver1"}',
    )
    assert_equal(
        plugin._check_body("id1", ""),
        '{"kind":"subscription","action":"check","id":"id1"}',
    )
    assert_equal(
        plugin._next_body("id1", "ver1", '{"data":{"countdown":1}}'),
        '{"kind":"subscription","action":"next","id":"id1","verifier":"ver1","payload":{"data":{"countdown":1}}}',
    )
    assert_equal(
        plugin._complete_body("id1", "", None),
        '{"kind":"subscription","action":"complete","id":"id1"}',
    )
    assert_equal(
        plugin._complete_body("id1", "v", String("boom")),
        '{"kind":"subscription","action":"complete","id":"id1","verifier":"v","errors":[{"message":"boom"}]}',
    )


struct ScriptedHandler(Handler):
    """A mock router that answers with each status in turn, and then with
    the last one."""

    var statuses: List[Status]
    var next: Int

    def __init__(out self, var statuses: List[Status]):
        self.statuses = statuses^
        self.next = 0

    def handle(mut self, request: Request, mut response: ResponseWriter):
        response.status = self.statuses[self.next]
        if self.next + 1 < len(self.statuses):
            self.next += 1


def _plugin(
    options: SubscriptionCallbackOptions = SubscriptionCallbackOptions(0, 0),
) raises -> SubscriptionCallbackPlugin:
    return SubscriptionCallbackPlugin(build_schema(SDL), Resolvers(), options)


def _active(
    port: Int, heartbeat_ms: Int, last_check_ms: Int, var stream: AnyStream
) raises -> _ActiveSubscription:
    """Return a subscription with a callback URL on a local port."""
    return _ActiveSubscription(
        String("sub"),
        "http://127.0.0.1:" + String(port) + "/callback",
        String(""),
        heartbeat_ms,
        last_check_ms,
        ResponseStream(
            stream^,
            MapSourceToResponse(
                ArcPointer(build_schema(SDL)),
                ArcPointer(parse("subscription { countdown }")),
                Resolvers(),
                ExecutionArgs(),
            ),
        ),
    )


def test_a_failed_post_is_sent_again() raises:
    var pool = start_workers(
        ScriptedHandler(
            [
                Status.INTERNAL_SERVER_ERROR,
                Status.NO_CONTENT,
                Status.NOT_FOUND,
            ]
        ),
        _worker_config(),
    )
    var url = "http://127.0.0.1:" + String(pool.port) + "/callback"
    var plugin = _plugin(SubscriptionCallbackOptions(0, 1))
    assert_equal(plugin._post_callback(url.copy(), "{}"), 204)
    assert_equal(plugin._post_callback(url.copy(), "{}"), 404)
    # No server is at port 1: each attempt has no answer.
    assert_equal(plugin._post_callback("http://127.0.0.1:1/", "{}"), 0)
    assert_equal(pool.stop(), 0)


def test_the_router_ends_a_subscription() raises:
    var pool = start_workers(
        ScriptedHandler([Status.NO_CONTENT, Status.NOT_FOUND]),
        _worker_config(),
    )
    var server = _make_server()
    var request = GraphQLRequest(String("subscription { countdown }"))
    request.set_extensions(
        '{"subscription":{"callbackUrl":"http://127.0.0.1:'
        + String(pool.port)
        + '/callback","subscriptionId":"sub","verifier":1,'
        '"heartbeatIntervalMs":-1}}'
    )
    assert_false(server.execute_operation(request^).has_errors)
    # A verifier that is not a string and a negative interval are ignored.
    assert_equal(server.plugin.active[0].verifier, "")
    assert_equal(server.plugin.active[0].heartbeat_interval_ms, 0)
    # The router refuses the first `next`, so there is no second one.
    assert_equal(server.plugin.poll(), 1)
    assert_equal(len(server.plugin.active), 0)
    server.stop()
    assert_equal(pool.stop(), 0)


def test_heartbeats() raises:
    var pool = start_workers(
        ScriptedHandler([Status.NO_CONTENT, Status.NOT_FOUND]),
        _worker_config(),
    )
    var plugin = _plugin()
    var events = PubSub()
    var now = _now_ms()
    # The streams have no event. The first two have no heartbeat now: one
    # has no interval, and one has an interval that is not over.
    plugin.active.append(
        _active(pool.port, 0, now, AnyStream(events.subscribe("A")))
    )
    plugin.active.append(
        _active(pool.port, 3_600_000, now, AnyStream(events.subscribe("A")))
    )
    plugin.active.append(
        _active(
            pool.port, 60_000, now - 60_000, AnyStream(events.subscribe("A"))
        )
    )
    assert_equal(plugin.poll(), 1)
    assert_equal(len(plugin.active), 3)
    assert_equal(plugin.poll(), 0)
    # The router does not know the subscription any more.
    plugin.active[2].last_check_ms = now - 60_000
    assert_equal(plugin.poll(), 1)
    assert_equal(len(plugin.active), 2)
    assert_equal(pool.stop(), 0)


def test_requests_that_are_not_callback_subscriptions() raises:
    var plugin = _plugin()
    var request = GraphQLRequest(String("subscription { countdown }"))
    var ctx = GraphQLRequestContext(
        request^, HTTPGraphQLHead(), Values(), 0, False
    )
    assert_false(plugin.response_for_operation(ctx))
    ctx.document = ArcPointer(parse("subscription { countdown }"))
    assert_false(plugin.response_for_operation(ctx))
    ctx.operation = ctx.document.value()[].first_child(
        ctx.document.value()[].root
    )
    assert_false(plugin.response_for_operation(ctx))
    for extensions in [
        "{}",
        '{"subscription":1}',
        '{"subscription":{}}',
        '{"subscription":{"callbackUrl":1,"subscriptionId":"a"}}',
        '{"subscription":{"callbackUrl":"http://a"}}',
        '{"subscription":{"callbackUrl":"http://a","subscriptionId":1}}',
    ]:
        ctx.request.set_extensions(String(extensions))
        assert_false(plugin.response_for_operation(ctx))


def test_success_statuses() raises:
    for pair in [(0, False), (199, False), (200, True), (299, True)]:
        assert_equal(_is_success(pair[0]), pair[1])
    assert_false(_is_success(300))


def test_options_and_variables() raises:
    var options = SubscriptionCallbackOptions()
    assert_equal(options.heartbeat_interval_ms, 5000)
    assert_equal(options.max_retries, 5)
    var pool = start_workers(CallbackHandler(), _worker_config())
    var server = _make_server()
    var request = GraphQLRequest(
        String("subscription ($n: Int) { countdown(from: $n) }")
    )
    request.set_variables('{"n":2}')
    # An interval that is not a number is ignored.
    request.set_extensions(
        '{"subscription":{"callbackUrl":"http://127.0.0.1:'
        + String(pool.port)
        + '/callback","subscriptionId":"sub","heartbeatIntervalMs":"7"}}'
    )
    assert_false(server.execute_operation(request^).has_errors)
    assert_equal(server.plugin.active[0].heartbeat_interval_ms, 0)
    assert_equal(server.plugin.poll(), 3)
    server.stop()
    assert_equal(pool.stop(), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
