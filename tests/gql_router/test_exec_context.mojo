# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.
"""Tests of fetches whose arguments come from `@fromContext`.

Port of the cases of hive-router 0.6.2 `executor/execution/context.rs` and
of the context cases of `executor/execution/plan.rs`. The subgraphs answer
in the same process, in the order of their requests.
"""

from _fixtures import context_basic
from gql_json.parser import parse as parse_json
from gql_json.value import NO_NODE, JsonDocument
from gql_json.writer import stringify
from gql_router.ast import NONE
from gql_router.context_template import ContextAliasTemplate, FetchContext
from gql_router.exec_context import (
    ContextGroups,
    Representations,
    unalias_response,
)
from gql_router.exec_http import SubgraphHttpResponse, SubgraphTransport
from gql_router.exec_subgraph_response import (
    read_subgraph_response,
)
from gql_router.fetch_step import (
    FetchNodePathSegment,
    FetchRewrite,
    QueryPlannerOptions,
)
from gql_router.exec_variables import CoerceVariablesPayload
from gql_router.graphql_error import ErrorSegmentKind, GraphQLError
from gql_router.plan_conditions import ConditionGroup
from gql_router.pipeline import Router, RouterSchema
from gql_router.schema_metadata import PossibleTypes
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_true


struct Script(SubgraphTransport):
    """Answers each subgraph request with the next body."""

    var bodies: List[String]
    var asked: List[String]
    var at: Int

    def __init__(out self, var bodies: List[String]):
        self.bodies = bodies^
        self.asked = List[String]()
        self.at = 0

    def start(mut self, subgraph: String, query: String, body: List[UInt8]):
        self.asked.append(String(unsafe_from_utf8=Span(body)))

    def finish(mut self) -> SubgraphHttpResponse:
        var body = List[UInt8](self.bodies[self.at].as_bytes())
        self.at += 1
        return SubgraphHttpResponse(200, "application/json", body^)


@fieldwise_init
struct Run(Movable):
    """The requests to the subgraphs and the response of one operation."""

    var asked: List[String]
    var body: String


def _run(
    query: String, var bodies: List[String], limit: Int = NONE
) raises -> Run:
    var options = QueryPlannerOptions(False, limit)
    var router = Router(
        RouterSchema(context_basic.sdl(), options), Script(bodies^)
    )
    var response = router.execute(
        query, None, JsonDocument(), NO_NODE, False, True
    )
    return Run(
        router.executor.transport.asked.copy(),
        String(unsafe_from_utf8=response.body),
    )


def _variables(request: String) -> String:
    """Return the text from the variables of a request on."""
    var at = request.find('"variables":').or_else(0)
    return String(request[byte = at : request.byte_length()])


comptime USERS = (
    '{"data":{"users":[{"__typename":"User","currency":"USD","txs":['
    + '{"__typename":"Transaction","id":"1"},'
    + '{"__typename":"Transaction","id":"2"}]},'
    + '{"__typename":"User","currency":"EUR","txs":['
    + '{"__typename":"Transaction","id":"1"},null]},'
    + '{"__typename":"User","currency":"USD","txs":['
    + '{"__typename":"Transaction","id":"1"}]}]}}'
)
"""Three users: two with one currency, and one with another."""

comptime QUERY = "{ users { txs { amount } } }"


def test_groups_go_in_one_request() raises:
    var run = _run(
        QUERY,
        [
            USERS,
            '{"data":{"_entities_0":[{"amount":1},{"amount":2}],'
            + '"_entities_1":[{"amount":3}]},"errors":[{"message":"m",'
            + '"path":["_entities_1",0,"amount"]}]}',
        ],
    )
    assert_equal(len(run.asked), 2)
    var variables = _variables(run.asked[1])
    assert_true('"__context_0_0":"USD"' in variables, variables)
    assert_true('"__context_0_1":"EUR"' in variables, variables)
    # Each transaction goes once for each currency.
    assert_true(
        '"representations_0":[{"__typename":"Transaction","id":"1"},'
        + '{"__typename":"Transaction","id":"2"}]'
        in variables,
        variables,
    )
    assert_true(
        '"representations_1":[{"__typename":"Transaction","id":"1"}]'
        in variables,
        variables,
    )
    assert_true(
        run.body.startswith(
            '{"data":{"users":[{"txs":[{"amount":1},{"amount":2}]},'
            + '{"txs":[{"amount":3},null]},{"txs":[{"amount":1}]}]},"errors":['
        ),
        run.body,
    )
    assert_true('"path":["users",1,"txs",0,"amount"]' in run.body, run.body)


