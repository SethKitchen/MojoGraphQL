# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the fields of interfaces and `@interfaceObject` types: `@override`,
`@shareable`, `@provides`, `@join__field` and the interface keys.

Upstream has no tests in its npm package. The expected results are those of
Hive Federation Composition v0.30.0 `composeServices` in Node.js on the same
subgraphs.
"""

from _harness import check, check_definitions, sg
from std.testing import TestSuite


def test_an_interface_does_not_have_the_fields_of_its_interface() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { a: J }\n"
                    "interface I { f: Int }\n"
                    "interface J implements I { f: Int }\n"
                    "type T implements I & J { f: Int k: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { b: Int }\n"
                    "interface I { k: Int }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { c: Int }\n"
                    "interface I { f: Int }\n"
                    "interface J implements I { f: Int }"
                ),
            ),
        ],
        [
            (
                '[INTERFACE_FIELD_NO_IMPLEM] Interface field "I.k" is declared '
                'in subgraph "b" but type "J", which implements "I" only in '
                'subgraphs "a" and "c" does not have field "k".'
            ),
        ],
    )


def test_override_on_an_interface_object() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! f: Int}\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@override"])\ntype I'
                    ' @key(fields: "id") @interfaceObject { id: ID! f: Int'
                    ' @override(from: "a") }'
                ),
            ),
        ],
        [
            (
                "[OVERRIDE_COLLISION_WITH_ANOTHER_DIRECTIVE] [b] @override is "
                "not yet supported on fields of @interfaceObject types: cannot "
                'be used on field "I.f" on subgraph "b".'
            ),
        ],
    )


def test_override_on_an_extended_interface_object() raises:
    # Each definition needs `@interfaceObject`.
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! f: Int}\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@override"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID! }\n'
                    'extend type I { f: Int @override(from: "a") }'
                ),
            ),
        ],
        [
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true,'
                " extension: true) {\n  id: ID!\n  f: Int @join__field(graph:"
                ' A) @join__field(graph: B, override: "a")\n}'
            ),
        ],
    )


def test_override_with_a_label_on_an_extended_interface_object() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.7", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! f: Int }\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.7", import: '
                    '["@key", "@interfaceObject", "@override"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID! }\n'
                    'extend type I { f: Int @override(from: "a", label: '
                    '"percent(1)") }'
                ),
            ),
        ],
        [
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true,'
                " extension: true) {\n  id: ID!\n  f: Int @join__field(graph:"
                ' A) @join__field(graph: B, override: "a")\n}'
            ),
        ],
    )


def test_shareable_interface_objects() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! }\n'
                    'type T implements I @key(fields: "id") { id: ID!  }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable"])\ntype I'
                    ' @key(fields: "id") @interfaceObject @shareable { id: ID!'
                    " f: Int }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable"])\ntype I'
                    ' @key(fields: "id") @interfaceObject { id: ID! f: Int'
                    " @shareable }"
                ),
            ),
        ],
        [
            (
                'type T implements I @join__type(graph: A, key: "id") '
                '@join__implements(graph: A, interface: "I") {\n'
                "  id: ID!\n"
                "  f: Int @join__field\n"
                "}"
            ),
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true)'
                ' @join__type(graph: C, key: "id", isInterfaceObject: true) {\n'
                "  id: ID!\n  f: Int @join__field(graph: B) @join__field(graph:"
                " C)\n}"
            ),
        ],
    )


def test_interface_objects_share_a_field_of_the_object() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! }\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int '
                    "@shareable }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject"])\ntype I @key(fields: "id")'
                    " @interfaceObject { id: ID! f: Int }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable"])\ntype I'
                    ' @key(fields: "id") @interfaceObject { id: ID! f: Int'
                    " @shareable }"
                ),
            ),
        ],
        [
            (
                '[INVALID_FIELD_SHARING] Non-shareable field "I.f" is resolved'
                ' from multiple subgraphs: it is resolved from subgraphs "b"'
                ' and "c" and defined as non-shareable in subgraph "b"'
            ),
        ],
    )


def test_provides_on_an_interface_object() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! }\n'
                    'type T implements I @key(fields: "id") { id: ID!  }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@interfaceObject", "@provides", "@external"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID! u: U '
                    '@provides(fields: "n") }\n'
                    'type U @key(fields: "id") { id: ID! n: Int @external }'
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    'type U @key(fields: "id") { id: ID! n: Int }'
                ),
            ),
        ],
        [
            (
                'type U @join__type(graph: B, key: "id") @join__type(graph: C, '
                'key: "id") {\n'
                "  n: Int @join__field(graph: B, external: true) "
                "@join__field(graph: C)\n"
                "  id: ID!\n"
                "}"
            ),
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true) {\n'
                '  id: ID!\n  u: U @join__field(graph: B, provides: "n")\n}'
            ),
        ],
    )


def test_provides_makes_an_external_field_shared() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@provides", "@external"])\n'
                    'type Query { u: U @provides(fields: "n") }\n'
                    'type U @key(fields: "id") { id: ID! n: Int @external }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    'type U @key(fields: "id") { id: ID! n: Int }'
                ),
            ),
        ],
        [
            (
                'type U @join__type(graph: A, key: "id") @join__type(graph: B, '
                'key: "id") {\n'
                "  n: Int @join__field(graph: A, external: true) "
                "@join__field(graph: B)\n"
                "  id: ID!\n"
                "}"
            ),
        ],
    )


def test_provides_of_an_interface_object_field() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@provides", "@external",'
                    ' "@interfaceObject"])\ntype Query { i: I @provides(fields:'
                    ' "f") }\ntype I @key(fields: "id") @interfaceObject { id:'
                    " ID! f: Int @external }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    'interface I @key(fields: "id") { id: ID! f: Int }\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int }'
                ),
            ),
        ],
        [
            (
                '[INVALID_FIELD_SHARING] Non-shareable field "T.f" is resolved'
                ' from multiple subgraphs: it is resolved from subgraphs "b"'
                ' and "a" (through @interfaceObject field "I.f") and defined as'
                ' non-shareable in subgraph "b"'
            ),
        ],
    )


def test_interface_fields_keep_their_metadata() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@external"])\ntype Query { a: I }\ninterface I'
                    ' @key(fields: "id") { id: ID! f: Int! @external }\ntype T'
                    ' implements I @key(fields: "id") { id: ID! f: Int! }'
                ),
            ),
            sg(
                "b",
                (
                    "interface I { id: ID! f: Int! @external }\n"
                    "type Query { b: Int }"
                ),
            ),
        ],
        [
            (
                'interface I @join__type(graph: A, key: "id")'
                " @join__type(graph: B) {\n  id: ID!\n  f: Int!\n}"
            ),
        ],
    )


def test_an_interface_with_two_keys_reports_the_resolvable_one() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"])\ntype Query { a: I }\ninterface I @key(fields:'
                    ' "id", resolvable: false) @key(fields: "n") { id: ID! n:'
                    ' Int }\ntype T implements I @key(fields: "id")'
                    ' @key(fields: "n") { id: ID! n: Int }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { b: I }\n"
                    'interface I @key(fields: "n") { id: ID! n: Int }\n'
                    'type S implements I @key(fields: "n") { id: ID! n: Int }'
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"])\ntype Query { c: I }\ninterface I @key(fields:'
                    ' "id", resolvable: false) { id: ID! }'
                ),
            ),
            sg(
                "d",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.2", import: '
                    '["@key"])\n'
                    "type Query { d: Int }\n"
                    'type R @key(fields: "id") { id: ID! }'
                ),
            ),
        ],
        [
            (
                "[INTERFACE_KEY_MISSING_IMPLEMENTATION_TYPE] [a] Interface type"
                ' "I" has a resolvable key (@key(fields: "n")) in subgraph "a"'
                " but that subgraph is missing some of the supergraph"
                ' implementation types of "I". Subgraph "a" should define type'
                ' "S" (and have it implement "I").'
            ),
            (
                "[INTERFACE_KEY_MISSING_IMPLEMENTATION_TYPE] [b] Interface type"
                ' "I" has a resolvable key (@key(fields: "n")) in subgraph "b"'
                " but that subgraph is missing some of the supergraph"
                ' implementation types of "I". Subgraph "b" should define type'
                ' "T" (and have it implement "I").'
            ),
        ],
    )


def test_a_type_and_a_directive_can_have_one_name() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "directive @User on FIELD_DEFINITION\n"
                    "directive @oneOf on INPUT_OBJECT\n"
                    "type User { id: ID @User }\n"
                    "type Query { a: User }"
                ),
            ),
        ],
        [
            "type User @join__type(graph: A) {\n  id: ID\n}",
            "type Query @join__type(graph: A) {\n  a: User\n}",
        ],
    )


def test_interface_objects_with_different_arguments() raises:
    # An argument that one subgraph does not have is not in the supergraph.
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! }\n'
                    'type T implements I @key(fields: "id") { id: ID! }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable", "@external",'
                    ' "@requires"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID!'
                    " f(x: Int, y: Int): Int @shareable }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable", "@external",'
                    ' "@requires"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID!'
                    " f(x: Int): Int @shareable }"
                ),
            ),
        ],
        [
            (
                'type T implements I @join__type(graph: A, key: "id")'
                ' @join__implements(graph: A, interface: "I") {\n'
                "  id: ID!\n  f(x: Int): Int @join__field\n}"
            ),
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true)'
                ' @join__type(graph: C, key: "id", isInterfaceObject: true)'
                " {\n  id: ID!\n  f(x: Int): Int @join__field(graph: B)"
                " @join__field(graph: C)\n}"
            ),
        ],
    )


def test_an_external_field_of_an_interface_object() raises:
    # Only the subgraph `a` resolves `T.f`, so it needs no `@shareable`.
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@shareable"])\n'
                    "type Query { a: I }\n"
                    'interface I @key(fields: "id") { id: ID! f: Int }\n'
                    'type T implements I @key(fields: "id") { id: ID! f: Int }'
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key", "@interfaceObject", "@shareable", "@external",'
                    ' "@requires"])\n'
                    'type I @key(fields: "id") @interfaceObject { id: ID!'
                    ' f: Int @external g: Int @requires(fields: "f") }'
                ),
            ),
        ],
        [
            (
                'type T implements I @join__type(graph: A, key: "id")'
                ' @join__implements(graph: A, interface: "I") {\n'
                "  id: ID!\n  f: Int\n  g: Int @join__field\n}"
            ),
            (
                'interface I @join__type(graph: A, key: "id")'
                ' @join__type(graph: B, key: "id", isInterfaceObject: true)'
                " {\n  id: ID!\n  f: Int @join__field(graph: A)"
                " @join__field(graph: B, external: true)\n  g: Int"
                ' @join__field(graph: B, requires: "f")\n}'
            ),
        ],
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
