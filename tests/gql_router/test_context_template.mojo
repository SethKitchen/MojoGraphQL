# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of the operation that sends several context groups.

Port of the `context_alias_template` tests of Hive Router
`src/query_planner/ast/operation.rs`. Upstream compares with a copy of the
syntax tree; these tests compare with the text for two groups, and parse the
text for more groups.
"""

from gql_language.parser import parse
from gql_router.ast import NONE
from gql_router.context_template import ContextAliasTemplate, FetchContext
from gql_router.fetch_step import FetchNodePathSegment, FetchRewrite
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_false, assert_true


def _compile(
    mut store: Store, document: String, names: List[String], limit: Int = 100
) -> ContextAliasTemplate:
    """Cut an operation, with some variables for each group."""
    var symbols = List[Int]()
    for name in names:
        symbols.append(store.sym(name))
    return ContextAliasTemplate.compile(store, document, limit, symbols^)


def _check(document: String, names: List[String], expected: String) raises:
    """Compare the text for two groups, and parse the text for others."""
    var store = Store()
    var template = _compile(store, document, names)
    assert_equal(template.max_groups, 100)
    assert_equal(template.operation(2), expected)
    for groups in [1, 3, 9, 10, 11, 101]:
        _ = parse(template.operation(groups))


def test_repeats_fields_variables_and_fragments_per_group() raises:
    var document = (
        "query($representations:[_Any!]!, $c:ID, $shared:Int)"
        "{_entities(representations: $representations){...F ...on T"
        " @include(if: $c){g(a: [{x: $c}], b: $shared)}}}\n\n"
        "fragment F on T {f(a: $c)}\n"
    )
    var store = Store()
    var template = _compile(store, document, ["representations", "c"])
    assert_equal(
        template.operation(2),
        (
            "query($shared:Int, $representations_0:[_Any!]!, $c_0:ID,"
            " $representations_1:[_Any!]!, $c_1:ID)"
            "{_entities_0:_entities(representations: $representations_0)"
            "{...F_0 ...on T @include(if: $c_0){g(a: [{x: $c_0}], b:"
            " $shared)}} _entities_1:_entities(representations:"
            " $representations_1){...F_1 ...on T @include(if: $c_1)"
            "{g(a: [{x: $c_1}], b: $shared)}}}\n\n"
            "fragment F_0 on T {f(a: $c_0)}\n\n\n"
            "fragment F_1 on T {f(a: $c_1)}\n"
        ),
    )
    assert_equal(template.variable(store, store.sym("c"), 1), "c_1")
    assert_equal(template.variable(store, store.sym("shared"), 1), "shared")
    assert_equal(len(template.response_keys), 1)
    assert_equal(template.response_keys[0], "_entities")
    for name in [
        "_entities_",
        "_entities",
        "_entities_x",
        "_entities_1x",
        "_entities_12345678901",
        "_entitiesx12",
        "other_1",
    ]:
        assert_equal(template.response_key(name)[0], NONE)
        assert_equal(template.response_key(name)[1], NONE)
    assert_equal(template.response_key("_entities_12")[0], 0)
    assert_equal(template.response_key("_entities_12")[1], 12)
    var many = template.operation(40)
    _ = parse(many)
    assert_true("_entities_39:_entities(representations: $represent" in many)
    assert_true("fragment F_39 on T {f(a: $c_39)}" in many)


def test_generated_variables_must_not_collide() raises:
    for shared in ["__context_0_0", "representations_0", "representations_17"]:
        var document = String("query($representations:[_Any!]!, $__context_0:")
        document += "String, $" + shared + ":Int){_entities(representations:"
        document += " $representations){...on T{f(a: $__context_0, b: $"
        document += shared + ")}}}"
        var store = Store()
        var template = _compile(
            store, document, ["representations", "__context_0"]
        )
        assert_equal(template.max_groups, 1)
        assert_equal(len(template.response_keys), 0)


def test_one_group_needs_no_template() raises:
    var store = Store()
    var template = _compile(store, "query($r:Int){a(x: $r)}", ["r"], limit=1)
    assert_equal(template.max_groups, 1)
    assert_equal(len(template.group_variables), 0)


def test_names_in_strings_stay() raises:
    _check(
        (
            "query($r:[_Any!]!, $c:ID){_entities(representations: $r){...on T"
            '{f(a: $c, s: "$c _entities_0 ...F \\" $r", t: "")}}}'
        ),
        ["r", "c"],
        (
            "query($r_0:[_Any!]!, $c_0:ID, $r_1:[_Any!]!, $c_1:ID)"
            "{_entities_0:_entities(representations: $r_0){...on T{f(a: $c_0,"
            ' s: "$c _entities_0 ...F \\" $r", t: "")}}'
            " _entities_1:_entities(representations: $r_1){...on T{f(a: $c_1,"
            ' s: "$c _entities_0 ...F \\" $r", t: "")}}}'
        ),
    )


def test_defaults_directives_and_fragments() raises:
    _check(
        (
            'query($r:[_Any!]!, $c:In={a: [1, {b: "x)", c: [[]]}]},'
            ' $s:In={x: ["(", {y: 2}]}){_entities(representations: $r)'
            "{...F @include(if: $c) ...on T @skip(if: $c){g(a: [{x: $c, y:"
            " [$c, {z: $s}]}], b: $s) @dir(a: {b: [$c]})}}}\n"
            "fragment F on T @dir(a: $c) {f(a: $c) ...G}\n"
            "fragment G on T {h(b: $c, d: $s)}"
        ),
        ["r", "c"],
        (
            'query($s:In={x: ["(", {y: 2}]}, $r_0:[_Any!]!, $c_0:In={a: [1,'
            ' {b: "x)", c: [[]]}]}, $r_1:[_Any!]!, $c_1:In={a: [1, {b: "x)",'
            " c: [[]]}]}){_entities_0:_entities(representations: $r_0)"
            "{...F_0 @include(if: $c_0) ...on T @skip(if: $c_0){g(a: [{x:"
            " $c_0, y: [$c_0, {z: $s}]}], b: $s) @dir(a: {b: [$c_0]})}}"
            " _entities_1:_entities(representations: $r_1)"
            "{...F_1 @include(if: $c_1) ...on T @skip(if: $c_1){g(a: [{x:"
            " $c_1, y: [$c_1, {z: $s}]}], b: $s) @dir(a: {b: [$c_1]})}}}\n"
            "fragment F_0 on T @dir(a: $c_0) {f(a: $c_0) ...G_0}\n"
            "fragment G_0 on T {h(b: $c_0, d: $s)}\n"
            "fragment F_1 on T @dir(a: $c_1) {f(a: $c_1) ...G_1}\n"
            "fragment G_1 on T {h(b: $c_1, d: $s)}"
        ),
    )


def test_several_top_level_fields_and_aliases() raises:
    _check(
        (
            "query($r:[_Any!]!, $s:[_Any!]!){a: _entities(representations:"
            " $r){...on T{x}} _entities(representations: $s){__typename}}"
        ),
        ["r", "s"],
        (
            "query($r_0:[_Any!]!, $s_0:[_Any!]!, $r_1:[_Any!]!,"
            " $s_1:[_Any!]!){a_0: _entities(representations: $r_0){...on"
            " T{x}} _entities_0:_entities(representations: $s_0)"
            "{__typename} a_1: _entities(representations:"
            " $r_1){...on T{x}} _entities_1:_entities(representations:"
            " $s_1){__typename}}"
        ),
    )


def test_a_directive_on_a_top_level_field() raises:
    _check(
        (
            "query($r:[_Any!]!, $c:Int, $c_x:Int){_entities("
            "representations: $r) @include(if: $c) {...on T{x}}}"
        ),
        ["r"],
        (
            "query($c:Int, $c_x:Int, $r_0:[_Any!]!, $r_1:[_Any!]!)"
            "{_entities_0:_entities(representations: $r_0) @include(if: $c)"
            " {...on T{x}} _entities_1:_entities(representations: $r_1)"
            " @include(if: $c) {...on T{x}}}"
        ),
    )


def test_names_that_only_start_like_a_copy() raises:
    var store = Store()
    # `$cat` and `$c_x` are not copies of `$c`.
    var template = _compile(
        store,
        "query($c:Int, $cat:Int, $c_x:Int){_entities(a: $c, b: $cat){x}}",
        ["c"],
    )
    assert_equal(template.max_groups, 100)
    assert_equal(template.response_key("_entities_7")[1], 7)
    # A character that sorts before the digits.
    assert_equal(template.response_key("_entities_-7")[1], NONE)
    # The empty template has no fields.
    assert_equal(ContextAliasTemplate().response_key("_entities_7")[0], NONE)


def _rewrite(name: String, mut store: Store) -> FetchRewrite:
    """Make a rewrite that copies a field to a variable."""
    return FetchRewrite(
        False,
        [FetchNodePathSegment(True, store.sym(name), NONE)],
        store.sym("v"),
    )


def test_context_equality() raises:
    var store = Store()
    var empty = FetchContext()
    assert_true(empty.is_empty())
    var one = FetchContext()
    one.variables.append(store.sym("v"))
    assert_false(one.is_empty())
    assert_true(one.equals(one))
    assert_false(one.equals(empty))
    var other = FetchContext()
    other.variables.append(store.sym("w"))
    assert_false(one.equals(other))
    var with_rewrite = one.copy()
    with_rewrite.rewrites.append(_rewrite("a", store))
    assert_false(one.equals(with_rewrite))
    var with_other = one.copy()
    with_other.rewrites.append(_rewrite("b", store))
    assert_false(with_rewrite.equals(with_other))
    assert_true(with_rewrite.equals(with_rewrite))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
