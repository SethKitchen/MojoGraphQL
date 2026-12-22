# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for the operation walk and the best combination.

Hive Router `0.6.2` has no separate tests for
`planner/walker/` and `planner/best.rs`; its query plan tests in
`query_planner/tests/` cover them. These tests check the paths that the
walk finds for the `root_types.rs` fixture.
"""

from _fixtures import (
    interface_field_narrowed,
    provides_on_interface,
    shared_root,
    simple_interface_object,
    simplest_requires,
)
from gql_language.parser import parse
from gql_router.ast import NONE, Cond, ItemKind
from gql_router.best import find_best_combination
from gql_router.federation_spec import OperationKind
from gql_router.graph import (
    EdgeKind,
    Graph,
    Node,
    PlannerOverrideContext,
    build_graph,
)
from gql_router.normalize import normalize_operation, selection_set_from_text
from gql_router.query_tree import (
    NodeContext,
    OperationPath,
    PlanSpace,
    TreeNode,
    UnionContext,
)
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState, new_supergraph_state
from gql_router.walker import (
    Target,
    Walker,
    pick_shared_paths,
    requirement_ids,
)
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)


def test_shared_root_paths() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(shared_root.sdl()))
    var graph = build_graph(store, state)
    var operation = normalize_operation(
        store,
        state,
        parse(
            """
            query {
              product {
                id
                name { id brand model }
                category { id name }
                price { id amount currency }
              }
            }
            """
        ),
    )
    var typename = store.add_item(ItemKind.FIELD, store.sym("__typename"))
    var walker = Walker(requirement_ids(graph, store), typename)
    var resolved = walker.walk_operation(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        operation.kind,
        operation.selection_set,
    )
    assert_equal(len(resolved.root_field_groups), 1)
    # id, name.{id brand model}, category.{id name}, price.{id amount currency}
    assert_equal(len(resolved.root_field_groups[0]), 9)
    var texts = List[String]()
    for path in resolved.root_field_groups[0][0]:
        texts.append(walker.space.path_text(graph, store, path))
    assert_equal(
        String(", ").join(texts),
        (
            "root(Query) -(category)- Query/category -(product)-"
            " Product/category -(id)- ID/category, root(Query) -(name)-"
            " Query/name -(product)- Product/name -(id)- ID/name, root(Query)"
            " -(price)- Query/price -(product)- Product/price -(id)- ID/price"
        ),
    )
    var tree = find_best_combination(walker.space, graph, resolved^)
    assert_equal(len(walker.space.trees[tree].children), 3)


# --- unit tests of the walk parts ----------------------------------------


def _walker(mut store: Store, graph: Graph) -> Walker:
    var typename = store.add_item(ItemKind.FIELD, store.sym("__typename"))
    return Walker(requirement_ids(graph, store), typename)


def test_shared_paths_skip_leaves_without_paths() raises:
    var space = PlanSpace()
    var empty = OperationPath(0, NONE, 0, NONE, NONE)
    assert_equal(
        len(pick_shared_paths(space, empty, List[List[OperationPath]]())), 0
    )
    var tied = List[List[OperationPath]]()
    tied.append(List[OperationPath]())
    tied.append([empty, empty])
    var picked = pick_shared_paths(space, empty, tied)
    assert_equal(len(picked), 1)


def test_partial_union_paths_narrow_to_shared_members() raises:
    var store = Store()
    var graph = Graph()
    var walker = _walker(store, graph)
    var parent = store.sym("Query")
    var field = store.sym("item")
    var a = store.sym("A")
    var b = store.sym("B")
    ref unions = walker.space.unions
    unions.append(UnionContext(parent, field, 1, a, [a, b], NONE))  # 0
    unions.append(UnionContext(parent, field, 2, a, [a], NONE))  # 1
    unions.append(UnionContext(parent, field, 2, b, [a], NONE))  # 2
    unions.append(UnionContext(parent, field, 3, a, List[Int](), NONE))  # 3
    unions.append(UnionContext(store.sym("Other"), field, 2, a, [a], NONE))  # 4
    unions.append(
        UnionContext(parent, store.sym("other"), 2, a, [a], NONE)
    )  # 5

    def _path(context: Int) -> OperationPath:
        return OperationPath(0, NONE, 0, context, NONE)

    var paths: List[OperationPath] = [_path(0), _path(NONE)]
    walker._narrow_partial_union_paths(paths)
    assert_equal(len(paths), 2)
    paths = [_path(0), _path(4)]
    walker._narrow_partial_union_paths(paths)
    assert_equal(len(paths), 2)
    paths = [_path(0), _path(5)]
    walker._narrow_partial_union_paths(paths)
    assert_equal(len(paths), 2)
    paths = [_path(0), _path(1), _path(2)]
    walker._narrow_partial_union_paths(paths)
    assert_equal(len(paths), 2)
    paths = [_path(0), _path(3)]
    walker._narrow_partial_union_paths(paths)
    assert_equal(len(paths), 0)


def test_path_searches_report_what_they_cannot_reach() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(shared_root.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var ctx = PlannerOverrideContext.default()
    var entrypoint = walker.space.new_entrypoint(
        graph, store, graph.entrypoints(OperationKind.QUERY)[0]
    )
    assert_false(
        Bool(
            walker.find_self_referencing_direct_path(
                graph,
                store,
                state,
                ctx,
                entrypoint,
                store.sym("Product"),
                Cond.none(),
            )
        )
    )
    with assert_raises(contains="Tail node missing info"):
        _ = walker.find_indirect_paths(
            graph,
            store,
            state,
            ctx,
            OperationPath(graph.query_root, NONE, 0, NONE, NONE),
            Target.for_field(walker.typename_field),
            List[Int](),
            List[Int](),
        )
    var id = store.add_item(ItemKind.FIELD, store.sym("id"))
    assert_false(
        walker.field_target_subgraph_ids(
            graph, store, state, id, List[OperationPath]()
        )
    )
    var ghost = graph.upsert_node(
        store,
        Node.subgraph_type(store.sym("Ghost"), store.sym("category"), False),
    )
    assert_false(
        walker.field_target_subgraph_ids(
            graph, store, state, id, [OperationPath(ghost, NONE, 0, NONE, NONE)]
        )
    )
    # A path that ends at an entrypoint resolves nothing locally.
    assert_false(
        walker._resolves_locally(graph, state, store, _two(store), [entrypoint])
    )


def _two(mut store: Store) raises -> Int:
    """Return a field `id` with two type conditions."""
    var set = selection_set_from_text(
        store, "{ id { ... on A { a } ... on B { b } } }"
    )
    return store.children(set)[0]


def _id_leaf_path(
    mut store: Store,
    mut walker: Walker,
    graph: Graph,
    state: SupergraphState,
) raises -> OperationPath:
    """Return a path that ends with the `id` field of `Product`."""
    var operation = normalize_operation(
        store, state, parse("{ product { id } }")
    )
    var resolved = walker.walk_operation(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        operation.kind,
        operation.selection_set,
    )
    return resolved.root_field_groups[0][0][0]


def test_local_resolution_is_for_an_interface() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(shared_root.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var path = _id_leaf_path(store, walker, graph, state)
    # The path to the field `product`.
    path.last_segment = walker.space.segments[path.last_segment].prev
    var edge = walker.space.segments[path.last_segment].edge
    assert_true(graph.edges[edge].kind == EdgeKind.FIELD_MOVE)
    # The object `Product` is not an interface, and one fragment is not enough.
    assert_false(
        walker._resolves_locally(graph, state, store, _two(store), [path])
    )
    var one = selection_set_from_text(store, "{ id { ... on A { a } } }")
    assert_false(
        walker._resolves_locally(
            graph, state, store, store.children(one)[0], [path]
        )
    )


def test_the_cost_of_a_context_tree() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(shared_root.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    # A node that only holds context trees for the fields below it.
    walker.space.node_contexts.append(
        NodeContext(List[Int](), NONE, NONE, List[Int]())
    )
    var node = TreeNode(
        graph.query_root,
        NONE,
        List[Int](),
        List[Int](),
        False,
        NONE,
        NONE,
        NONE,
        Cond.none(),
        NONE,
        0,
        0,
    )
    var tree = walker.space.add_tree(graph, node^)
    assert_equal(walker._tree_cost(graph, store, tree), 0)


def test_an_operation_with_no_field_has_no_paths() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(shared_root.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var resolved = walker.walk_operation(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        OperationKind.QUERY,
        store.new_set(),
    )
    assert_equal(len(resolved.root_field_groups), 0)


def test_a_type_condition_requirement_nothing_reaches_fails() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(simplest_requires.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var found = NONE
    for index in range(len(graph.edges)):
        if (
            graph.edges[index].kind == EdgeKind.FIELD_MOVE
            and store.name(graph.edges[index].name) == "isExpensive"
            and graph.edges[index].requirements != NONE
        ):
            found = index
    assert_true(found != NONE)
    graph.edges[found].requirements = selection_set_from_text(
        store, "{ ... on Nope { upc } }"
    )
    var satisfied = walker.can_satisfy_edge(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        found,
        OperationPath(graph.edges[found].head, NONE, 0, NONE, NONE),
        List[Int](),
        List[Int](),
        False,
    )
    assert_false(Bool(satisfied))


def test_requirement_dependencies_follow_type_conditions() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(simplest_requires.sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var product = store.sym("Product")
    var query = store.sym("Query")
    var set = selection_set_from_text(
        store,
        (
            "{ price ... on Product { upc } ... on Query { upc } upc { a }"
            " products }"
        ),
    )
    var items = store.children(set)
    var price = items[0]
    var on_product = items[1]
    var on_query = items[2]
    var upc_with_children = items[3]
    var products = items[4]
    var upc = store.children(on_product)[0]
    # The requirement type must match the current type.
    assert_false(
        walker._requirements_depend_on_target_field(
            store, state, product, query, set, upc
        )
    )
    assert_true(
        walker._requirements_depend_on_target_field(
            store, state, product, product, set, upc
        )
    )
    assert_false(walker._item_depends(store, state, product, on_query, upc))
    assert_false(
        walker._item_depends(store, state, product, on_product, products)
    )
    # A leaf requirement overlaps any selection of the same field.
    assert_true(
        walker._sets_overlap(store, state, product, upc, upc_with_children)
    )
    # A field against a fragment, and the other way round.
    assert_true(walker._items_overlap(store, state, product, on_product, upc))
    assert_false(
        walker._items_overlap(store, state, product, on_product, price)
    )
    assert_false(walker._items_overlap(store, state, product, on_query, upc))
    assert_true(walker._items_overlap(store, state, product, upc, on_product))
    assert_false(
        walker._items_overlap(store, state, product, price, on_product)
    )
    assert_false(walker._items_overlap(store, state, product, upc, on_query))
    # Two fragments.
    assert_false(
        walker._items_overlap(store, state, product, on_query, on_product)
    )
    assert_true(
        walker._items_overlap(store, state, product, on_product, on_product)
    )


def _walk_text(
    sdl: String, query: String, clear_last_fragment: Bool = False
) raises:
    """Walk an operation as it is written, without normalization."""
    var store = Store()
    var state = new_supergraph_state(store, parse(sdl))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var set = selection_set_from_text(store, query)
    if clear_last_fragment:
        var field = store.items[set].first
        var last = store.items[field].last
        # The innermost fragment: the last one can hold another.
        var inner = store.items[last].first
        if store.items[inner].kind == ItemKind.FRAGMENT:
            last = inner
        store.clear(last)
    _ = walker.walk_operation(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        OperationKind.QUERY,
        set,
    )


def test_walks_of_type_conditions() raises:
    # A condition on the type itself, with no `@skip` or `@include`.
    _walk_text(provides_on_interface.sdl(), "{ media { ... on Media { id } } }")
    # A shared interface field resolves its fragments in one subgraph.
    _walk_text(
        provides_on_interface.sdl(),
        "{ media { ... on Book { animals { id } } ... on Book { id } } }",
    )
    # A fragment that normalization emptied has nothing to resolve.
    _walk_text(
        provides_on_interface.sdl(),
        "{ media { ... on Book { id } ... on Book { id } } }",
        True,
    )
    # A fragment that holds only an emptied fragment resolves nothing.
    with assert_raises(contains="No paths found for selection item: media"):
        _walk_text(
            provides_on_interface.sdl(),
            (
                "{ media { ... on Book { id } ... on Book { ... on Book { id }"
                " } } }"
            ),
            True,
        )
    # An object type of an `@interfaceObject`.
    _walk_text(
        simple_interface_object.sdl(),
        "{ accounts { ... on Admin { isMain } } }",
    )
    # An `@interfaceObject` has no `__typename` to fall back to.
    with assert_raises(
        contains="No paths found for selection item: __typename"
    ):
        _walk_text(
            simple_interface_object.sdl(), "{ accounts { ... on Nope { id } } }"
        )


def _union_field_sdl() -> String:
    """Return a supergraph with a field whose members have a node each."""
    return """
