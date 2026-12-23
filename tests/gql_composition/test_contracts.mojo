# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `compose_with_contracts` and the argument filter of contracts.

Upstream has no tests in its npm package. The expected results are those of
Hive Federation Composition v0.30.0 `composeServicesWithContracts` in
Node.js on the same subgraphs.
"""

from _harness import sg
from gql_composition.contract import ContractFilter, compose_with_contracts
from gql_composition.validate import Subgraph
from std.testing import TestSuite, assert_equal, assert_true

comptime _LINK = (
    'extend schema @link(url: "https://specs.apollo.dev/federation/v2.9",'
    ' import: ["@key", "@tag"])\n'
)


def _subgraphs() raises -> List[Subgraph]:
    """Return two subgraphs with tags."""
    return [
        sg(
            "shop",
            _LINK
            + """type Query {
  item(id: ID, code: ID @tag(name: "b")): Item @tag(name: "a")
  secret: Secret @tag(name: "b")
}
type Item @key(fields: "id") { id: ID! @tag(name: "a") }
type Secret { x: Int }""",
        ),
        sg(
            "stock",
            _LINK
            + """type Item @key(fields: "id") {
  id: ID! @tag(name: "a")
  count: Int
}""",
        ),
    ]


def _filter(
    var include: List[String], var exclude: List[String], remove: Bool = True
) -> ContractFilter:
    """Return a contract."""
    return ContractFilter(include^, exclude^, remove)


def test_each_contract_filters_the_supergraph() raises:
    var result = compose_with_contracts(
        _subgraphs(),
        [
            _filter(["a"], List[String]()),
            _filter(List[String](), ["b"]),
            _filter(List[String](), ["a", "b"]),
        ],
    )
    assert_equal(len(result.supergraph.errors), 0)
    assert_equal(
        result.supergraph.public_sdl,
        """type Query {
  item(id: ID, code: ID): Item
  secret: Secret
}

type Item {
  id: ID!
  count: Int
}

type Secret {
  x: Int
}""",
    )
    assert_equal(len(result.contracts), 3)
    # The argument `id` has no tag, so it uses the tag of its field. The
    # argument `code` has another tag.
    ref included = result.contracts[0]
    assert_equal(
        included.public_sdl,
        "type Query {\n  item(id: ID): Item\n}\n\ntype Item {\n  id: ID!\n}",
    )
    assert_true(
        "  item(id: ID, code: ID @inaccessible): Item"
        in included.supergraph_sdl
    )
    ref excluded = result.contracts[1]
    assert_equal(
        excluded.public_sdl,
        (
            "type Query {\n  item(id: ID): Item\n}\n\ntype Item {\n  id: ID!\n"
            "  count: Int\n}"
        ),
    )
    assert_true(
        "type Secret @join__type(graph: SHOP) @inaccessible {"
        in excluded.supergraph_sdl
    )
    # An error in one contract does not stop the others.
    ref failed = result.contracts[2]
    assert_equal(len(failed.errors), 1)
    assert_equal(
        failed.errors[0].message,
        (
            'Type "Query" is in the API schema but all of its fields are'
            " @inaccessible."
        ),
    )


def test_a_contract_can_keep_the_unreachable_types() raises:
    var result = compose_with_contracts(
        _subgraphs(), [_filter(List[String](), ["b"], False)]
    )
    ref contract = result.contracts[0]
    assert_equal(
        contract.public_sdl,
        """type Query {
  item(id: ID): Item
}

type Item {
  id: ID!
  count: Int
}

type Secret {
  x: Int
}""",
    )
    assert_true(
        "type Secret @join__type(graph: SHOP) {" in contract.supergraph_sdl
    )


def test_a_supergraph_with_errors_has_contracts_with_errors() raises:
    var result = compose_with_contracts(
        [sg("a", "type User { id: ID }")], [_filter(["a"], List[String]())]
    )
    assert_equal(len(result.supergraph.errors), 1)
    assert_equal(len(result.contracts), 1)
    assert_true(len(result.contracts[0].errors) > 0)


def test_no_contracts() raises:
    var result = compose_with_contracts(_subgraphs(), List[ContractFilter]())
    assert_equal(len(result.supergraph.errors), 0)
    assert_equal(len(result.contracts), 0)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
