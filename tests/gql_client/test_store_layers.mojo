# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Unit tests for the optimistic layers of `gql_client.store.EntityStore`. There
is no upstream suite for them alone: `test_optimistic.mojo` ports the
upstream tests, which use the layers through the cache."""

from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_true,
)
from gql_client.store import EntityStore
from gql_client.values import NO_VALUE, Member

comptime NAME = 7
"""An interned field name."""
comptime OTHER = 8
"""Another interned field name."""


def _member(name: Int, value: Int) -> Member:
    return Member(Int32(name), Int32(value))


def test_reads_go_through_the_layers_to_the_root() raises:
    var store = EntityStore()
    store.add(1, [_member(NAME, 10)])
    store.push_layer("a")
    # The layer has no entry for the id, and then a present one without
    # the field.
    assert_equal(store.get_field(1, NAME), 10)
    assert_equal(store.get_field(1, OTHER), NO_VALUE)
    assert_equal(store.get_field(9, NAME), NO_VALUE)
    store.add(3, List[Member]())
    assert_equal(store.get_field(3, NAME), NO_VALUE)
    assert_equal(store.get_field(0, NAME), NO_VALUE)
    assert_equal(len(store.members_of(3)), 0)
    assert_equal(len(store.members_of(0)), 0)
    assert_equal(len(store.members_of(9)), 0)
    assert_equal(len(store.members_of(1)), 1)
    # Without the layers.
    assert_equal(len(store.members_of(1, False)), 1)
    assert_equal(len(store.members_of(0, False)), 0)
    assert_equal(len(store.members_of(9, False)), 0)


def test_a_later_layer_changes_the_fields() raises:
    var store = EntityStore()
    store.add(1, [_member(NAME, 10)])
    store.push_layer("a")
    store.add(1, [_member(NAME, 11), _member(OTHER, 12)])
    store.push_layer("b")
    # A field that is not there stays away.
    store.add(1, [_member(OTHER, NO_VALUE), _member(9, NO_VALUE)])
    var members = store.members_of(1)
    assert_equal(len(members), 1)
    assert_equal(Int(members[0].value), 11)
    # The second write to the entry of a layer replaces its fields.
    store.add(1, [_member(NAME, 13)])
    assert_equal(store.get_field(1, NAME), 13)
    assert_equal(len(store.ids_in_order()), 1)


def test_a_deleted_entity_hides_the_lower_fields() raises:
    var store = EntityStore()
    store.add(1, [_member(NAME, 10)])
    store.push_layer("a")
    store.remove(1)
    assert_false(store.present(1))
    assert_equal(len(store.members_of(1)), 0)
    assert_equal(store.get_field(1, NAME), NO_VALUE)
    assert_equal(len(store.ids_in_order()), 0)
    assert_equal(len(store.ids_in_order(False)), 1)
    store.push_layer("b")
    store.add(1, [_member(OTHER, 20)])
    var members = store.members_of(1)
    assert_equal(len(members), 1)
    assert_equal(Int(members[0].value), 20)
    assert_true(store.present(1))
    assert_true(store.remove_layer("b"))
    assert_false(store.remove_layer("b"))


def test_ids_in_order_leaves_out_what_the_layers_do_not_have() raises:
    var store = EntityStore()
    store.push_layer("a")
    store.add(2, [_member(NAME, 10)])
    store.add(3, List[Member]())
    store.add(4, [_member(NAME, 10)])
    store.remove(4)
    assert_equal(len(store.ids_in_order()), 1)
    assert_equal(store.ids_in_order()[0], 2)
    # The same id in two layers comes once.
    store.push_layer("b")
    store.add(2, [_member(NAME, 11)])
    assert_equal(len(store.ids_in_order()), 1)


def test_holds_are_counted_in_the_layer_that_has_them() raises:
    var store = EntityStore()
    assert_equal(store.retain("root"), 1)
    # The upstream `rootIds` never keeps a count of 0. A caller that writes
    # one gets no hold.
    store.root_ids["zero"] = 0
    store.push_layer("a")
    assert_equal(store.retain("one"), 1)
    assert_equal(store.retain("two"), 1)
    assert_equal(store.retain("two"), 2)
    store.push_layer("b")
    store.layers[1].root_ids["zero"] = 0
    assert_equal(store.retain("root"), 2)
    var ids = store.retained_root_ids()
    assert_equal(len(ids), 3)
    assert_equal(ids[0], "root")
    assert_equal(ids[1], "one")
    assert_equal(ids[2], "two")
    assert_equal(len(store.retained_root_ids(False)), 1)
    # The top layer has no hold on `two`: the layer below gives it back.
    assert_equal(store.release("two"), 1)
    assert_equal(store.release("two"), 0)
    assert_equal(store.release("two"), 0)
    assert_equal(store.release("root"), 1)
    assert_equal(store.release("root"), 0)
    store.push_layer("c")
    assert_equal(len(store.retained_root_ids()), 1)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