def test_one_value_needs_no_alias() raises:
    var run = _run(
        QUERY,
        [
            '{"data":{"users":[{"__typename":"User","currency":null,"txs":['
            + '{"__typename":"Transaction","id":"1"}]}]}}',
            '{"data":{"_entities":[{"amount":1}]}}',
        ],
    )
    var variables = _variables(run.asked[1])
    assert_true('"__context_0":null' in variables, variables)
    assert_equal(run.body, '{"data":{"users":[{"txs":[{"amount":1}]}]}}')


def test_an_alias_limit_of_one_sends_a_request_for_each_group() raises:
    var run = _run(
        QUERY,
        [
            USERS,
            '{"data":{"_entities":[{"amount":1},{"amount":2}]}}',
            '{"data":{"_entities":[{"amount":3}]}}',
        ],
        1,
    )
    assert_equal(len(run.asked), 3)
    assert_true('"__context_0":"USD"' in run.asked[1], run.asked[1])
    assert_true('"__context_0":"EUR"' in run.asked[2], run.asked[2])
    assert_equal(
        run.body,
        '{"data":{"users":[{"txs":[{"amount":1},{"amount":2}]},'
        + '{"txs":[{"amount":3},null]},{"txs":[{"amount":1}]}]}}',
    )


def test_no_entity_sends_no_request() raises:
    var run = _run(QUERY, ['{"data":{"users":null}}'])
    assert_equal(len(run.asked), 1)
    assert_equal(run.body, '{"data":{"users":null}}')


comptime TWO = "{ users { txs { amount } } secondUsers { txs { amount } } }"


def _users(currencies: List[String]) -> String:
    """Return a list of users with one transaction each."""
    var out = List[String]()
    for currency in currencies:
        out.append(
            '{"__typename":"User","currency":"'
            + currency
            + '","txs":[{"__typename":"Transaction","id":"1"}]}'
        )
    return "[" + String(",").join(out) + "]"


def _two(first: List[String], second: List[String]) -> String:
    """Return the response of the first fetch of `TWO`."""
    return (
        '{"data":{"users":'
        + _users(first)
        + ',"secondUsers":'
        + _users(second)
        + "}}"
    )


def test_a_batch_sends_the_groups_of_each_alias() raises:
    var run = _run(
        TWO,
        [
            _two(["USD", "EUR"], ["GBP"]),
            '{"data":{"_e0_0":[{"amount":3}],"_e1_0":[{"amount":1}],'
            + '"_e0_1":[],"_e1_1":[{"amount":2}]}}',
        ],
    )
    assert_equal(len(run.asked), 2)
    assert_equal(
        run.body,
        '{"data":{"users":[{"txs":[{"amount":1}]},{"txs":[{"amount":2}]}],'
        + '"secondUsers":[{"txs":[{"amount":3}]}]}}',
    )


def test_a_batch_with_an_alias_that_has_no_entity() raises:
    var run = _run(
        TWO,
        [
            _two(["USD"], List[String]()),
            '{"data":{"_e0":[],"_e1":[{"amount":1}]}}',
        ],
    )
    assert_equal(len(run.asked), 2)
    # The operation declares the variables of the empty alias too.
    var variables = _variables(run.asked[1])
    assert_true('"__context_1":null' in variables, variables)
    assert_true('"__context_0":"USD"' in variables, variables)
    assert_equal(
        run.body,
        '{"data":{"users":[{"txs":[{"amount":1}]}],"secondUsers":[]}}',
    )


def test_a_batch_with_no_entity_sends_no_request() raises:
    var run = _run(TWO, [_two(List[String](), List[String]())])
    assert_equal(len(run.asked), 1)
    assert_equal(run.body, '{"data":{"users":[],"secondUsers":[]}}')


def test_a_transaction_without_its_key_has_no_entity() raises:
    # The currency makes a group, but nothing goes in it.
    var run = _run(
        QUERY,
        [
            '{"data":{"users":[{"__typename":"User","currency":"USD","txs":['
            + '{"__typename":"Transaction"}]}]}}'
        ],
    )
    assert_equal(len(run.asked), 1)
    assert_equal(run.body, '{"data":{"users":[{"txs":[{"amount":null}]}]}}')


