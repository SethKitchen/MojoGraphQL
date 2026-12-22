# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the errors of `build_subgraph_schema`.

`@apollo/subgraph` 2.17.1 ships no tests. The expected messages come from
`@apollo/subgraph` 2.17.1 itself, run in Node.js with the same SDL.
"""

from std.testing import TestSuite, assert_equal
from _helpers import build_error


def test_more_than_one_federation_link() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.9") @link(url: "https://specs.apollo.dev/federation/v2.8", import: ["@key"])
type Query { a: Int }"""
        ),
        """Schema links the federation specification more than once. Only a single @link to https://specs.apollo.dev/federation is allowed, found:
\t@link(url: "https://specs.apollo.dev/federation/v2.9")
\t@link(url: "https://specs.apollo.dev/federation/v2.8", import: ["@key"])""",
    )


def test_more_than_one_connect_link() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/v0.1") @link(url: "https://specs.apollo.dev/connect/v0.2", import: [{name: "@connect", as: "@c"}])
type Query { a: Int }"""
        ),
        """Schema links the connect specification more than once. Only a single @link to https://specs.apollo.dev/connect is allowed, found:
\t@link(url: "https://specs.apollo.dev/connect/v0.1")
\t@link(url: "https://specs.apollo.dev/connect/v0.2", import: [{name: "@connect", as: "@c"}])""",
    )


def test_federation_versions_that_are_not_supported() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.16")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.16". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v1.0")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v1.0". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v3.0")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v3.0". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.x")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.x". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.-1")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.-1". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v.3")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v.3". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.3.1")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.3.1". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.9/")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.9/". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.99999999999999999999")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/v2.99999999999999999999". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/2.3")
type Query { a: Int }"""
        ),
        """Unsupported federation version linked from "https://specs.apollo.dev/federation/2.3". Expected a URL of the form https://specs.apollo.dev/federation/v2.x, up to v2.15.""",
    )


def test_connect_versions_that_are_not_supported() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/v0.5")
type Query { a: Int }"""
        ),
        """Unsupported connect version linked from "https://specs.apollo.dev/connect/v0.5". Expected a URL of the form https://specs.apollo.dev/connect/v0.x, from v0.1 up to v0.4.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/v0.0")
type Query { a: Int }"""
        ),
        """Unsupported connect version linked from "https://specs.apollo.dev/connect/v0.0". Expected a URL of the form https://specs.apollo.dev/connect/v0.x, from v0.1 up to v0.4.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/v1.0")
type Query { a: Int }"""
        ),
        """Unsupported connect version linked from "https://specs.apollo.dev/connect/v1.0". Expected a URL of the form https://specs.apollo.dev/connect/v0.x, from v0.1 up to v0.4.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/x")
type Query { a: Int }"""
        ),
        """Unsupported connect version linked from "https://specs.apollo.dev/connect/x". Expected a URL of the form https://specs.apollo.dev/connect/v0.x, from v0.1 up to v0.4.""",
    )


def test_imports_of_unknown_elements() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: ["@cost"])
type Query { a: Int }"""
        ),
        """Cannot import "@cost": it is not part of the federation specification v2.5.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: ["Nope", "@nope"])
type Query { a: Int }"""
        ),
        """Cannot import "Nope": it is not part of the federation specification v2.0.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/connect/v0.3", import: ["@nope"])
type Query { a: Int }"""
        ),
        """Cannot import "@nope": it is not part of the connect specification v0.3.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/link/v1.0", import: ["@nope"])
type Query { a: Int }"""
        ),
        """Cannot import "@nope": it is not part of the link specification v1.0.""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/link/xx", import: ["@nope"])
type Query { a: Int }"""
        ),
        """Cannot import "@nope": it is not part of the link specification.""",
    )


def test_malformed_imports() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: "@key")
type Query { a: Int }"""
        ),
        """Invalid @link import "@key". Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{as: "@key"}])
type Query { a: Int }"""
        ),
        """Invalid @link import {as: "@key"}. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{name: "@key", as: 5}])
type Query { a: Int }"""
        ),
        """Invalid @link import {name: "@key", as: 5}. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{name: 5}])
type Query { a: Int }"""
        ),
        """Invalid @link import {name: 5}. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [5])
type Query { a: Int }"""
        ),
        """Invalid @link import 5. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{}])
type Query { a: Int }"""
        ),
        """Invalid @link import {}. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.5", import: [{name: ""}])
type Query { a: Int }"""
        ),
        """Invalid @link import {name: ""}. Imports must be a string ("@key") or an object with a name and an optional alias ({ name: "@key", as: "@primaryKey" }).""",
    )


def test_unknown_types_and_directives() raises:
    assert_equal(
        build_error("""type Query { a: Nope b: Nope2 }"""),
        """Unknown type "Nope".

Unknown type "Nope2".""",
    )
    assert_equal(
        build_error("""type Query { a: Int @nope }"""),
        """Unknown directive "@nope".""",
    )
    assert_equal(
        build_error("""type A @kye(fields: "id") { id: ID }"""),
        """Unknown directive "@kye".""",
    )
    assert_equal(
        build_error("""type A @inaccessible { id: ID }"""),
        """Unknown directive "@inaccessible".""",
    )
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.3", import: ["@key"])
type A @shareable { id: ID }"""
        ),
        """Unknown directive "@shareable".""",
    )


def test_duplicate_definitions() raises:
    assert_equal(
        build_error("""type Query { a: Int } type Query { c: Int }"""),
        """There can be only one type named "Query".""",
    )
    assert_equal(
        build_error(
            """directive @foo on OBJECT directive @foo on OBJECT type Query { a: Int }"""
        ),
        """There can be only one directive named "@foo".""",
    )
    assert_equal(
        build_error(
            """schema { query: Query } schema { query: Query } type Query { a: Int }"""
        ),
        """Must provide only one schema definition.

There can be only one query type in schema.""",
    )


def test_an_imported_directive_loses_its_other_names() raises:
    assert_equal(
        build_error(
            """extend schema @link(url: "https://specs.apollo.dev/federation/v2.0", import: [{ name: "@key", as: "@primaryKey" }])
type Query { t: T }
type T @key(fields: "id") { id: ID! }"""
        ),
        """Unknown directive "@key".""",
    )


def test_errors_of_the_schema_validation() raises:
    # The SDL errors come first. The schema errors have a blank line between
    # them.
    assert_equal(
        build_error(
            """type Query { a: Int } input In { a: Query } interface X { q: Int } type Y implements X { r: Int }"""
        ),
        """The type of In.a must be Input Type but got: Query.

Interface field X.q expected but Y does not provide it.""",
    )
    assert_equal(
        build_error("""type Query { a: Int @nope } input In { a: Query }"""),
        """Unknown directive "@nope".""",
    )
    assert_equal(
        build_error(
            """interface I { id: ID } type T implements I { x: Int } type Query { t: T }"""
        ),
        """Interface field I.id expected but T does not provide it.""",
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
