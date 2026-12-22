# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""`selects_private_fields`: which operations have a private field, and the
limits on an operation that uses `@private`.

From the upstream tests in `src/operations/private_fields.rs`. The tests of
the response filter are not ported, because the filter is not in phase 1.
"""

from gql_language.ast import Role
from gql_language.parser import parse
from gql_mcp.private_fields import (
    LONG_NAME_BYTES,
    MANY_DIRECTIVES,
    MAX_DEPTH,
    MAX_SELECTIONS,
    PrivateFieldsError,
    selects_private_fields,
)
from _large_operations import fragment_chain, fragment_fan_out, nested
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _selects(query: String) raises -> String:
    """`True`, `False` or the error of an operation."""
    var document = parse(query)
    var operation = document.definitions()[0]
    try:
        return String(
            selects_private_fields(
                document, document.child(operation, Role.SELECTION_SET)
            )
        )
    except e:
        return String(e)


def test_private_fields_are_found() raises:
    assert_equal(_selects("query Q { fieldA fieldB }"), "False")
    assert_equal(_selects("query Q { a b @private c }"), "True")
    assert_equal(_selects("query Q { u { name email @private } }"), "True")
    assert_equal(_selects("query Q { u @private { name } }"), "True")
    assert_equal(_selects("query Q { my: b @x @private }"), "True")
    assert_equal(_selects("query Q { ... on Query { b @private } }"), "True")
    assert_equal(
        _selects("query Q { ...F ...F } fragment F on Query { b @private }"),
        "True",
    )
    # The private field is in a fragment that the operation does not reach.
    assert_equal(
        _selects("query Q { a ...G } fragment F on Query { b @private }"),
        "False",
    )


def test_cyclic_fragments_are_rejected() raises:
    var cycle = String(PrivateFieldsError.FRAGMENT_CYCLE)
    assert_equal(
        _selects(
            "query Q { ...A } fragment A on Query { ...B fieldA @private }"
            " fragment B on Query { ...A fieldB }"
        ),
        cycle,
    )
    assert_equal(
        _selects(
            "query Q { me { ...U } } fragment U on User { ssn @private"
            " friend { ...U } }"
        ),
        cycle,
    )
    # cyclic_fragments_without_private_fields_are_ignored
    assert_equal(
        _selects(
            "query Q { ...A } fragment A on Query { ...B fieldA }"
            " fragment B on Query { ...A fieldB }"
        ),
        "False",
    )


def test_depth_limit() raises:
    var too_deep = String(PrivateFieldsError.TOO_DEEP)
    var leaf = "secret @private"
    assert_equal(_selects(fragment_chain(MAX_DEPTH - 2, leaf)), "True")
    assert_equal(_selects(fragment_chain(MAX_DEPTH - 1, leaf)), too_deep)
    assert_equal(_selects(fragment_chain(5_000, leaf)), too_deep)
    assert_equal(_selects(nested(MAX_DEPTH - 1, "a { ", "} ", leaf)), "True")
    assert_equal(_selects(nested(MAX_DEPTH, "a { ", "} ", leaf)), too_deep)


def test_selection_limit() raises:
    var too_large = String(PrivateFieldsError.TOO_LARGE)
    var leaf = "secret @private"
    assert_equal(_selects(fragment_fan_out(14, leaf)), "True")
    assert_equal(_selects(fragment_fan_out(15, leaf)), too_large)
    assert_equal(_selects(fragment_fan_out(40, leaf)), too_large)
    # limits_do_not_apply_without_private_fields
    assert_equal(_selects(fragment_chain(5_000, "secret")), "False")
    assert_equal(_selects(fragment_fan_out(40, "secret")), "False")


def test_flat_fields_at_the_selection_limit() raises:
    var fields = String(" f") * (MAX_SELECTIONS - 1)
    assert_equal(_selects("query Q { s @private" + fields + " }"), "True")
    assert_equal(
        _selects("query Q { s @private f" + fields + " }"),
        String(PrivateFieldsError.TOO_LARGE),
    )


def _in_a_fan_out(leaf: String) raises -> String:
    """The result for a leaf that is visited 16,384 times."""
    return _selects(fragment_fan_out(14, leaf, "", "", ""))


def test_oversized_selections_count_extra() raises:
    var too_large = String(PrivateFieldsError.TOO_LARGE)
    assert_equal(
        _in_a_fan_out(String("a") * (LONG_NAME_BYTES - 1) + " @private"),
        "True",
    )
    assert_equal(_in_a_fan_out(String("a") * 100_000 + " @private"), too_large)
    assert_equal(
        _in_a_fan_out(String("a") * 100_000 + ": b @private"), too_large
    )
    assert_equal(
        _in_a_fan_out(
            "a" + String(" @x") * (MANY_DIRECTIVES - 1) + " b @private"
        ),
        "True",
    )
    assert_equal(
        _in_a_fan_out("a" + String(" @x") * 10_000 + " b @private"), too_large
    )


def test_error_messages() raises:
    assert_equal(
        String(PrivateFieldsError.TOO_DEEP),
        (
            "@private is not supported when fields and fragments nest more"
            " than 200 levels deep"
        ),
    )
    assert_equal(
        String(PrivateFieldsError.TOO_LARGE),
        (
            "@private is not supported when fragments expand to more than"
            " 100000 selections"
        ),
    )
    assert_equal(
        String(PrivateFieldsError.FRAGMENT_CYCLE),
        "@private is not supported when fragments form a cycle",
    )
    assert_true(PrivateFieldsError.FRAGMENT_CYCLE.is_valid())
    assert_false(PrivateFieldsError(3).is_valid())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
