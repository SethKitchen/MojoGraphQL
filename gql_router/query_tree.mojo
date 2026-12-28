# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Operation paths and query trees of the query planner.

Port of Hive Router `0.6.2` `query_planner/planner/`:
`walker/path.rs`, `tree/query_tree.rs` and `tree/query_tree_node.rs`.

**One arena per plan.** Upstream links path segments and tree nodes with
`Rc`. This port keeps them in the lists of a `PlanSpace`, by index. A tree
node never changes once it is made: a merge makes a new node, as
`Rc::make_mut` does for a shared node. So a node can cache its cost, and
`reset` drops everything a plan made.
"""

from gql_router.ast import NONE, Cond
from gql_router.graph import EdgeKind, Graph
from gql_router.store import Store


@fieldwise_init
struct ContextRequirement(ImplicitlyCopyable, Movable):
    """The value of one `@fromContext` argument, as upstream
    `ContextRequirement`."""

    var argument: Int
    """The index in `Edge.context_arguments`."""
    var selection: Int
    """The index in `ContextArgument.selections`."""
    var levels: Int
    """How many fields up the ancestor that sets the context is."""
    var segments_back: Int
    """How many path segments back the ancestor is."""
    var cost: Int
    """The cost of the tree."""
    var tree: Int
    """The query tree that fetches the value from the ancestor."""


@fieldwise_init
struct NodeContext(Copyable, Movable):
    """What a tree node has for `@fromContext`, as upstream
    `NodeContext`."""

    var requirements: List[Int]
    """The trees that fetch the context values for the fields below."""
    var edge: Int
    """The edge a context requirement tree is for, or `NONE`."""
    var argument: Int
    """The argument a context requirement tree is for, or `NONE`."""
    var resolved: List[Int]
    """The context values the field needs, as indices into
    `PlanSpace.context_requirements`."""


@fieldwise_init
struct PathSegment(Copyable, Movable):
    """One edge of a path, as upstream `PathSegment`."""

    var prev: Int
    """The previous segment, or `NONE` for the first."""
    var depth: Int
    """How many segments the path has, up to and with this one."""
    var edge: Int
    """The edge."""
    var tail: Int
    """The edge's tail node."""
    var cumulative_cost: Int
    """The cost of the path up to and with this edge."""
    var requirement_tree: Int
    """The query tree of the edge's requirements, or `NONE`."""
    var context: Int
    """The context values the edge needs, an index into
    `PlanSpace.context_lists`, or `NONE`."""
    var has_attributes: Bool
    """Whether the segment was made for a field (upstream
    `selection_attributes` is `Some`)."""
    var alias: Int
    """The field alias, or `NONE`."""
    var args: Int
    """The field's interned arguments, or `NONE`."""
    var types: Int
    """The types of a type condition that is planned for several types, see
    `gql_router.fragment_groups`: an index into `PlanSpace.type_lists`, or
    `NONE`."""
    var cond: Cond
    """The `@skip`/`@include` condition."""


@fieldwise_init
struct UnionContext(Copyable, Movable):
    """The union field a path resolves, as upstream `UnionContext`."""

    var parent_type_name: Int
    """The type that owns the field."""
    var field_name: Int
    """The field that returns the union."""
    var graph_id: Int
    """The subgraph name, as a symbol."""
    var member_name: Int
    """The member the path is on."""
    var possible_members: List[Int]
    """The members the path can resolve."""
    var shared: Int
    """The members that every subgraph returns, an index into
    `PlanSpace.type_lists`, or `NONE` when the walker did not compare the
    subgraphs."""

    def can_resolve_member(self, member: Int) -> Bool:
        """Return True if the path can resolve a member.

        Args:
            member: The member, as a symbol.

        Returns:
            Whether it is one of `possible_members`.
        """
        for known in self.possible_members:
            if known == member:
                return True
        return False


