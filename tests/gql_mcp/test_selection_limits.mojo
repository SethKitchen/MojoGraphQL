# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The limits on the selections that the tree shaker and the output schema
walker follow.

From the upstream tests in `src/operations/operation.rs`. The chains have
2,000 fragments, not 20,000: both are far over the limit of 200 levels.
"""

from gql_mcp.selection_limits import (
    MAX_FRAGMENTS_FOLLOWED,
    SelectionLimitError,
    SelectionLimits,
)
from gql_mcp.tool import MutationMode
from gql_schema.build import build_schema
from _large_operations import fragment_chain, fragment_fan_out, nested
from _operation_fixtures import make_operation
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime _TREE = (
    "interface T { l: T r: T secret: String }"
    + " type Query implements T { l: T r: T secret: String }"
)
comptime _USER = (
    "type Query { me: User } type User { id: ID name: String best: User"
    + ' friends("Page size" first: Int): Conn }'
    + " type Conn { edges: [Edge] } type Edge { node: User }"
)
comptime _UNION = (
    "union U = A | B type Query { u: U }"
    + ' type A { u("Page size" first: Int): U secret: String }'
    + " type B { secret: String }"
)


def _load(sdl: String, source: String, output: Bool) raises -> String:
    """`loads`, or the error of an operation."""
    var schema = build_schema(sdl)
    try:
        _ = make_operation(
            source, schema, MutationMode.ALL, enable_output_schema=output
        )
    except e:
        return String(e)
    return "loads"


def _both(sdl: String, source: String) raises -> String:
    """The result without an output schema; it is the same with one."""
    var result = _load(sdl, source, False)
    assert_equal(_load(sdl, source, True), result)
    return result^


def _over(error: SelectionLimitError) -> String:
    return "Operation Q: " + String(error)


def test_operation_over_selection_limits_is_rejected() raises:
    assert_equal(
        _both(_TREE, "query Q { l { ...F } } fragment F on T { l { ...F } }"),
        _over(SelectionLimitError.FRAGMENT_CYCLE),
    )
    assert_equal(
        _both(_TREE, fragment_chain(2_000, "secret")),
        _over(SelectionLimitError.TOO_DEEP),
    )
    assert_equal(
        _both(_TREE, fragment_fan_out(40, "secret")),
        _over(SelectionLimitError.TOO_LARGE),
    )
    # typed_inline_fragment_fan_out
    assert_equal(
        _both(
            _TREE,
            fragment_fan_out(
                40, "secret", "... on T { l { ", "... on T { r { ", " } }"
            ),
        ),
        _over(SelectionLimitError.TOO_LARGE),
    )
    # nested_fields
    assert_equal(
        _both(_TREE, nested(200, "l { ", "} ")),
        _over(SelectionLimitError.TOO_DEEP),
    )


def _in_untyped(source: String) -> String:
    """The operation with its first spread in an untyped fragment."""
    var from_brace = source.find("}").or_else(0) + 1
    return "query Q { ... { ...F0 } }" + source[byte=from_brace:]


def test_limits_under_an_untyped_inline_fragment() raises:
    # The tree shaker does not follow these fragments, so the walk of the
    # output schema gives the error.
    assert_equal(
        _load(
            _TREE,
            "query Q { ... { l { ...F } } } fragment F on T { l { ...F } }",
            True,
        ),
        _over(SelectionLimitError.TOO_DEEP),
    )
    assert_equal(
        _load(_TREE, _in_untyped(fragment_chain(2_000, "secret")), True),
        _over(SelectionLimitError.TOO_DEEP),
    )
    assert_equal(
        _load(_TREE, _in_untyped(fragment_fan_out(16, "secret")), True),
        _over(SelectionLimitError.TOO_LARGE),
    )


def test_operation_with_nested_fields_on_union_is_rejected() raises:
    assert_equal(
        _load(
            (
                "union U = A | B type A { u: U } type B { u: U }"
                " type Query { u: U }"
            ),
            nested(16, "u { ", "} ", "__typename"),
            False,
        ),
        _over(SelectionLimitError.TOO_LARGE),
    )


def _user_chain(spreads: Int, open: String, close: String) -> String:
    """`spreads` fragments on `User`; each spreads the next one."""
    var out = String("query Q { me { ...F0 } }")
    var index = 1
    while index < spreads:
        out += " fragment F" + String(index - 1) + " on User { id name "
        out += open + "...F" + String(index) + " " + close + "}"
        index += 1
    return out + " fragment F" + String(spreads - 1) + " on User { id name }"


def test_operation_with_nested_fragments_loads() raises:
    var apart = "friends { edges { node { "
    assert_equal(_both(_USER, _user_chain(7, apart, "} } } ")), "loads")
    assert_equal(_both(_USER, _user_chain(50, apart, "} } } ")), "loads")
    assert_equal(_both(_USER, _user_chain(13, "best { ", "} ")), "loads")


def test_operation_with_nested_inline_fragments_loads() raises:
    var tree = "l { ... on T { "
    var member = "u { ... on A { "
    assert_equal(_both(_TREE, nested(13, tree, "} } ")), "loads")
    assert_equal(_both(_TREE, nested(60, tree, "} } ")), "loads")
    assert_equal(_both(_UNION, nested(13, member, "} } ")), "loads")
    assert_equal(_both(_UNION, nested(40, member, "} } ")), "loads")


def _union_at(members: Int, positions: Int) raises -> String:
    """The result for a union of some types that is selected many times."""
    var names = List[String]()
    var types = String()
    for index in range(members):
        names.append("M" + String(index))
        types += " type M" + String(index) + " { id: ID }"
    var fields = String()
    for index in range(positions):
        fields += "a" + String(index) + ": u { __typename } "
    return _load(
        "union U = "
        + String(" | ").join(names)
        + " type Query { u: U }"
        + types,
        "query Q { " + fields + "}",
        False,
    )


def test_operation_selecting_a_union_many_times_loads() raises:
    assert_equal(_union_at(10, 1_001), "loads")
    assert_equal(_union_at(30, 334), "loads")
    assert_equal(_union_at(300, 34), "loads")


def _size_description(sdl: String, source: String) raises -> String:
    var operation = make_operation(
        source, build_schema(sdl), enable_output_schema=False
    )
    ref input = operation.tool.input_schema
    var properties = input.find(input.root, "properties")
    var size = input.find(properties, "size")
    return input.text(input.find(size, "description"))


def test_variable_description_under_nested_fragment_appears_once() raises:
    assert_equal(
        _size_description(
            _USER,
            (
                "query Q($size: Int) { me { ...F } } fragment F on User { best"
                " { ...G } } fragment G on User { friends(first: $size) {"
                " edges { node { id } } } }"
            ),
        ),
        "Page size",
    )
    # variable_description_in_fragment_on_union_member_appears_once
    assert_equal(
        _size_description(
            _UNION,
            (
                "query Q($size: Int) { u { ... on A { u(first: $size) {"
                " __typename } } } }"
            ),
        ),
        "Page size",
    )


def test_operation_at_depth_limit_loads() raises:
    assert_equal(_both(_TREE, nested(199, "l { ", "} ")), "loads")


def test_reused_fragment_without_cycle_loads() raises:
    var operation = make_operation(
        (
            "query Q { l { ...F } r { ...F } } fragment F on T { secret l {"
            " ...G } r { ...G } } fragment G on T { secret }"
        ),
        build_schema(_TREE),
    )
    assert_equal(
        operation.tool.description.value(),
        """The returned value is optional and has type `T`