def _run_changed(shared: Bool) raises -> Run:
    """Run `TWO` with a changed plan. The first alias has the context variable
    of the second one, or it has no context and `$on` is not true."""
    var router = Router(
        RouterSchema(context_basic.sdl()),
        Script(
            [
                _two(["EUR"], ["USD"]),
                '{"data":{"_e0":[{"amount":3}],"_e1":[{"amount":1}]}}',
            ]
        ),
    )
    _ = router.execute(TWO, None, JsonDocument(), NO_NODE, False, True)
    router.executor.transport.asked.clear()
    router.executor.transport.at = 0
    ref plan = router.slots[0].plan
    ref batch = plan.batches[plan.nodes[plan.nodes[plan.node].nodes[1]].fetch]
    if shared:
        batch.aliases[0].context = batch.aliases[1].context.copy()
    else:
        batch.aliases[0].context = FetchContext()
        var group = ConditionGroup()
        _ = group.add(
            router.schema.planner.store,
            NONE,
            router.schema.planner.store.sym("on"),
        )
        batch.aliases[0].run_if = [group^]
    var output = router.executor.execute(
        router.schema.planner.store,
        plan,
        router.schema.metadata,
        router.schema.keys,
        CoerceVariablesPayload(),
        router.slots[0].projection,
        router.slots[0].root_type_name,
        JsonDocument(),
        NO_NODE,
        List[GraphQLError](),
    )
    return Run(
        router.executor.transport.asked.copy(),
        String(unsafe_from_utf8=output^.take_body()),
    )


def test_aliases_with_one_variable_or_none() raises:
    var shared = _run_changed(True)
    assert_equal(_variables(shared.asked[1]).count('"__context_0"'), 1)
    var alone = _run_changed(False)
    assert_equal(
        _variables(alone.asked[1]),
        '"variables":{"__batch_reps_0":[],"__context_0":"EUR",'
        + '"__batch_reps_1":[{"__typename":"Transaction","id":"1"}]}}',
    )


def _key(mut store: Store, name: String) -> FetchNodePathSegment:
    return FetchNodePathSegment(True, store.sym(name), NONE)


def test_the_value_of_a_context() raises:
    var store = Store()
    var value = store.sym("v")
    var context = FetchContext()
    context.variables.append(value)
    context.rewrites.append(
        FetchRewrite(
            False,
            [
                FetchNodePathSegment.parent(),
                _key(store, "list"),
                _key(store, "x"),
            ],
            value,
        )
    )
    var arena = parse_json(
        '{"a":{"list":[{"x":1},{"y":2},null]},"b":{"list":3},"c":{}}'
    )
    var a = arena.find(arena.root, "a")
    var b = arena.find(arena.root, "b")
    var c = arena.find(arena.root, "c")
    var groups = ContextGroups(context)
    var types = PossibleTypes()
    assert_equal(groups.resolve(store, types, arena, c, [arena.root, a]), 0)
    assert_equal(groups.resolve(store, types, arena, c, [arena.root, a]), 0)
    # No value, an object without the field, and no parent give null.
    assert_equal(groups.resolve(store, types, arena, c, [b]), 1)
    assert_equal(groups.resolve(store, types, arena, c, [c]), 1)
    assert_equal(groups.resolve(store, types, arena, c, List[Int]()), 1)
    assert_equal(
        String(unsafe_from_utf8=Span(groups.values[0][0])), "[1,null,null]"
    )
    assert_equal(String(unsafe_from_utf8=Span(groups.values[1][0])), "null")


def _context(
    store: Store, var path: List[FetchNodePathSegment]
) -> FetchContext:
    """Return a context with one variable and one path."""
    var context = FetchContext()
    context.variables.append(0)
    context.rewrites.append(FetchRewrite(False, path^, 0))
    return context^


def test_a_context_path_can_have_a_type_or_only_parents() raises:
    var store = Store()
    var user = store.type_set([store.sym("User")])
    var arena = parse_json(
        '{"a":{"__typename":"User","x":1},"b":{"__typename":"Org","x":2},'
        + '"c":{"x":3}}'
    )
    var types = PossibleTypes()
    # The path starts at the entity itself.
    var typed = ContextGroups(
        _context(
            store, [FetchNodePathSegment(False, NONE, user), _key(store, "x")]
        )
    )
    var none = List[Int]()
    for name in ["a", "b", "c"]:
        _ = typed.resolve(
            store, types, arena, arena.find(arena.root, name), none
        )
    assert_equal(len(typed.values), 2)
    assert_equal(String(unsafe_from_utf8=Span(typed.values[0][0])), "1")
    assert_equal(String(unsafe_from_utf8=Span(typed.values[1][0])), "null")
    # The parent itself.
    var whole = ContextGroups(_context(store, [FetchNodePathSegment.parent()]))
    _ = whole.resolve(
        store, types, arena, arena.root, [arena.find(arena.root, "c")]
    )
    assert_equal(String(unsafe_from_utf8=Span(whole.values[0][0])), '{"x":3}')


