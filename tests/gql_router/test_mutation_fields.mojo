# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The order of the root fields of a mutation, ported from the tests of Hive
Router `0.6.2` `query_planner/ast/normalization/mutation_fields.rs`."""

from gql_router.ast import NONE, Cond, ItemKind
from gql_router.mutation_fields import order_root_fields
from gql_router.selection_set import set_text
from gql_router.store import Store
from std.testing import TestSuite, assert_equal, assert_true


@fieldwise_init
struct _Shape(ImplicitlyCopyable, Movable):
    """One root selection: its key, its own condition, and the fragment around
    it, if any."""

    var key: Int
    """The field name, as a symbol."""
    var condition: Cond
    """The condition of the field."""
    var is_wrapped: Bool
    """Whether a fragment is around the field."""
    var wrap: Cond
    """The condition of the fragment."""


def _collect(store: Store, set: Int, on: Int, mut out: List[List[Int]]):
    """Collect the root fields as GraphQL does, with the variables that are on
    as the bits of a number.

    Each entry is a response key and the names of the leaves merged into it,
    in the order they run, as upstream `collect`.
    """
    var item = store.items[set].first
    while item != NONE:
        ref found = store.items[item]
        if (found.skip != NONE and (on >> found.skip) & 1 == 1) or (
            found.include != NONE and (on >> found.include) & 1 == 0
        ):
            item = found.next
            continue
        if found.kind == ItemKind.FRAGMENT:
            _collect(store, item, on, out)
        else:
            var at = 0
            while at < len(out) and out[at][0] != found.name:
                at += 1
            if at == len(out):
                out.append([found.name])
            var leaf = found.first
            while leaf != NONE:
                out[at].append(store.items[leaf].name)
                leaf = store.items[leaf].next
        item = found.next


def _root_set(
    mut store: Store,
    shapes: List[_Shape],
    picks: List[Int],
    leaves: List[Int],
    mutation: Int,
) -> Int:
    """Return the root set with the picked shapes."""
    var set = store.new_set()
    for index in range(len(picks)):
        var shape = shapes[picks[index]]
        var field = store.add_item(ItemKind.FIELD, shape.key)
        store.append(field, store.add_item(ItemKind.FIELD, leaves[index]))
        store.items[field].skip = shape.condition.skip
        store.items[field].include = shape.condition.include
        if shape.is_wrapped:
            var fragment = store.add_item(ItemKind.FRAGMENT, mutation)
            store.items[fragment].skip = shape.wrap.skip
            store.items[fragment].include = shape.wrap.include
            store.append(fragment, field)
            field = fragment
        store.append(set, field)
    return set


def _check_all(variables: Int, length: Int, wrapped: Bool) raises -> Int:
    """Check every list of up to `length` root selections, under every value
    of the variables: the fields run in the same order, with the same
    selections merged into each, as GraphQL runs the operation as written, as
    upstream `check_all`.

    Returns:
        The number of lists.
    """
    var store = Store()
    # The variables are the first symbols, so a symbol is also the bit.
    for name in ["x", "y", "z"]:
        _ = store.sym(name)
    var mutation = store.sym("Mutation")
    var keys: List[Int] = [store.sym("a"), store.sym("b")]
    var leaves = List[Int]()
    for index in range(length):
        leaves.append(store.sym("s" + String(index)))
    var conditions: List[Cond] = [Cond.none()]
    for variable in range(variables):
        conditions.append(Cond(NONE, variable))
        conditions.append(Cond(variable, NONE))
    var shapes = List[_Shape]()
    for key in keys:
        for condition in conditions:
            shapes.append(_Shape(key, condition, False, Cond.none()))
            if wrapped:
                for wrap in conditions:
                    shapes.append(_Shape(key, condition, True, wrap))
    var start = store.mark()
    var checked = 0
    for size in range(1, length + 1):
        var picks = List[Int](length=size, fill=0)
        while True:
            store.rollback(start)
            var written = _root_set(store, shapes, picks, leaves, mutation)
            var ordered = _root_set(store, shapes, picks, leaves, mutation)
            order_root_fields(store, ordered, mutation)
            for on in range(1 << variables):
                var expected = List[List[Int]]()
                _collect(store, written, on, expected)
                var found = List[List[Int]]()
                _collect(store, ordered, on, found)
                if found != expected:
                    raise Error(
                        "wrong order for " + String(picks) + " with ", on
                    )
            checked += 1
            # The next list, like counting in base `len(shapes)`.
            var at = size - 1
            while at >= 0 and picks[at] + 1 == len(shapes):
                picks[at] = 0
                at -= 1
            if at < 0:
                break
            picks[at] += 1
    return checked


def test_every_order_of_two_variables_runs_as_written() raises:
    assert_equal(_check_all(2, 4, False), 11110)


def test_every_order_of_three_variables_runs_as_written() raises:
    assert_equal(_check_all(3, 3, False), 2954)


def test_every_order_in_conditional_fragments_runs_as_written() raises:
    assert_equal(_check_all(2, 3, True), 219660)


def test_a_fragment_with_no_field_has_no_place() raises:
    # Normalization can take every field out of a fragment.
    var store = Store()
    var mutation = store.sym("Mutation")
    var set = store.new_set()
    store.append(set, store.add_item(ItemKind.FRAGMENT, mutation))
    var outer = store.add_item(ItemKind.FRAGMENT, mutation)
    store.append(outer, store.add_item(ItemKind.FRAGMENT, mutation))
    for name in ["a", "b"]:
        store.append(outer, store.add_item(ItemKind.FIELD, store.sym(name)))
    store.append(set, outer)
    order_root_fields(store, set, mutation)
    assert_equal(set_text(store, set), "{...on Mutation{a} ...on Mutation{b}}")


def _error_of(copies: Int, leaves: Int) -> String:
    """Return the error for a field under many variables, with another field
    between the selections."""
    var store = Store()
    var mutation = store.sym("Mutation")
    var create = store.sym("create")
    var count = store.sym("count")
    var set = store.new_set()
    for index in range(copies):
        var field = store.add_item(ItemKind.FIELD, create)
        store.items[field].include = store.sym("v" + String(index))
        for _ in range(leaves):
            store.append(field, store.add_item(ItemKind.FIELD, count))
        store.append(set, field)
        store.append(set, store.add_item(ItemKind.FIELD, count))
    try:
        order_root_fields(store, set, mutation)
    except error:
        return String(error)
    return String()


def test_too_many_conditions_or_copies_raise() raises:
    comptime MESSAGE = (
        "Mutation field 'create' is selected under too many different"
        " @skip/@include conditions to know where it runs."
    )
    assert_equal(_error_of(3, 1), "")
    assert_equal(_error_of(60, 1), MESSAGE)
    assert_equal(_error_of(3, 4000), MESSAGE)


def _error_of_pairs(pairs: Int) -> String:
    """Return the error for some fields that are each selected under `$a` and
    again without it, with another field between."""
    var store = Store()
    var mutation = store.sym("Mutation")
    var a = store.sym("a")
    var set = store.new_set()
    for index in range(pairs):
        var name = store.sym("create" + String(index))
        var first = store.add_item(ItemKind.FIELD, name)
        store.items[first].include = a
        store.append(set, first)
        store.append(set, store.add_item(ItemKind.FIELD, store.sym("count")))
        var second = store.add_item(ItemKind.FIELD, name)
        store.items[second].skip = a
        store.append(set, second)
    try:
        order_root_fields(store, set, mutation)
    except error:
        return String(error)
    return String()


def test_the_conditions_of_all_fields_count_together() raises:
    # `count` is always on, so it has one spot. Each pair needs 2 of the 1024
    # conditions.
    assert_equal(_error_of_pairs(512), "")
    assert_equal(
        _error_of_pairs(513),
        (
            "Mutation field 'create512' is selected under too many different"
            " @skip/@include conditions to know where it runs."
        ),
    )


def test_a_fragment_in_a_fragment_is_split() raises:
    var store = Store()
    var mutation = store.sym("Mutation")
    var set = store.new_set()
    var outer = store.add_item(ItemKind.FRAGMENT, mutation)
    store.items[outer].include = store.sym("a")
    var inner = store.add_item(ItemKind.FRAGMENT, mutation)
    store.items[inner].skip = store.sym("b")
    store.append(inner, store.add_item(ItemKind.FIELD, store.sym("create")))
    store.append(inner, store.add_item(ItemKind.FIELD, store.sym("count")))
    store.append(outer, inner)
    store.append(set, outer)
    order_root_fields(store, set, mutation)
    assert_equal(
        set_text(store, set),
        (
            "{...on Mutation @include(if: $a){...on Mutation @skip(if:"
            " $b){create}} ...on Mutation @include(if: $a){...on Mutation"
            " @skip(if: $b){count}}}"
        ),
    )


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
