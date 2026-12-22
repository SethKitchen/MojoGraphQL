# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the satisfiability of an object field that an `@interfaceObject`
type gives to the interface of the object.

Upstream has no tests in its npm package. The expected results are those of
Hive Federation Composition v0.30.0 `composeServices` in Node.js on the same
subgraphs.
Hive repeats a message. This port reports it once.
"""

from _harness import sg
from gql_composition.error_code import ErrorCode
from gql_composition.satisfiability import satisfiability_errors
from gql_composition.validate import Subgraph
from std.testing import TestSuite, assert_equal, assert_true


def _expect(subgraphs: List[Subgraph], expected: List[String]) raises:
    """Check the satisfiability messages, in any order."""
    var result = satisfiability_errors(subgraphs)
    var messages = List[String]()
    for ref error in result:
        assert_equal(error.code, ErrorCode.SATISFIABILITY_ERROR)
        messages.append(error.message)
    for ref message in expected:
        var found = False
        for ref item in messages:
            if item == message:
                found = True
        assert_true(found, message)
    assert_equal(len(messages), len(expected))


def test_an_object_uses_a_field_of_its_interface_object() raises:
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\ntype Query { user: User'
                    " }\ninterface Node { id: ID! }\ntype User implements Node"
                    " { id: ID! @shareable name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@shareable", "@external"])\n'
                    'type Node @key(fields: "id") @interfaceObject { id: ID! '
                    "name: String @shareable }"
                ),
            ),
        ],
        [],
    )


def test_a_key_that_is_not_resolvable_cannot_reach_an_interface_object() raises:
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\ntype Query { user: User'
                    " }\ninterface Node { id: ID! }\ntype User implements Node"
                    " { id: ID! @shareable name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@shareable", "@external"])\n'
                    'type Node @key(fields: "id", resolvable: false) '
                    "@interfaceObject { id: ID! name: String @shareable }"
                ),
            ),
        ],
        [
            (
                "The following supergraph API query:\n"
                "{\n"
                "  u {\n"
                "    name\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "c":\n'
                '  - cannot find field "User.name".\n'
                '  - cannot move to subgraph "a", which has field "User.name", '
                'because type "User" has no @key defined in subgraph "a".'
            ),
        ],
    )


def test_a_missing_key_field_cannot_reach_an_interface_object() raises:
    # Hive also lists the `@key` of subgraph "b", which has the interface
    # object.
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\ntype Query { user: User'
                    " }\ninterface Node { id: ID! }\ntype User implements Node"
                    " { id: ID! @shareable name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@shareable", "@external"])\n'
                    'type Node @key(fields: "code") @interfaceObject { id: ID! '
                    "code: ID! name: String @shareable }"
                ),
            ),
            sg(
                "d",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"])\ninterface Node @key(fields: "code") { code:'
                    ' ID! }\ntype User implements Node @key(fields: "code") {'
                    " code: ID! }"
                ),
            ),
        ],
        [
            (
                "The following supergraph API query:\n"
                "{\n"
                "  user {\n"
                "    code\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "a":\n'
                '  - cannot find field "User.code".\n'
                '  - cannot move to subgraph "d" using @key(fields: "code") of '
                '"User", the key field(s) cannot be resolved from subgraph "a".'
            ),
            (
                "The following supergraph API query:\n"
                "{\n"
                "  u {\n"
                "    name\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "c":\n'
                '  - cannot find field "User.name".\n'
                '  - cannot move to subgraph "a", which has field "User.name", '
                'because type "User" has no @key defined in subgraph "a".\n'
                '  - cannot move to subgraph "d" using @key(fields: "code") of '
                '"User", the key field(s) cannot be resolved from subgraph "c".'
            ),
            (
                "The following supergraph API query:\n"
                "{\n"
                "  u {\n"
                "    code\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "c":\n'
                '  - cannot find field "User.code".\n'
                '  - cannot move to subgraph "d" using @key(fields: "code") of '
                '"User", the key field(s) cannot be resolved from subgraph "c".'
            ),
        ],
    )


def test_another_interface_object_does_not_give_the_field() raises:
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\ntype Query { user: User'
                    " }\ninterface Node { id: ID! }\ntype User implements Node"
                    " { id: ID! @shareable name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable"])\ntype Node'
                    ' @key(fields: "id") @interfaceObject { id: ID! }\ntype'
                    ' Other @key(fields: "id") @interfaceObject { id: ID! name:'
                    " String }"
                ),
            ),
            sg(
                "d",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    'interface Other @key(fields: "id") { id: ID! }\n'
                    'type Thing implements Other @key(fields: "id") { id: ID! }'
                ),
            ),
        ],
        [
            (
                "The following supergraph API query:\n"
                "{\n"
                "  u {\n"
                "    name\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "c":\n'
                '  - cannot find field "User.name".\n'
                '  - cannot move to subgraph "a", which has field "User.name", '
                'because type "User" has no @key defined in subgraph "a".'
            ),
        ],
    )


def test_an_external_interface_object_field_does_not_resolve() raises:
    # Hive also reports `User.size`, because it checks the `@requires` of the
    # interface object field, and it adds the reason of subgraph "b". See the
    # differences in `gql_composition.satisfiability`.
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\ntype Query { user: User'
                    " }\ninterface Node { id: ID! }\ntype User implements Node"
                    " { id: ID! @shareable name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@external",'
                    ' "@requires"])\ntype Node @key(fields: "id")'
                    " @interfaceObject { id: ID! name: String @external size:"
                    ' Int @requires(fields: "name") }'
                ),
            ),
        ],
        [
            (
                "The following supergraph API query:\n"
                "{\n"
                "  u {\n"
                "    name\n"
                "  }\n"
                "}\n"
                "cannot be satisfied by the subgraphs because:\n"
                '- from subgraph "c":\n'
                '  - cannot find field "User.name".\n'
                '  - cannot move to subgraph "a", which has field "User.name", '
                'because type "User" has no @key defined in subgraph "a".'
            ),
        ],
    )


def test_a_nested_field_of_an_interface_object_can_be_provided() raises:
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { user: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable pet: Pet "
                    "@shareable }\n"
                    'type Pet @key(fields: "id") { id: ID! name: String '
                    "@shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@shareable", "@external", '
                    '"@provides"])\n'
                    'type Node @key(fields: "id") @interfaceObject { id: ID! '
                    'pet: Pet @shareable @provides(fields: "name") }\n'
                    'type Pet @key(fields: "id", resolvable: false) { id: ID! '
                    "name: String @external }"
                ),
            ),
        ],
        [],
    )


def test_requires_can_use_an_object_from_an_interface_object() raises:
    _expect(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { user: User }\n"
                    "interface Node { id: ID! }\n"
                    "type User implements Node { id: ID! @shareable pet: Pet "
                    "@shareable }\n"
                    "type Pet { name: String @shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@shareable"])\n'
                    'type Node @key(fields: "id") @interfaceObject { id: ID! '
                    "pet: Pet @shareable }\n"
                    "type Pet { name: String @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable", "@external", "@requires"])\n'
                    "type Query { u: User }\n"
                    "interface Node { id: ID! }\n"
                    'type User implements Node @key(fields: "id") { id: ID! '
                    "@shareable pet: Pet @external size: Int @requires(fields: "
                    '"pet { name }") }\n'
                    "type Pet { name: String @external }"
                ),
            ),
        ],
        [],
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