@fieldwise_init
struct OperationPath(ImplicitlyCopyable, Movable):
    """A path through the graph, as upstream `OperationPath`."""

    var root_node: Int
    """The node the path starts at."""
    var last_segment: Int
    """The last segment, or `NONE` for an empty path."""
    var cost: Int
    """The cost of the path."""
    var union_context: Int
    """The union context, an index into `PlanSpace.unions`, or `NONE`."""
    var held: Int
    """The types that the last field of the path holds, when a subgraph
    narrows that field, an index into `PlanSpace.type_lists`, or `NONE`."""


@fieldwise_init
struct TreeNode(Copyable, Movable):
    """One node of a query tree, as upstream `QueryTreeNode`."""

    var node_index: Int
    """The graph node."""
    var edge_from_parent: Int
    """The edge from the parent, or `NONE` for a root."""
    var requirements: List[Int]
    """The requirement trees."""
    var children: List[Int]
    """The child trees."""
    var has_attributes: Bool
    """Whether the node was made for a field."""
    var alias: Int
    """The field alias, or `NONE`."""
    var args: Int
    """The field's interned arguments, or `NONE`."""
    var types: Int
    """The types of a type condition that is planned for several types, see
    `gql_router.fragment_groups`: an index into `PlanSpace.type_lists`, or
    `NONE`."""
    var cond: Cond
    """The `@skip`/`@include` condition."""
    var mutation_field_position: Int
    """The position of a root mutation field, or `NONE`."""
    var context: Int
    """The `@fromContext` part, an index into `PlanSpace.node_contexts`, or
    `NONE`."""
    var cost: Int
    """The cost of the tree below and with this node."""


comptime CROSS_SUBGRAPH_COST = 1000
"""The cost of each entrypoint and each requirement in a tree."""
comptime NON_FIELD_MOVE_COST = 1000
"""What each move costs, except a field move."""
comptime FIELD_COST = 1
"""The cost of each tree node."""