def test_a_rewrite_only_sets_its_own_variable() raises:
    var store = Store()
    var context = FetchContext()
    for name in ["x", "y"]:
        context.variables.append(store.sym("v_" + name))
        context.rewrites.append(
            FetchRewrite(False, [_key(store, name)], store.sym("v_" + name))
        )
    var arena = parse_json('{"x":1,"y":2}')
    var groups = ContextGroups(context)
    var none = List[Int]()
    assert_equal(
        groups.resolve(store, PossibleTypes(), arena, arena.root, none), 0
    )
    assert_equal(String(unsafe_from_utf8=Span(groups.values[0][0])), "1")
    assert_equal(String(unsafe_from_utf8=Span(groups.values[0][1])), "2")


def test_an_alias_without_a_context_has_one_group() raises:
    # The other alias of the batch has the context.
    var store = Store()
    var groups = ContextGroups(FetchContext())
    var arena = parse_json('{"a":{"id":1},"b":{"id":2}}')
    for name in ["a", "b"]:
        assert_equal(
            groups.resolve(
                store,
                PossibleTypes(),
                arena,
                arena.find(arena.root, name),
                List[Int](),
            ),
            0,
        )
    assert_equal(len(groups.values), 1)


def test_a_variable_without_a_rewrite_is_null() raises:
    var context = FetchContext()
    context.variables.append(0)
    var groups = ContextGroups(context)
    var arena = parse_json("{}")
    assert_equal(
        groups.resolve(
            Store(), PossibleTypes(), arena, arena.root, List[Int]()
        ),
        0,
    )
    assert_equal(String(unsafe_from_utf8=Span(groups.values[0][0])), "null")


def test_many_representations_use_a_dictionary() raises:
    var reps = Representations()
    for index in range(40):
        assert_equal(reps.find(UInt64(index)), -1)
        reps.add(UInt64(index))
    assert_true(Bool(reps.index))
    for index in range(40):
        assert_equal(reps.find(UInt64(index)), index)
    assert_equal(String(unsafe_from_utf8=Span(reps.array())), "[]")


def _unalias(text: String, var counts: List[List[Int]]) raises -> String:
    """Return the data and the error paths of a joined response."""
    var store = Store()
    var template = ContextAliasTemplate.compile(
        store,
        "query($r:[_Any!]!){_entities(representations: $r){__typename}}",
        100,
        [store.sym("r")],
    )
    var arena = JsonDocument()
    var response = read_subgraph_response(arena, List[UInt8](text.as_bytes()))
    unalias_response(arena, response, template, counts)
    var out = String()
    if response.data != NO_NODE:
        out = stringify(arena, response.data)
    for ref error in response.errors:
        out += " "
        for segment in error.path.segments:
            out += "/"
            if segment.kind == ErrorSegmentKind.INDEX:
                out += String(segment.index)
            else:
                out += segment.field
        if not error.has_path:
            out += "-"
    return out


def test_the_groups_of_a_response_are_joined() raises:
    # A missing entity is null, and an extra one goes away.
    assert_equal(
        _unalias(
            '{"data":{"_entities_0":[{"a":1}],"_entities_1":[{"a":2},'
            + '{"a":3}],"_entities_2":4}}',
            [[2, 1, 1]],
        ),
        '{"_entities":[{"a":1},null,{"a":2},null]}',
    )
    # A group with no list has null entities, and other data stays.
    assert_equal(
        _unalias('{"data":{"_entities_1":[{"a":2}]}}', [[1, 1]]),
        '{"_entities":[null,{"a":2}]}',
    )
    assert_equal(_unalias('{"data":3}', [[1]]), "3")


def _error_paths(paths: String) raises -> String:
    var text = String('{"data":null,"errors":[')
    var first = True
    for path in paths.split(" "):
        if not first:
            text += ","
        first = False
        text += '{"message":"m"'
        if path != "-":
            text += ',"path":' + String(path)
        text += "}"
    return _unalias(text + "]}", [[2, 1]])


def test_the_error_paths_of_the_groups() raises:
    # An index goes on after the groups before it. An index past the group
    # drops the path. Other paths stay. `data: null` is read as no data.
    assert_equal(
        _error_paths(
            '["_entities_0",1,"a"] ["_entities_1",0] ["_entities_1",1]'
            + ' ["_entities_1"] ["_entities_1","a"] ["_entities_2",0]'
            + ' ["other",0] [0] -'
        ),
        " /_entities/1/a /_entities/2 - /_entities /_entities/a"
        + " /_entities_2/0 /other/0 /0 -",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