---
The returned value is optional and has type `T`
---
interface T {
  l: T
  r: T
  secret: String
}
""",
    )


def test_selection_limits_keep_the_first_error() raises:
    var limits = SelectionLimits()
    limits.fragments_followed = MAX_FRAGMENTS_FOLLOWED - 1
    assert_true(limits.follow_fragment())
    assert_true(limits.enter())
    limits.leave()
    limits.check()
    assert_false(limits.follow_fragment())
    assert_false(limits.follow_fragment())
    assert_false(limits.enter())
    assert_true(limits.error.value() == SelectionLimitError.TOO_LARGE)


def test_error_messages() raises:
    assert_equal(
        String(SelectionLimitError.TOO_DEEP),
        "fields and fragments nest more than 200 levels deep",
    )
    assert_equal(
        String(SelectionLimitError.TOO_LARGE),
        "fragments are followed more than 10000 times",
    )
    assert_equal(
        String(SelectionLimitError.FRAGMENT_CYCLE), "fragments form a cycle"
    )
    assert_true(SelectionLimitError.FRAGMENT_CYCLE.is_valid())
    assert_false(SelectionLimitError(3).is_valid())


def test_private_operation_is_rejected_before_the_schema_walk() raises:
    assert_equal(
        _both(_TREE, fragment_chain(2_000, "secret @private")),
        (
            "Operation Q: @private is not supported when fields and fragments"
            " nest more than 200 levels deep"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
