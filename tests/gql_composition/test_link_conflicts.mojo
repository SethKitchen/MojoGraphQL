# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the name conflicts between `@link` features, and for connectors.

Upstream has no tests in its npm package. The expected results are those of
Hive Federation Composition v0.30.0 `composeServices` in Node.js on the same
subgraphs.
"""

from _harness import check, sg
from std.testing import TestSuite


def test_a_name_has_two_features() raises:
    # Two features import the same local name.
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"]) @link(url: "https://a.dev/foo/v1.0", import: '
                    '["@x"]) @link(url: "https://a.dev/bar/v1.0", import: '
                    '[{name: "@y", as: "@x"}])\n'
                    "directive @x on FIELD_DEFINITION\n"
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                '[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot import "@y" as "@x" '
                'from feature "https://a.dev/bar" since it was previously '
                'imported from feature "https://a.dev/foo". Please rename the '
                'import to avoid conflicts via "as".'
            ),
        ],
    )


def test_a_type_name_has_two_features() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"]) @link(url: "https://a.dev/foo/v1.0", import:'
                    ' ["T"]) @link(url: "https://a.dev/bar/v1.0", import:'
                    ' ["T"])\nscalar T\ntype Query { a: Int }'
                ),
            ),
        ],
        [
            (
                '[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot import "T" from '
                'feature "https://a.dev/bar" since it was previously imported '
                'from feature "https://a.dev/foo". Please rename the import to '
                'avoid conflicts via "as".'
            ),
        ],
    )


def test_two_features_have_one_namespace() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"]) @link(url: "https://a.dev/foo/v1.0", as: "z") '
                    '@link(url: "https://a.dev/bar/v1.0", as: "z")\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot link feature"
                ' https://a.dev/bar as "z" since another feature'
                ' "https://a.dev/foo" already uses that alias. Please rename'
                ' the feature to avoid conflicts via "as".'
            ),
        ],
    )


def test_a_feature_has_the_link_namespace() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"]) @link(url: "https://a.dev/foo/v1.0", as:'
                    ' "link")\ntype Query { a: Int }'
                ),
            ),
        ],
        [
            (
                "[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot link feature"
                ' https://a.dev/foo as "link" since another feature'
                ' "https://specs.apollo.dev/link" already uses that alias.'
                ' Please rename the feature to avoid conflicts via "as".'
            ),
        ],
    )


def test_an_import_has_the_name_of_a_namespace() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"]) @link(url: "https://a.dev/foo/v1.0", import: '
                    '[{name: "@q", as: "@federation"}])\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                '[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot import "@q" as'
                ' "@federation" from feature "https://a.dev/foo" since it can'
                " be confused with a namespaced name from another linked"
                ' feature "https://specs.apollo.dev/federation". Please rename'
                ' the import or feature to avoid conflicts via "as".'
            ),
        ],
    )


def test_an_import_starts_with_a_namespace() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key"]) @link(url: "https://a.dev/foo/v1.0", import: '
                    '["federation__Q"])\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_LINK_DIRECTIVE_USAGE] [a] Cannot import"
                ' "federation__Q" from feature "https://a.dev/foo" since it can'
                " be confused with a namespaced name from another linked"
                ' feature "https://specs.apollo.dev/federation". Please rename'
                ' the import or feature to avoid conflicts via "as".'
            ),
        ],
    )


def test_an_import_can_have_its_own_namespace() raises:
    # A feature can import its own name, and a link without a name has no
    # namespace.
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/link/v1.0", import: ["@link"])'
                    ' @link(url: "https://specs.apollo.dev/federation/v2.3",'
                    ' import: ["@key"]) @link(url: "https://a.dev/foo/v1.0",'
                    ' import: ["@foo", "@foo__bar"]) @link(url:'
                    ' "https://b.dev") @link(url: "https://c.dev")\ntype Query'
                    " { a: Int }"
                ),
            ),
        ],
        [],
    )


def test_tag_comes_from_two_specifications() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@tag"]) @link(url: '
                    '"https://specs.apollo.dev/tag/v0.2", as: "t", import: '
                    '["@tag"])\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                '[INVALID_LINK_DIRECTIVE_USAGE] [a] Please import "@tag" from '
                'the feature "https://specs.apollo.dev/federation" instead of '
                'using "https://specs.apollo.dev/tag" to avoid potential '
                "unexpected behavior in the future."
            ),
        ],
    )


def test_the_tag_namespace_is_a_second_tag() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@tag"]) @link(url: '
                    '"https://specs.apollo.dev/tag/v0.2")\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                '[INVALID_LINK_DIRECTIVE_USAGE] [a] Please import "@tag" from '
                'the feature "https://specs.apollo.dev/federation" instead of '
                'using "https://specs.apollo.dev/tag" to avoid potential '
                "unexpected behavior in the future."
            ),
        ],
    )


def test_inaccessible_comes_from_two_specifications() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@inaccessible"]) @link(url: '
                    '"https://specs.apollo.dev/inaccessible/v0.2")\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                "[INVALID_LINK_DIRECTIVE_USAGE] [a] Please import "
                '"@inaccessible" from the feature '
                '"https://specs.apollo.dev/federation" instead of using '
                '"https://specs.apollo.dev/inaccessible" to avoid potential '
                "unexpected behavior in the future."
            ),
        ],
    )


def test_an_own_tag_specification_is_valid() raises:
    # The federation link does not import `@tag`, or the tag specification has
    # another name.
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url:"
                    ' "https://specs.apollo.dev/federation/v2.3", import:'
                    ' ["@key"]) @link(url:'
                    ' "https://specs.apollo.dev/tag/v0.2")\ntype Query { a:'
                    " Int }"
                ),
            ),
            sg(
                "b",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.3", import: '
                    '["@key", "@tag"]) @link(url: '
                    '"https://specs.apollo.dev/tag/v0.2", as: "t")\n'
                    "type Query { b: Int }"
                ),
            ),
        ],
        [],
    )


def test_a_tag_specification_without_federation() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/link/v1.0") @link(url: '
                    '"https://specs.apollo.dev/tag/v0.2")\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            '[INVALID_GRAPHQL] [a] Unknown directive "@link".',
            '[INVALID_GRAPHQL] [a] Unknown directive "@link".',
        ],
    )


def test_connectors_are_not_supported() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.10", import: '
                    '["@key"]) @link(url: '
                    '"https://specs.apollo.dev/connect/v0.1", import: '
                    '["@connect"])\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [
            (
                "[UNSUPPORTED_FEATURE] [a] Apollo Connectors "
                "(https://specs.apollo.dev/connect/v0.1) are not yet supported."
            ),
        ],
    )


def test_connectors_before_2_10_are_a_custom_feature() raises:
    check(
        [
            sg(
                "a",
                (
                    "extend schema @link(url: "
                    '"https://specs.apollo.dev/federation/v2.9", import: '
                    '["@key"]) @link(url: '
                    '"https://specs.apollo.dev/connect/v0.1", import: '
                    '["@connect"])\n'
                    "type Query { a: Int }"
                ),
            ),
        ],
        [],
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
