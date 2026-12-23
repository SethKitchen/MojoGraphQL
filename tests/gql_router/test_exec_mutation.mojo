# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.
"""Tests of a mutation whose fields run one after another.

Ports the cases of hive-router 0.6.2
`executor/execution/plan.rs` on a root field that makes the whole response
null: the fields after it do not run.
"""

from gql_json.parser import parse as parse_json
from gql_router.exec_http import SubgraphHttpResponse, SubgraphTransport
from gql_router.exec_plan import _root_response_keys
from gql_router.federation_spec import OperationKind
from gql_router.fetch_operation import FetchDocument, FragmentDefinition
from gql_router.normalize import selection_set_from_text
from gql_router.operation import OperationDefinition
from gql_router.pipeline import Router, RouterSchema
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_true

comptime SDL = """
schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.3", for: EXECUTION)
{ query: Query mutation: Mutation }
directive @join__field(graph: join__Graph, requires: join__FieldSet, provides: join__FieldSet, type: String, external: Boolean, override: String, usedOverridden: Boolean) repeatable on FIELD_DEFINITION | INPUT_FIELD_DEFINITION
directive @join__graph(name: String!, url: String!) on ENUM_VALUE
directive @join__type(graph: join__Graph!, key: join__FieldSet, extension: Boolean! = false, resolvable: Boolean! = true, isInterfaceObject: Boolean! = false) repeatable on OBJECT | INTERFACE | UNION | ENUM | INPUT_OBJECT | SCALAR
directive @link(url: String, as: String, for: link__Purpose, import: [link__Import]) repeatable on SCHEMA
scalar join__FieldSet
scalar link__Import
enum link__Purpose { SECURITY EXECUTION }
enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}
type Query @join__type(graph: A) @join__type(graph: B) {
  q: Int @join__field(graph: A)
}
type Mutation @join__type(graph: A) @join__type(graph: B) {
  strict: Int! @join__field(graph: A)
  loose: Int @join__field(graph: A)
  thing: Thing @join__field(graph: A)
  later: Int @join__field(graph: B)
  last: Int! @join__field(graph: B)
}
type Thing @join__type(graph: A, key: "id") @join__type(graph: B, key: "id") {
  id: ID!
  name: String @join__field(graph: B)
}
"""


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
        self.asked.append(subgraph)

    def finish(mut self) -> SubgraphHttpResponse:
        var body = List[UInt8](self.bodies[self.at].as_bytes())
        self.at += 1
        return SubgraphHttpResponse(200, "application/json", body^)


def _run(
    query: String, var bodies: List[String], variables: String = "{}"
) raises -> String:
    """Return the subgraphs that were asked, and the response."""
    var router = Router(RouterSchema(SDL), Script(bodies^))
    var document = parse_json(variables)
    var root = document.root
    var response = router.execute(query, None, document^, root, False, True)
    return (
        String(",").join(router.executor.transport.asked)
        + " "
        + String(unsafe_from_utf8=response.body)
    )


comptime FAILED = '{"data":null,"errors":[{"message":"no"}]}'


def test_a_null_response_stops_the_mutation() raises:
    var found = _run("mutation { strict later }", [FAILED])
    assert_true(found.startswith('a {"data":null,"errors":['), found)
    # The null field is the second one.
    found = _run(
        "mutation { later strict last }", ['{"data":{"later":1}}', FAILED]
    )
    assert_true(found.startswith('b,a {"data":null,"errors":['), found)


def test_a_null_field_does_not_stop_the_mutation() raises:
    var found = _run(
        "mutation { loose later }", [FAILED, '{"data":{"later":2}}']
    )
    assert_true(
        found.startswith('a,b {"data":{"loose":null,"later":2},"errors":['),
        found,
    )


def test_a_mutation_without_errors_runs_every_field() raises:
    assert_equal(
        _run(
            "mutation { strict later }",
            ['{"data":{"strict":1}}', '{"data":{"later":2}}'],
        ),
        'a,b {"data":{"strict":1,"later":2}}',
    )


def test_a_field_that_did_not_run_does_not_count() raises:
    # `strict` is skipped: only the entity fetch gives an error.
    var found = _run(
        "mutation($v: Boolean!) { thing { name } strict @skip(if: $v) later }",
        [
            '{"data":{"thing":{"__typename":"Thing","id":"1"}}}',
            '{"data":null,"errors":[{"message":"no"}]}',
            '{"data":{"later":2}}',
        ],
        '{"v":true}',
    )
    assert_true('"later":2' in found, found)


def test_the_root_response_keys() raises:
    var store = Store()
    var body = selection_set_from_text(store, "{ c }")
    var fragments = List[FragmentDefinition]()
    var mutation = store.sym("Mutation")
    fragments.append(FragmentDefinition(store.sym("G"), body, mutation))
    fragments.append(FragmentDefinition(store.sym("F"), body, mutation))
    var set = selection_set_from_text(
        store, "{ x: a ... on Mutation { b } ...F }"
    )
    var document = FetchDocument(
        OperationDefinition(OperationKind.MUTATION, set), fragments^
    )
    var keys = List[String]()
    _root_response_keys(store, document, document.operation.selection_set, keys)
    assert_equal(keys, ["x", "b", "c"])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