schema
  @link(url: "https://specs.apollo.dev/link/v1.0")
  @link(url: "https://specs.apollo.dev/join/v0.5", for: EXECUTION) {
  query: Query
}

enum join__Graph {
  A @join__graph(name: "a", url: "http://a")
  B @join__graph(name: "b", url: "http://b")
}

union Media
  @join__type(graph: A)
  @join__type(graph: B)
  @join__unionMember(graph: A, member: "Book")
  @join__unionMember(graph: A, member: "Movie")
  @join__unionMember(graph: B, member: "Book")
 = Book | Movie

type Book
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  title: String
}

type Movie
  @join__type(graph: A, key: "id")
  @join__type(graph: B, key: "id") {
  id: ID!
  title: String
}

type Query @join__type(graph: A) @join__type(graph: B) {
  media: [Media] @join__field(graph: A) @join__field(graph: B)
}
"""


def _paths_to(
    mut store: Store,
    mut walker: Walker,
    graph: Graph,
    state: SupergraphState,
    kind: OperationKind,
    query: String,
) raises -> List[OperationPath]:
    """Return the direct paths of each subgraph to the root field of a
    query."""
    var field = store.children(selection_set_from_text(store, query))[0]
    var paths = List[OperationPath]()
    for entrypoint in graph.entrypoints(kind):
        paths.extend(
            walker.find_direct_paths(
                graph,
                store,
                state,
                PlannerOverrideContext.default(),
                walker.space.new_entrypoint(graph, store, entrypoint),
                Target.for_field(field),
            )
        )
    return paths^


def test_a_fragment_that_is_planned_for_several_types() raises:
    var store = Store()
    var state = new_supergraph_state(store, parse(_union_field_sdl()))
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var ctx = PlannerOverrideContext.default()
    var paths = _paths_to(
        store, walker, graph, state, OperationKind.QUERY, "{ media { id } }"
    )
    var types: List[Int] = [store.sym("Book"), store.sym("Movie")]
    # The path at `Movie` cannot take `Book`, the first type. It takes its own
    # type when no other path stands for the types.
    var found = List[OperationPath]()
    walker._find_planned_types(
        graph,
        store,
        state,
        ctx,
        types,
        Cond.none(),
        [paths[0]],
        True,
        found,
    )
    assert_equal(len(found), 1)
    assert_equal(
        walker.space.path_text(graph, store, found[0]),
        (
            "root(Query) -(a)- Query/a -(media)- Media/a for Query.media:Movie"
            " -(🔮)- Movie/a"
        ),
    )
    found.clear()
    walker._find_planned_types(
        graph,
        store,
        state,
        ctx,
        types,
        Cond.none(),
        [paths[0], paths[1]],
        True,
        found,
    )
    assert_equal(len(found), 1)
    var book = (
        "root(Query) -(a)- Query/a -(media)- Media/a for Query.media:Book"
        " -(🔮)- Book/a"
    )
    assert_equal(walker.space.path_text(graph, store, found[0]), book)
    # A path at an object of one of the types keeps the condition there.
    var kept = List[OperationPath]()
    walker._find_planned_types(
        graph,
        store,
        state,
        ctx,
        types,
        Cond(NONE, store.sym("a")),
        [found[0]],
        True,
        kept,
    )
    assert_equal(len(kept), 1)
    assert_true(
        walker.space.path_text(graph, store, kept[0]).startswith(book + " -(")
    )
    # A path at an object came through a type move and leads to no other type.
    assert_equal(
        len(walker._reachable_types(graph, found[0], [types[1]])),
        0,
    )
    assert_equal(len(walker._reachable_types(graph, paths[0], [])), 0)


def test_a_condition_on_a_narrowed_type() raises:
    # The subgraph `a` returns `[Book]` for a field that returns `[Media]`.
    var store = Store()
    var state = new_supergraph_state(
        store, parse(interface_field_narrowed.sdl())
    )
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var paths = _paths_to(
        store, walker, graph, state, OperationKind.QUERY, "{ media { id } }"
    )
    var fragment = store.children(
        selection_set_from_text(
            store, "{ ... on Media @include(if: $x) { id } }"
        )
    )[0]
    for path in paths:
        # Before the walk notes what the field holds, no type is known, and
        # `a` has no node for the interface.
        assert_equal(path.held, NONE)
        assert_false(
            Bool(
                walker._held_type_path(
                    graph,
                    store,
                    state,
                    PlannerOverrideContext.default(),
                    path,
                    fragment,
                )
            )
        )


def test_a_planned_type_in_another_subgraph() raises:
    # `accounts` returns an `@interfaceObject`, which has no type moves.
    var store = Store()
    var state = new_supergraph_state(
        store, parse(simple_interface_object.sdl())
    )
    var graph = build_graph(store, state)
    var walker = _walker(store, graph)
    var paths = _paths_to(
        store, walker, graph, state, OperationKind.QUERY, "{ accounts { id } }"
    )
    assert_equal(len(paths), 1)
    var found = List[OperationPath]()
    walker._find_planned_types(
        graph,
        store,
        state,
        PlannerOverrideContext.default(),
        [store.sym("Admin"), store.sym("Regular")],
        Cond.none(),
        paths,
        False,
        found,
    )
    # The first type is enough: the paths end at `Admin`, or at the interface
    # that stands for it in another subgraph.
    var ends = List[String]()
    for path in found:
        var end = store.name(graph.nodes[walker.space.tail(path)].name)
        if end not in ends:
            ends.append(String(end))
    assert_true("Admin" in ends)
    assert_false("Regular" in ends)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
