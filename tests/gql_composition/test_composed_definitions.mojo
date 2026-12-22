# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `ComposedDirectiveDefinitionRule` and
`DeprecatedInterfaceFieldImplementationRule`.

Upstream has no tests in its npm package. The expected results are those of
Hive Federation Composition v0.30.0 `composeServices` in Node.js on the same
subgraphs.
"""

from _harness import check, check_definitions, sg
from std.testing import TestSuite


def test_the_latest_feature_defines_a_composed_directive() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.0", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@x")\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.1", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { b: Int }"
                ),
            ),
        ],
        [
            (
                "[DIRECTIVE_COMPOSITION_ERROR] Core feature "
                '"https://a.dev/foo/v1.1" in subgraph "b" does not have a '
                'directive definition for "@x"'
            ),
        ],
    )


def test_two_latest_features_do_not_define_a_directive() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.0", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@x")\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.10", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { b: Int }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.10", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { c: Int }"
                ),
            ),
            sg(
                "d",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.2", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@x") @composeDirective(name: '
                    '"@y")\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { d: Int }"
                ),
            ),
        ],
        [
            (
                "[DIRECTIVE_COMPOSITION_ERROR] Core feature"
                ' "https://a.dev/foo/v1.10" in subgraphs "c" and "b" do not'
                ' have a directive definition for "@x"'
            ),
        ],
    )


def test_one_latest_feature_defines_the_directive() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.1", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@x")\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.1", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { b: Int }"
                ),
            ),
        ],
        [],
    )


def test_two_major_versions_stop_the_definition_check() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.0", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@x")\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v2.0", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { b: Int }"
                ),
            ),
            sg(
                "c",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v2.0", import: ["@x", "@y"]) '
                    '@composeDirective(name: "@y")\n'
                    "directive @y on FIELD_DEFINITION\n"
                    "type Query { c: Int }"
                ),
            ),
        ],
        [
            (
                '[DIRECTIVE_COMPOSITION_ERROR] Core feature "https://a.dev/foo"'
                " requested to be merged has major version mismatch across"
                " subgraphs"
            ),
            (
                '[DIRECTIVE_COMPOSITION_ERROR] Core feature "https://a.dev/foo"'
                " requested to be merged has major version mismatch across"
                " subgraphs"
            ),
        ],
    )


def test_only_composed_imports_need_a_definition() raises:
    check_definitions(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@composeDirective"]) @link(url: '
                    '"https://a.dev/foo/v1.0", import: ["@x", {name: "@z", as: '
                    '"@w"}, "T"]) @link(url: "https://a.dev/bar/v1.0", import: '
                    '["@b"]) @link(url: "https://a.dev/none") '
                    '@composeDirective(name: "@w")\n'
                    "directive @w on FIELD_DEFINITION\n"
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int @w @x }"
                ),
            ),
        ],
        [
            (
                'schema @link(url: "https://specs.apollo.dev/link/v1.0")'
                ' @link(url: "https://specs.apollo.dev/join/v0.3", for:'
                ' EXECUTION) @link(url: "https://a.dev/foo/v1.0", import:'
                ' [{name: "@z", as: "@w"}]) {\n  query: Query\n}'
            ),
            "type Query @join__type(graph: A) {\n  a: Int @w\n}",
        ],
    )


def test_a_deprecated_field_implements_a_field() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { a: T }\n"
                    "interface I { f: Int @deprecated g: Int }\n"
                    "interface J { h: Int }\n"
                    "type T implements I & J { f: Int @deprecated g: Int "
                    "@deprecated h: Int }\n"
                    "type U { x: Int @deprecated }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { b: Int }\n"
                    "type U { y: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_GRAPHQL] Interface field I.g is not deprecated, so "
                "implementation field T.g must not be deprecated."
            ),
        ],
    )


def test_a_deprecated_interface_field_implements_a_field() raises:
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
                    "interface J implements I { f: Int @deprecated }\n"
                    "type T implements I & J { f: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { b: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_GRAPHQL] Interface field I.f is not deprecated, so "
                "implementation field J.f must not be deprecated."
            ),
        ],
    )


def test_one_subgraph_deprecates_the_field() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { a: T }\n"
                    "interface I { g: Int }\n"
                    "type T implements I { g: Int @shareable k: Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@shareable"])\n'
                    "type Query { b: Int }\n"
                    "type T { g: Int @shareable @deprecated }"
                ),
            ),
        ],
        [
            (
                "[INVALID_GRAPHQL] Interface field I.g is not deprecated, so "
                "implementation field T.g must not be deprecated."
            ),
        ],
    )


def test_deprecated_fields_of_an_interface_and_an_object() raises:
    # The errors go with the fields, objects first.
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"])\n'
                    "type Query { a: J }\n"
                    "interface I { f: Int g: Int }\n"
                    "interface J implements I { f: Int @deprecated g: Int "
                    "@deprecated }\n"
                    "type T implements I & J { f: Int @deprecated g: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_GRAPHQL] Interface field I.f is not deprecated, so "
                "implementation field T.f must not be deprecated."
            ),
            (
                "[INVALID_GRAPHQL] Interface field I.f is not deprecated, so "
                "implementation field J.f must not be deprecated."
            ),
            (
                "[INVALID_GRAPHQL] Interface field I.g is not deprecated, so "
                "implementation field J.g must not be deprecated."
            ),
        ],
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