struct PlanSpace(Movable):
    """The paths, union contexts and trees of one plan."""

    var segments: List[PathSegment]
    """Every path segment."""
    var unions: List[UnionContext]
    """Every union context."""
    var trees: List[TreeNode]
    """Every query tree node."""
    var context_requirements: List[ContextRequirement]
    """Every context requirement."""
    var context_lists: List[List[Int]]
    """The context requirements of each segment that has any."""
    var node_contexts: List[NodeContext]
    """The `@fromContext` part of each tree node that has one."""
    var type_lists: List[List[Int]]
    """The lists of object types: what narrowed fields and union fields hold,
    and what type conditions are planned for. No two are equal."""

    def __init__(out self):
        """Start an empty space."""
        self.segments = List[PathSegment]()
        self.unions = List[UnionContext]()
        self.trees = List[TreeNode]()
        self.context_requirements = List[ContextRequirement]()
        self.context_lists = List[List[Int]]()
        self.node_contexts = List[NodeContext]()
        self.type_lists = List[List[Int]]()

    def reset(mut self):
        """Drop everything, and keep the memory for the next plan."""
        self.segments.clear()
        self.unions.clear()
        self.trees.clear()
        self.context_requirements.clear()
        self.context_lists.clear()
        self.node_contexts.clear()
        self.type_lists.clear()

    def type_list(mut self, types: List[Int]) -> Int:
        """Intern a list of types.

        Args:
            types: The types, as symbols.

        Returns:
            Its index in `type_lists`.
        """
        for index in range(len(self.type_lists)):
            if self.type_lists[index] == types:
                return index
        self.type_lists.append(types.copy())
        return len(self.type_lists) - 1

    # --- paths ----------------------------------------------------------

    def tail(self, path: OperationPath) -> Int:
        """Return the node a path ends at.

        Args:
            path: The path.

        Returns:
            The tail of the last segment, or the root node.
        """
        if path.last_segment == NONE:
            return path.root_node
        return self.segments[path.last_segment].tail

    def new_entrypoint(
        mut self, graph: Graph, store: Store, edge: Int
    ) -> OperationPath:
        """Return the path of one entrypoint edge, as upstream
        `OperationPath::new_entrypoint`.

        Args:
            graph: The graph.
            store: The store with the requirements.
            edge: The entrypoint edge.

        Returns:
            The path.
        """
        ref found = graph.edges[edge]
        var cost = found.cost(store)
        self.segments.append(
            PathSegment(
                NONE,
                1,
                edge,
                found.tail,
                cost,
                NONE,
                NONE,
                False,
                NONE,
                NONE,
                NONE,
                Cond.none(),
            )
        )
        return OperationPath(
            found.head, len(self.segments) - 1, cost, NONE, NONE
        )

    def advance(
        mut self,
        graph: Graph,
        store: Store,
        path: OperationPath,
        edge: Int,
        requirement: Int,
        context: Int,
        field: Int,
        cond: Cond,
        types: Int = NONE,
    ) -> OperationPath:
        """Return a path one edge longer, as upstream `advance`.

        Args:
            graph: The graph.
            store: The store with the selections.
            path: The path.
            edge: The edge.
            requirement: The requirement tree, or `NONE`.
            context: The context requirements, an index into
                `context_lists`, or `NONE`.
            field: The target field item, or `NONE` for a type target.
            cond: The condition of a type target.
            types: The types that a type target is planned for, an index into
                `type_lists`, or `NONE`.

        Returns:
            The new path.
        """
        ref found = graph.edges[edge]
        var cost = path.cost + found.cost(store)
        if requirement != NONE:
            cost += self._requirement_trips(
                graph, store, path, found.kind, requirement
            )
        if context != NONE:
            for needed in self.context_lists[context]:  # pragma: no branch
                # The field has a context argument.
                cost += self.context_requirements[needed].cost
        var alias = NONE
        var args = NONE
        var segment_cond = cond
        if field != NONE:
            ref item = store.items[field]
            alias = item.alias
            args = item.args
            segment_cond = Cond(item.skip, item.include)
        self.segments.append(
            PathSegment(
                path.last_segment,
                self.depth(path) + 1,
                edge,
                found.tail,
                cost,
                requirement,
                context,
                field != NONE,
                alias,
                args,
                types,
                segment_cond,
            )
        )
        var union_context = path.union_context
        if found.kind == EdgeKind.FIELD_MOVE:
            union_context = NONE
            ref tail = graph.nodes[found.tail]
            if tail.is_union_members():
                self.unions.append(
                    UnionContext(
                        tail.union_type,
                        tail.union_field,
                        tail.subgraph,
                        tail.union_object,
                        tail.possible_members.copy(),
                        NONE,
                    )
                )
                union_context = len(self.unions) - 1
        elif found.kind == EdgeKind.ABSTRACT_MOVE:
            if path.union_context != NONE:
                var narrowed = self.unions[path.union_context].copy()
                narrowed.member_name = found.name
                narrowed.possible_members = [found.name]
                self.unions.append(narrowed^)
                union_context = len(self.unions) - 1
        elif (
            found.kind == EdgeKind.ENTITY_MOVE
            or found.kind == EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
            or found.kind == EdgeKind.REENTRY_MOVE
        ):
            union_context = NONE
        # The walker sets the held types of a field when it knows every path
        # that the operation can take for it.
        return OperationPath(
            path.root_node,
            len(self.segments) - 1,
            cost,
            union_context,
            NONE if found.kind == EdgeKind.FIELD_MOVE else path.held,
        )

    def depth(self, path: OperationPath) -> Int:
        """Return how many segments a path has.

        Args:
            path: The path.

        Returns:
            The number of segments.
        """
        if path.last_segment == NONE:
            return 0
        return self.segments[path.last_segment].depth

    def narrowed_to(self, graph: Graph, path: OperationPath) -> Int:
        """Return the object type that a path got down to since its last
        field, as upstream `narrowed_to`. An entity move keeps it: it is the
        same object in another subgraph.

        Args:
            graph: The graph.
            path: The path.

        Returns:
            The type, as a symbol, or `NONE`.
        """
        var current = path.last_segment
        while current != NONE:
            ref edge = graph.edges[self.segments[current].edge]
            if (
                edge.kind == EdgeKind.ABSTRACT_MOVE
                or edge.kind == EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
            ):
                return edge.name
            if (
                edge.kind != EdgeKind.ENTITY_MOVE
                and edge.kind != EdgeKind.SELFIE
            ):
                return NONE
            current = self.segments[current].prev
        return NONE

    # --- trips ----------------------------------------------------------

    def _is_trip(self, graph: Graph, tree: Int) -> Bool:
        """Return True if a tree node is an entity call into another
        subgraph."""
        var edge = self.trees[tree].edge_from_parent
        return edge != NONE and (
            graph.edges[edge].kind == EdgeKind.ENTITY_MOVE
            or graph.edges[edge].kind == EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
        )

    def _has_trip(self, graph: Graph, tree: Int) -> Bool:
        """Return True if a requirement tree goes to another subgraph."""
        if self._is_trip(graph, tree):
            return True
        for requirement in self.trees[tree].requirements:
            if self._has_trip(graph, requirement):
                return True
        for child in self.trees[tree].children:
            if self._has_trip(graph, child):
                return True
        return False

    def _trips_in(
        self,
        graph: Graph,
        store: Store,
        tree: Int,
        at_object: Bool,
        mut entered: List[Int],
    ) -> Int:
        """Return what the trips of a requirement tree cost, as upstream
        `trips_in`: a call with its key for each.

        At the object where the tree starts, a trip into a subgraph of
        `entered` is the same call, so it is free. A new one goes into
        `entered`. Below a field it is another object, and every trip counts.
        """
        var cost = 0
        var children_at_object = at_object
        ref node = self.trees[tree]
        if self._is_trip(graph, tree):
            var subgraph = graph.nodes[node.node_index].subgraph
            if not at_object:
                cost += graph.edges[node.edge_from_parent].cost(store)
            elif subgraph not in entered:
                cost += graph.edges[node.edge_from_parent].cost(store)
                entered.append(subgraph)
        elif (
            node.edge_from_parent != NONE
            and graph.edges[node.edge_from_parent].kind == EdgeKind.FIELD_MOVE
        ):
            children_at_object = False
        for requirement in node.requirements:
            cost += self._trips_in(
                graph, store, requirement, at_object, entered
            )
        for child in node.children:
            cost += self._trips_in(
                graph, store, child, children_at_object, entered
            )
        return cost

    def object_sources(
        self,
        graph: Graph,
        store: Store,
        path: OperationPath,
        mut came_from: List[Int],
    ) -> List[Int]:
        """Return the subgraphs that the plan fetches the object of a path
        from, as upstream `object_sources`: the one it is in, and the ones it
        went through, with their keys, since the field that got it.

        Args:
            graph: The graph.
            store: The store with the names.
            path: The path.
            came_from: The nodes the object came from. They are added here.

        Returns:
            The subgraph names, as symbols.
        """
        var entered: List[Int] = [graph.nodes[self.tail(path)].subgraph]
        var current = path.last_segment
        while current != NONE:
            ref segment = self.segments[current]
            ref edge = graph.edges[segment.edge]
            if edge.kind == EdgeKind.FIELD_MOVE:
                break
            if segment.requirement_tree != NONE:
                _ = self._trips_in(
                    graph, store, segment.requirement_tree, True, entered
                )
            entered.append(graph.nodes[edge.head].subgraph)
            came_from.append(edge.head)
            current = segment.prev
        return entered^

    def _requirement_trips(
        self,
        graph: Graph,
        store: Store,
        path: OperationPath,
        kind: EdgeKind,
        requirement: Int,
    ) -> Int:
        """Return what it costs to get the key or the `@requires` of an edge,
        on top of the edge, as upstream `requirement_trips`.

        A `@requires` trip needs a key too, sent from where the object came
        from. When only the subgraph of the field has it, that subgraph is
        fetched for the key first and for the field after: a trip more.
        """
        # Most keys are fields of the subgraph the path is in.
        if not self._has_trip(graph, requirement):
            return 0
        var came_from = List[Int]()
        var entered = self.object_sources(graph, store, path, came_from)
        var before = len(entered)
        var trips = self._trips_in(graph, store, requirement, True, entered)
        if kind != EdgeKind.FIELD_MOVE or len(entered) == before:
            return trips
        for trip in self.trees[requirement].children:  # pragma: no branch
            # The requirement has a trip.
            if not self._is_trip(graph, trip):
                continue
            var subgraph = graph.nodes[self.trees[trip].node_index].subgraph
            if subgraph in entered[before:] and not self._any_has_key(
                graph, came_from, trip
            ):
                return trips + NON_FIELD_MOVE_COST
        return trips

    def _any_has_key(self, graph: Graph, nodes: List[Int], trip: Int) -> Bool:
        """Return True if one of the nodes has every field of the key of a
        trip."""
        for node in nodes:
            var has_all = True
            for key in self.trees[trip].requirements:
                for field in self.trees[key].children:  # pragma: no branch
                    # A key has at least one field.
                    ref edge = graph.edges[self.trees[field].edge_from_parent]
                    if (
                        edge.kind == EdgeKind.FIELD_MOVE
                        and not graph.has_field(node, edge.name)
                    ):
                        has_all = False
            if has_all:
                return True
        return False

    def requirement_cost(
        self,
        graph: Graph,
        store: Store,
        path: OperationPath,
        start: OperationPath,
        entered: List[Int],
    ) -> Int:
        """Return what a path to a requirement of `start` costs, as upstream
        `requirement_cost`. A trip into a subgraph of `entered` is free: the
        fetch graph reads the field in the call that it makes there anyway.

        Args:
            graph: The graph.
            store: The store with the names.
            path: The path to the requirement.
            start: The path that the search started from.
            entered: The `object_sources` of `start`.

        Returns:
            The cost.
        """
        var known = entered.copy()
        var free = 0
        for index in self.segments_after(path, start):  # pragma: no branch
            # A requirement takes at least one move.
            ref segment = self.segments[index]
            # The key of a move is read before it.
            if segment.requirement_tree != NONE:
                _ = self._trips_in(
                    graph, store, segment.requirement_tree, True, known
                )
            ref edge = graph.edges[segment.edge]
            if edge.kind == EdgeKind.FIELD_MOVE:
                break
            if edge.kind == EdgeKind.ENTITY_MOVE:
                var subgraph = graph.nodes[segment.tail].subgraph
                if subgraph in known:
                    free += NON_FIELD_MOVE_COST
                else:
                    known.append(subgraph)
        return max(path.cost - free, 0)

    def segments_after(
        self, path: OperationPath, start: OperationPath
    ) -> List[Int]:
        """Return the segments a path takes after the path it went on from,
        first to last.

        Args:
            path: The path.
            start: The path it went on from.

        Returns:
            The segments.
        """
        var out = List[Int]()
        var depth = self.depth(start)
        var current = path.last_segment
        while current != NONE and self.segments[current].depth > depth:
            out.append(current)
            current = self.segments[current].prev
        out.reverse()
        return out^

    # --- parts of paths -------------------------------------------------

    def can_resolve_union_member(
        self, path: OperationPath, member: Int
    ) -> Bool:
        """Return True if a path is not limited to other union members.

        Args:
            path: The path.
            member: The member, as a symbol.

        Returns:
            Whether the path has no union context, or the member is in it.
        """
        if path.union_context == NONE:
            return True
        return self.unions[path.union_context].can_resolve_member(member)

    def before_segment(
        mut self, graph: Graph, path: OperationPath, segment: Int
    ) -> OperationPath:
        """Return the part of a path before one of its segments, as upstream
        `before_segment`.

        Args:
            graph: The graph.
            path: The path.
            segment: One of its segments.

        Returns:
            The path that ends where the segment starts.
        """
        var previous = self.segments[segment].prev
        var cost = 0
        if previous != NONE:
            cost = self.segments[previous].cumulative_cost
        # The segment is a field move, and only a move to a type leaves the
        # node of a union member. So the path has no union context.
        return OperationPath(path.root_node, previous, cost, NONE, NONE)

    def segments_of(self, path: OperationPath) -> List[Int]:
        """Return the segments of a path, first to last.

        Args:
            path: The path.

        Returns:
            The segment indices.
        """
        var out = List[Int](capacity=self.depth(path))
        var current = path.last_segment
        while current != NONE:
            out.append(current)
            current = self.segments[current].prev
        out.reverse()
        return out^

    def edges_of(self, path: OperationPath) -> List[Int]:
        """Return the edges of a path, first to last.

        Args:
            path: The path.

        Returns:
            The edge indices.
        """
        var out = List[Int]()
        var current = path.last_segment
        while current != NONE:
            out.append(self.segments[current].edge)
            current = self.segments[current].prev
        out.reverse()
        return out^

    def path_text(
        self, graph: Graph, store: Store, path: OperationPath
    ) -> String:
        """Return a path as upstream `pretty_print`.

        Args:
            graph: The graph.
            store: The store with the names.
            path: The path.

        Returns:
            The root node name for an empty path, or the edges.
        """
        var edges = self.edges_of(path)
        if len(edges) == 0:
            return graph.node_name(store, path.root_node)
        var out = graph.edge_text(store, edges[0], False)
        var index = 1
        while index < len(edges):
            out += " "
            out += graph.edge_text(store, edges[index], True)
            index += 1
        return out^

    def requirement_continuation(
        mut self, source: OperationPath, target: OperationPath
    ) -> OperationPath:
        """Return the part of `target` after it leaves `source`, as
        upstream `build_requirement_continuation_path`.

        Args:
            source: The path the requirement check started from.
            target: A path that satisfies part of the requirement.

        Returns:
            The divergent suffix of `target`, with costs relative to the
            divergence point and the union context of `target`.
        """
        # Go up both paths from the same depth. The first segment that
        # differs is the last one that this finds.
        var depth = self.depth(target)
        var length = min(self.depth(source), depth)
        var left = source.last_segment
        for _ in range(self.depth(source) - length):
            left = self.segments[left].prev
        var right = target.last_segment
        for _ in range(depth - length):
            right = self.segments[right].prev
        var common = length - 1
        var shared = right
        for index in range(length - 1, -1, -1):
            var above = self.segments[right].prev
            if self.segments[left].edge != self.segments[right].edge:
                common = index - 1
                shared = above
            left = self.segments[left].prev
            right = above
        var root = source.root_node
        var offset = 0
        if common != NONE:
            root = self.segments[shared].tail
            offset = self.segments[shared].cumulative_cost
        # The segments after the shared part, last to first.
        var rest = List[Int](capacity=depth - common - 1)
        var current = target.last_segment
        for _ in range(depth - common - 1):
            rest.append(current)
            current = self.segments[current].prev
        var previous = NONE
        while len(rest) > 0:
            var copy = self.segments[rest.pop()].copy()
            copy.prev = previous
            copy.depth = depth - common - 1 - len(rest)
            copy.cumulative_cost -= offset
            self.segments.append(copy^)
            previous = len(self.segments) - 1
        var cost = 0
        if previous != NONE:
            cost = self.segments[previous].cumulative_cost
        return OperationPath(
            root, previous, cost, target.union_context, target.held
        )

    # --- trees ----------------------------------------------------------

    def add_tree(mut self, graph: Graph, var node: TreeNode) -> Int:
        """Add a tree node, with its cost.

        Args:
            graph: The graph.
            node: The node.

        Returns:
            Its index.
        """
        var cost = FIELD_COST
        for child in node.children:
            ref found = self.trees[child]
            if (
                found.edge_from_parent != NONE
                and graph.edges[found.edge_from_parent].kind
                == EdgeKind.SUBGRAPH_ENTRYPOINT
            ):
                cost += CROSS_SUBGRAPH_COST
            cost += found.cost
        for requirement in node.requirements:
            cost += CROSS_SUBGRAPH_COST + self.trees[requirement].cost
        if node.context != NONE:
            ref context = self.node_contexts[node.context]
            for requirement in context.requirements:
                cost += self.trees[requirement].cost
            if len(context.resolved) > 0:
                cost += CROSS_SUBGRAPH_COST
        node.cost = cost
        self.trees.append(node^)
        return len(self.trees) - 1

    def with_coordinate(
        mut self, graph: Graph, tree: Int, edge: Int, argument: Int
    ) -> Int:
        """Return a tree marked with the contextual argument it is for.

        Args:
            graph: The graph.
            tree: The tree.
            edge: The field move that has the argument.
            argument: The index in `Edge.context_arguments`.

        Returns:
            The new node.
        """
        var node = self.trees[tree].copy()
        var context = self.context_of(node)
        context.edge = edge
        context.argument = argument
        self.node_contexts.append(context^)
        node.context = len(self.node_contexts) - 1
        return self.add_tree(graph, node^)

    def context_of(self, node: TreeNode) -> NodeContext:
        """Return a copy of the `@fromContext` part of a node.

        Args:
            node: The node.

        Returns:
            The part, or an empty one.
        """
        if node.context == NONE:
            return NodeContext(List[Int](), NONE, NONE, List[Int]())
        return self.node_contexts[node.context].copy()

    def _same_coordinate(self, a: TreeNode, b: TreeNode) -> Bool:
        """Return True if two nodes are for the same contextual argument."""
        if a.context == b.context:
            return True
        var left = self.context_of(a)
        var right = self.context_of(b)
        return left.edge == right.edge and left.argument == right.argument

    def trees_equal(self, a: Int, b: Int) -> Bool:
        """Return True if two tree nodes match, as upstream `PartialEq`.

        Args:
            a: A node.
            b: Another node.

        Returns:
            Whether the graph node, the edge, the field attributes, the
            mutation position and the condition are equal.
        """
        ref left = self.trees[a]
        ref right = self.trees[b]
        return (
            left.node_index == right.node_index
            and left.edge_from_parent == right.edge_from_parent
            and left.has_attributes == right.has_attributes
            and left.alias == right.alias
            and left.args == right.args
            and left.types == right.types
            and left.mutation_field_position == right.mutation_field_position
            and left.cond == right.cond
            and self._same_coordinate(left, right)
        )

    def merge(mut self, graph: Graph, target: Int, source: Int) -> Int:
        """Return a node with the children and requirements of two nodes
        merged, as upstream `merge_nodes`.

        Args:
            graph: The graph.
            target: The node merged into.
            source: The node merged from.

        Returns:
            The new node.
        """
        if (
            len(self.trees[source].children) == 0
            and len(self.trees[source].requirements) == 0
            and self.trees[source].context == NONE
        ):
            return target
        var node = self.trees[target].copy()
        # A merge adds trees and changes none, so the lists of the source can
        # be read in place. It can move `trees`, so each read starts there.
        for index in range(len(self.trees[source].children)):
            self._merge_node(
                graph, node.children, self.trees[source].children[index]
            )
        for index in range(len(self.trees[source].requirements)):
            self._merge_node(
                graph, node.requirements, self.trees[source].requirements[index]
            )
        if self.trees[source].context != NONE:
            var other = self.context_of(self.trees[source])
            var context = self.context_of(node)
            self._merge_list(graph, context.requirements, other.requirements)
            for requirement in other.resolved:
                self._add_resolved(context.resolved, requirement)
            self.node_contexts.append(context^)
            node.context = len(self.node_contexts) - 1
        return self.add_tree(graph, node^)

    def _add_resolved(self, mut target: List[Int], requirement: Int):
        """Add a resolved context requirement, unless an equal one is there."""
        ref new = self.context_requirements[requirement]
        for known in target:
            # The nodes that merge have the same ancestors, so one argument
            # has one ancestor and one selection.
            if self.context_requirements[known].argument == new.argument:
                return
        target.append(requirement)

    def _segment_context(
        mut self, graph: Graph, segments: List[Int], index: Int
    ) -> Int:
        """Return the `@fromContext` part of the tree node of a path segment,
        as upstream `from_path_segment_sequences`."""
        var requirements = List[Int]()
        for later in range(index + 1, len(segments)):
            var needed = self.segments[segments[later]].context
            if needed == NONE:
                continue
            var list = self.context_lists[needed].copy()
            for requirement in list:  # pragma: no branch
                # The field has a context argument.
                var found = self.context_requirements[requirement]
                if later - found.segments_back == index:
                    self._merge_list(graph, requirements, [found.tree])
        var own = self.segments[segments[index]].context
        if own == NONE and len(requirements) == 0:
            return NONE
        var resolved = List[Int]()
        if own != NONE:
            resolved = self.context_lists[own].copy()
        self.node_contexts.append(
            NodeContext(requirements^, NONE, NONE, resolved^)
        )
        return len(self.node_contexts) - 1

    def _merge_list(
        mut self, graph: Graph, mut target: List[Int], source: List[Int]
    ):
        """Merge each source node into the first matching target node, or
        add it, as upstream `merge_query_tree_node_list`."""
        for source_node in source:
            self._merge_node(graph, target, source_node)

    def _merge_node(
        mut self, graph: Graph, mut target: List[Int], source_node: Int
    ):
        """Merge a node into the first matching target node, or add it."""
        for index in range(len(target)):
            if self.trees_equal(target[index], source_node):
                target[index] = self.merge(graph, target[index], source_node)
                return
        target.append(source_node)

    def tree_from_path(
        mut self,
        graph: Graph,
        path: OperationPath,
        mutation_field_position: Int,
    ) -> Int:
        """Return the query tree of one path, as upstream
        `QueryTree::from_path`.

        Args:
            graph: The graph.
            path: The path.
            mutation_field_position: The root mutation field position, or
                `NONE`.

        Returns:
            The root tree node.
        """
        var child = NONE
        var has_context = len(self.context_lists) > 0
        # Only a context needs the segments first to last.
        var segments = self.segments_of(path) if has_context else List[Int]()
        var index = self.depth(path) - 1
        var current = path.last_segment
        while current != NONE:
            var segment = self.segments[current].copy()
            current = segment.prev
            var requirements = List[Int]()
            if segment.requirement_tree != NONE:
                requirements.append(segment.requirement_tree)
            var children = List[Int]()
            if child != NONE:
                children.append(child)
            var context = NONE
            if has_context:
                context = self._segment_context(graph, segments, index)
            child = self.add_tree(
                graph,
                TreeNode(
                    graph.edges[segment.edge].tail,
                    segment.edge,
                    requirements^,
                    children^,
                    segment.has_attributes,
                    segment.alias,
                    segment.args,
                    segment.types,
                    segment.cond,
                    mutation_field_position if index == 0 else NONE,
                    context,
                    0,
                ),
            )
            index -= 1
        var root_children = List[Int]()
        if child != NONE:
            root_children.append(child)
        return self.add_tree(
            graph,
            TreeNode(
                path.root_node,
                NONE,
                List[Int](),
                root_children^,
                False,
                NONE,
                NONE,
                NONE,
                Cond.none(),
                NONE,
                NONE,
                0,
            ),
        )

    def tree_from_paths(
        mut self,
        graph: Graph,
        paths: List[OperationPath],
        mutation_field_position: Int,
    ) -> Int:
        """Return the merged query tree of paths, as upstream
        `QueryTreeNode::from_paths`.

        Args:
            graph: The graph.
            paths: The paths.
            mutation_field_position: The root mutation field position, or
                `NONE`.

        Returns:
            The root tree node, or `NONE` when there are no paths.
        """
        if len(paths) == 0:
            return NONE
        var root = self.tree_from_path(graph, paths[0], mutation_field_position)
        for index in range(1, len(paths)):
            root = self.merge(
                graph,
                root,
                self.tree_from_path(
                    graph, paths[index], mutation_field_position
                ),
            )
        return root
