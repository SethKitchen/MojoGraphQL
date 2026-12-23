# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the object types that the planner plans the same way.

Ports `interchangeable_types::keys_written_differently_are_the_same_key` of
Hive Router `0.6.2` `query_planner/graph/tests.rs`. The other tests change
one thing in a type and check that the types are apart, as the fields of
upstream `TypeSignature` and `TypeProfile` say.
"""

from _fixtures import interface_value_type_explosion
from gql_language.parser import parse
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState, new_supergraph_state
from gql_router.type_groups import (
    TypeGroups,
    new_type_groups,
    plain_field_names,
)
from std.testing import TestSuite, assert_equal, assert_false, assert_true

comptime _PRODUCT = '@join__implements(graph: A, interface: "Product")'
"""The type is a `Product` in A."""

comptime _BOTH = (
    '@join__type(graph: A, key: "id") @join__type(graph: B, key: "id")'
)
"""The type is in A and B, with the same key."""


struct _Types:
    """The type groups of a supergraph, with its names."""

    var store: Store
    var groups: TypeGroups

    def __init__(out self, sdl: String) raises:
        self.store = Store()
        var state = new_supergraph_state(self.store, parse(sdl))
        self.groups = new_type_groups(self.store, state)

    def same(mut self, a: String, b: String) -> Bool:
        """Return whether two types are in one group."""
        return self.groups.interchangeable(self.store.sym(a), self.store.sym(b))

    def alike(
        mut self,
        a: String,
        b: String,
        fields: List[String],
        graphs: List[String],
    ) -> Bool:
        """Return whether some fields of two types are planned alike."""
        var names = List[Int]()
        for field in fields:
            names.append(self.store.sym(field))
        var subgraphs = List[Int]()
        for graph in graphs:
            subgraphs.append(self.store.sym(graph))
        return self.groups.interchangeable_for(
            self.store.sym(a), self.store.sym(b), names, subgraphs
        )


def _sdl(book: String, movie: String, rest: String = "") -> String:
    """Return a supergraph with the types Book and Movie."""
    return (
        'enum join__Graph { A @join__graph(name: "a", url: "") B'
        ' @join__graph(name: "b", url: "") }\n'
        "type Query @join__type(graph: A) @join__type(graph: B) { products:"
        " [Product] @join__field(graph: A) }\n"
        "interface Product @join__type(graph: A) { id: ID! }\n"
        "type Book "
        + book
        + "\ntype Movie "
        + movie
        + "\n"
        + rest
    )


def _is_same(book: String, movie: String, rest: String = "") raises -> Bool:
    """Return whether Book and Movie are in one group."""
    var types = _Types(_sdl(book, movie, rest))
    return types.same("Book", "Movie")


def _is_alike(
    book: String, movie: String, field: String, rest: String = ""
) raises -> Bool:
    """Return whether a field of Book and Movie from A is planned alike."""
    var types = _Types(_sdl(book, movie, rest))
    return types.alike("Book", "Movie", [field], ["A"])


def test_keys_written_differently_are_the_same_key() raises:
    var sdl = interface_value_type_explosion.sdl()
    var changed = sdl.replace(
        (
            'type Book implements Product @join__type(graph: A, key: "id")'
            ' @join__type(graph: B, key: "id")'
        ),
        (
            'type Book implements Product @join__type(graph: A, key: "id")'
            ' @join__type(graph: B, key: "id,")'
        ),
    )
    assert_true('key: "id,"' in changed)
    var types = _Types(changed)
    # The text of the key differs, so they are not the same type everywhere.
    assert_false(types.same("Book", "Magazine"))
    # But `dimensions` from A is planned alike, with one key.
    assert_true(types.alike("Book", "Magazine", ["dimensions"], ["A"]))
    # With the same text, they are the same type everywhere.
    var same = _Types(sdl)
    assert_true(same.same("Book", "Magazine"))
    assert_true(same.alike("Book", "Magazine", ["dimensions"], ["B"]))
    assert_false(same.same("Book", "Product"))
    assert_false(same.same("Product", "Book"))


def test_a_difference_in_one_place_keeps_the_types_apart() raises:
    var plain = _BOTH + _PRODUCT + " { id: ID! name(a: Int, b: Int): String }"
    assert_true(_is_same(plain, plain))
    # The order of the arguments and the directives says nothing.
    assert_true(
        _is_same(
            plain,
            _PRODUCT + _BOTH + " { name(b: Int, a: Int): String id: ID! }",
        )
    )
    for other in [
        # Another argument, type, name, or one that is not accessible.
        _BOTH + _PRODUCT + " { id: ID! name(a: Int, b: ID): String }",
        _BOTH + _PRODUCT + " { id: ID! name(a: Int, b: Int): String! }",
        _BOTH + _PRODUCT + " { id: ID! title(a: Int, b: Int): String }",
        _BOTH
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String @inaccessible }",
        # Another way to resolve a field.
        _BOTH
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String @join__field(graph: A) }",
        # A cost, or a permission.
        _BOTH
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String @cost(weight: 2) }",
        _BOTH
        + _PRODUCT
        + "@authenticated { id: ID! name(a: Int, b: Int): String }",
        _BOTH
        + _PRODUCT
        + '@requiresScopes(scopes: [["a"]]) { id: ID! name(a: Int, b: Int):'
        + " String }",
        _BOTH
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String"
        + ' @policy(policies: [["a"]]) }',
        _BOTH
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String"
        + " @listSize(assumedSize: 2) }",
        # Another key, or no entity call.
        '@join__type(graph: A, key: "id") @join__type(graph: B)'
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String }",
        '@join__type(graph: A, key: "id") @join__type(graph: B, key: "id",'
        " resolvable: false)"
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String }",
        '@join__type(graph: A, key: "id") @join__type(graph: B, key: "id",'
        " extension: true)"
        + _PRODUCT
        + " { id: ID! name(a: Int, b: Int): String }",
    ]:
        assert_false(_is_same(plain, other), other)


def test_the_union_members_of_a_subgraph_count() raises:
    var plain = _BOTH + _PRODUCT + " { id: ID! name: String }"
    var item = String(
        "union Item @join__type(graph: B) @join__unionMember(graph: B,"
        ' member: "Book")'
    )
    assert_false(_is_same(plain, plain, item + " = Book"))
    assert_false(_is_alike(plain, plain, "name", item + " = Book"))
    assert_true(
        _is_same(
            plain,
            plain,
            item
            + ' @join__unionMember(graph: B, member: "Movie") = Book | Movie',
        )
    )


def test_the_parts_of_a_join_field_count() raises:
    var types = String()
    for index in range(2):
        types += _BOTH if index == 0 else ""
    for text in [
        "graph: A, external: true",
        "graph: A, usedOverridden: true",
        'graph: A, override: "b"',
        'graph: A, override: "b", overrideLabel: "percent(5)"',
        'graph: A, override: "b", overrideLabel: "percent(6)"',
        'graph: A, override: "b", overrideLabel: "flag"',
        'graph: A, provides: "size"',
        'graph: A, requires: "id"',
        'graph: A, type: "Size!"',
    ]:
        var head = types + _PRODUCT + " { id: ID! size: Size "
        var rest = String(
            "type Size @join__type(graph: A) @join__type(graph: B) { size:"
            " Int }"
        )
        var own = head + "@join__field(" + text + ") }"
        assert_true(_is_same(own, own, rest), text)
        assert_true(_is_alike(own, own, "size", rest), text)
        var other = head + "@join__field(graph: A) }"
        assert_false(_is_same(own, other, rest), text)
        assert_false(_is_alike(own, other, "size", rest), text)


def test_types_with_other_fields_are_alike_for_the_fields_they_share() raises:
    var book = _BOTH + _PRODUCT + " { id: ID! name: String pages: Int }"
    var movie = _BOTH + _PRODUCT + " { id: ID! name: String length: Int }"
    assert_false(_is_same(book, movie))
    assert_true(_is_alike(book, movie, "name"))
    assert_false(_is_alike(book, movie, "pages"))
    assert_false(_is_alike(book, movie, "length"))
    assert_false(_is_alike(book, movie, "missing"))
    var types = _Types(_sdl(book, movie))
    # Both must be in each subgraph that the objects come from.
    assert_false(types.alike("Book", "Movie", ["name"], ["C"]))
    assert_false(types.alike("Book", "Product", ["name"], ["A"]))
    assert_false(types.alike("Product", "Book", ["name"], ["A"]))


def test_a_leaf_with_no_directive_does_not_depend_on_the_subgraphs() raises:
    var book = _BOTH + _PRODUCT + " { id: ID! name: String size: Size }"
    var movie = (
        '@join__type(graph: A, key: "id")'
        + _PRODUCT
        + " { id: ID! name: String size: Size }"
    )
    var size = String(
        "type Size @join__type(graph: A) @join__type(graph: B) { size: Int }"
    )
    assert_true(_is_alike(book, movie, "name", size))
    # Below a field with selections, a path through B can win.
    assert_false(_is_alike(book, movie, "size", size))
    # The objects cannot come from B for a movie.
    var types = _Types(_sdl(book, movie, size))
    assert_false(types.alike("Book", "Movie", ["name"], ["B"]))
    assert_false(types.alike("Movie", "Book", ["name"], ["B"]))


def test_a_key_must_be_the_same_plain_fields_everywhere() raises:
    var rest = String(
        "type Size @join__type(graph: A) @join__type(graph: B) { size: Int }"
    )
    var fields = _PRODUCT + " { id: ID! sku: ID! name: String size: Size }"
    var plain = _BOTH + fields
    # The order of the fields of a key says nothing.
    assert_true(
        _is_alike(
            '@join__type(graph: A, key: "id sku")' + fields,
            '@join__type(graph: A, key: "sku id")' + fields,
            "name",
            rest,
        )
    )
    for other in [
        # Another key, two keys, a key with selections, and no key.
        '@join__type(graph: A, key: "sku")',
        '@join__type(graph: A, key: "id") @join__type(graph: B, key: "sku")',
        '@join__type(graph: A, key: "size { size }")',
        "@join__type(graph: A)",
        '@join__type(graph: A, key: "id", resolvable: false)',
    ]:
        assert_false(_is_alike(plain, other + fields, "name", rest), other)
    # The fields of the key must be alike too.
    assert_false(
        _is_alike(
            plain,
            _BOTH
            + _PRODUCT
            + " { id: String! sku: ID! name: String size: Size }",
            "name",
            rest,
        )
    )


def test_a_type_that_names_itself_is_only_alike_for_other_fields() raises:
    for field in [
        "next: Book",
        "next(book: Book): String",
        'next: Product @join__field(graph: A, type: "Book")',
    ]:
        var book = _BOTH + _PRODUCT + " { id: ID! name: String " + field + " }"
        assert_false(_is_same(book, book))
        assert_true(_is_alike(book, book, "name"))
        # The field is the same one only for Movie, which it does not name.
        assert_false(_is_alike(book, book, "next"))


def test_types_with_something_of_their_own_are_not_grouped() raises:
    var plain = _BOTH + _PRODUCT + " { id: ID! name: String }"
    # A type that a `... on Book` in a field set names.
    var needy = String(
        "type Cart @join__type(graph: A) { item: Product total: Int"
        ' @join__field(graph: A, requires: "item { ... on Book { name } }") }'
    )
    assert_false(_is_same(plain, plain, needy))
    assert_false(_is_alike(plain, plain, "name", needy))
    # An interface with a key, or an interface object.
    for item in [
        (
            'interface Item @join__type(graph: A, key: "id") { id: ID! }',
            True,
        ),
        (
            (
                "interface Item @join__type(graph: A, isInterfaceObject: true)"
                " { id: ID! }"
            ),
            True,
        ),
        ("interface Item @join__type(graph: A) { id: ID! }", False),
        ("scalar Other", False),
    ]:
        var with_item = '@join__implements(graph: A, interface: "Item")' + plain
        assert_equal(
            _is_same(with_item, with_item, String(item[0])), not item[1]
        )


def test_a_context_argument_turns_the_groups_off() raises:
    var plain = _BOTH + _PRODUCT + " { id: ID! name: String }"
    var user = String(
        "type User @join__type(graph: A) { name(size: Int): String"
        ' @join__field(graph: A, contextArguments: [{context: "a__c", name:'
        ' "size", type: "Int", selection: " { size }"}]) }'
    )
    var types = _Types(_sdl(plain, plain, user))
    assert_true(types.groups.is_empty())
    assert_false(types.groups.has_type(types.store.sym("Book")))
    types = _Types(_sdl(plain, plain))
    assert_false(types.groups.is_empty())
    assert_true(types.groups.has_type(types.store.sym("Book")))


def test_no_types_without_two_types_in_an_abstract_type() raises:
    var no_key = String("@join__type(graph: A) { id: ID! }")
    assert_true(_Types(_sdl(no_key, no_key)).groups.is_empty())
    # The members of a union have a group without a key.
    var types = _Types(
        _sdl(
            no_key,
            no_key,
            (
                "union Item @join__type(graph: A) @join__unionMember(graph: A,"
                ' member: "Book") @join__unionMember(graph: A, member:'
                ' "Movie") = Book | Movie'
            ),
        )
    )
    assert_false(types.groups.is_empty())
    assert_equal(len(types.groups.profiles), 0)
    assert_true(types.groups.has_type(types.store.sym("Movie")))
    assert_true(types.same("Book", "Movie"))


def test_required_fields() raises:
    var types = _Types(
        _sdl(
            (
                _BOTH
                + _PRODUCT
                + " { id: ID! size: Size name: String a: Int"
                ' @join__field(graph: A, requires: "name id") b: Int'
                ' @join__field(graph: A, requires: "name") @join__field(graph:'
                ' B, requires: "size { size }") }'
            ),
            _BOTH + _PRODUCT + " { id: ID! }",
            "type Size @join__type(graph: A) { size: Int }",
        )
    )
    var book = types.store.sym("Book")
    var a = types.groups.required_by(book, types.store.sym("a")).value().copy()
    assert_true(a.is_plain)
    assert_equal(a.names, [types.store.sym("name"), types.store.sym("id")])
    var b = types.groups.required_by(book, types.store.sym("b")).value().copy()
    assert_false(b.is_plain)
    assert_false(Bool(types.groups.required_by(book, types.store.sym("name"))))


def test_plain_field_names() raises:
    var store = Store()
    assert_equal(
        plain_field_names(store, "price currency").value(),
        [store.sym("price"), store.sym("currency")],
    )
    for text in [
        "price { amount }",
        "price(currency: 1)",
        "cost: price",
        "price @include(if: true)",
        "... on Book { price }",
    ]:
        assert_false(Bool(plain_field_names(store, text)), text)


def test_a_root_type_is_planned_alone() raises:
    # The query type can implement an interface too.
    var plain = _BOTH + _PRODUCT + " { id: ID! name: String }"
    var sdl = _sdl(plain, plain).replace(
        "type Query ",
        (
            "type Query implements Product @join__implements(graph: A,"
            ' interface: "Product") '
        ),
    )
    var types = _Types(sdl)
    assert_true(types.same("Book", "Movie"))
    assert_false(types.same("Query", "Movie"))


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
