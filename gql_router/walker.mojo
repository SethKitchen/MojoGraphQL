# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The walk of an operation through the planner graph.

Port of Hive Router `0.6.2` `query_planner/planner/walker/`:
`mod.rs`, `pathfinder.rs`, `best_path.rs`, `excluded.rs`, `utils.rs` and
`error.rs`.

`walk_operation` finds, for each leaf of the operation, the cheapest
paths from a root of the graph. A direct path moves by fields; an indirect
path also moves by entity calls, whose requirements are checked by the
same search.

**Differences from upstream.** Upstream keeps the requirements it has
visited as a set of `TypeAwareSelection` references. This port interns
each requirement by its type and its text, so two equal requirements of
different edges are one entry, as upstream equality has it.
"""

from gql_router.ast import NONE, Cond, ItemKind
from gql_router.federation_spec import OperationKind
from gql_router.graph import (
    EdgeKind,
    Graph,
    PlannerOverrideContext,
    satisfies_override_rules,
)
from gql_router.query_tree import (
    ContextRequirement,
    OperationPath,
    PlanSpace,
)
from gql_router.selection_set import set_text, write_item
from gql_router.store import Store
from gql_router.supergraph_state import DefinitionKind, SupergraphState


@fieldwise_init
struct Target(Copyable, Movable):
    """What a search moves to, as upstream `NavigationTarget`."""

    var field: Int
    """The field item, or `NONE` for a type target."""
    var type_name: Int
    """The type of a type target, as a symbol."""
    var cond: Cond
    """The condition of a type target."""
    var types: Int
    """The types that a type target is planned for, an index into
    `PlanSpace.type_lists`, or `NONE` for only its own type."""
    var subgraph_ids: List[Int]
    """The subgraphs that resolve a field target."""
    var has_subgraph_ids: Bool
    """Whether `subgraph_ids` limits the search."""

    @staticmethod
    def for_field(field: Int) -> Target:
        """Return a field target with no subgraph limit.

        Args:
            field: The field item.

        Returns:
            The target.
        """
        return Target(field, NONE, Cond.none(), NONE, List[Int](), False)

    @staticmethod
    def for_type(type_name: Int, cond: Cond, types: Int = NONE) -> Target:
        """Return a type target.

        Args:
            type_name: The type, as a symbol.
            cond: The condition.
            types: The types that the fragment is planned for, an index into
                `PlanSpace.type_lists`, or `NONE`.

        Returns:
            The target.
        """
        return Target(NONE, type_name, cond, types, List[Int](), False)

    def is_field(self) -> Bool:
        """Return True for a field target.

        Returns:
            Whether `field` is set.
        """
        return self.field != NONE


struct BestPathTracker(Movable):
    """The cheapest paths per subgraph, as upstream `BestPathTracker`."""

    var subgraphs: List[Int]
    """The subgraph name of each path, as a symbol, sorted by name."""
    var paths: List[OperationPath]
    """The cheapest paths of the subgraphs. The paths of one subgraph are
    together and have the same cost."""

    def __init__(out self):
        """Start with no paths."""
        self.subgraphs = List[Int]()
        self.paths = List[OperationPath]()

    def add(
        mut self,
        graph: Graph,
        store: Store,
        space: PlanSpace,
        path: OperationPath,
    ):
        """Keep a path when it is as cheap as the best of its subgraph.

        Args:
            graph: The graph.
            store: The store with the names.
            space: The plan space.
            path: The path.
        """
        var subgraph = graph.nodes[space.tail(path)].subgraph
        var at = 0
        while at < len(self.subgraphs):
            if self.subgraphs[at] == subgraph:
                if path.cost > self.paths[at].cost:
                    return
                if path.cost == self.paths[at].cost:
                    # It goes after the other paths of the subgraph.
                    at += 1
                    continue
                # A cheaper path takes the place of the others.
                _ = self.subgraphs.pop(at)
                _ = self.paths.pop(at)
                continue
            if store.less(subgraph, self.subgraphs[at]):
                break
            at += 1
        self.subgraphs.insert(at, subgraph)
        self.paths.insert(at, path)

    def best_paths(deinit self) -> List[OperationPath]:
        """Return the kept paths, by subgraph name, and end the tracker.

        Returns:
            The paths.
        """
        return self.paths^


comptime LEAF_PATH_WINDOW = 2000
"""How much more than the cheapest path to a leaf a path can cost: two moves
that are not field moves. The plan can take such a path when it makes its trips
anyway."""


def find_leaf_paths(var paths: List[OperationPath]) -> List[OperationPath]:
    """Return the paths to a leaf that the plan chooses from, as upstream
    `find_leaf_paths`.

    Args:
        paths: The best paths of each subgraph.

    Returns:
        The paths within `LEAF_PATH_WINDOW` of the cheapest one.
    """
    if len(paths) == 1:
        return paths^
    var cheapest = Int.max
    for path in paths:  # pragma: no branch
        # There are at least two paths.
        cheapest = min(cheapest, path.cost)
    var out = List[OperationPath]()
    for path in paths:  # pragma: no branch
        # There are at least two paths.
        if path.cost < cheapest + LEAF_PATH_WINDOW:
            out.append(path)
    return out^


def pick_shared_paths(
    space: PlanSpace, start: OperationPath, tied: List[List[OperationPath]]
) -> List[OperationPath]:
    """Pick one path per requirement leaf, as upstream `pick_shared_paths`:
    on a tie, the path whose edges the most leaves use, the first one when
    that ties too.

    Args:
        space: The plan space.
        start: The path that each path goes on from.
        tied: The tied cheapest paths of each leaf.

    Returns:
        One path per leaf that has any.
    """
    var any_tie = False
    for paths in tied:
        if len(paths) > 1:
            any_tie = True
    var counts = Dict[Int, Int]()
    var leaf = 0
    while any_tie and leaf < len(tied):
        var edges = List[Int]()
        for path in tied[leaf]:
            for segment in space.segments_after(path, start):
                var edge = space.segments[segment].edge
                var seen = False
                for known in edges:
                    if known == edge:
                        seen = True
                        break
                if not seen:
                    edges.append(edge)
        for edge in edges:
            counts[edge] = counts.get(edge, 0) + 1
        leaf += 1
    var out = List[OperationPath]()
    for ref paths in tied:
        if len(paths) == 0:
            continue
        if len(paths) == 1:
            out.append(paths[0])
            continue
        var best = 0
        var best_score = -1
        var index = 0
        while index < len(paths):
            var score = 0
            for segment in space.segments_after(paths[index], start):
                score += counts.get(space.segments[segment].edge, 0)
            if score > best_score:
                best_score = score
                best = index
            index += 1
        out.append(paths[best])
    return out^


@fieldwise_init
struct ResolvedOperation(Movable):
    """The best paths of each leaf, grouped by root field, as upstream
    `ResolvedOperation`."""

    var operation_kind: OperationKind
    """The operation kind."""
    var root_field_groups: List[List[List[OperationPath]]]
    """For each root field, the best paths of each of its leaves."""
    var choice_fields: List[Int]
    """The root fields of a mutation or a subscription that more than one
    subgraph can run. Their spot in `root_field_groups` is empty until the
    planner picks a subgraph."""
    var choices: List[List[List[List[OperationPath]]]]
    """For each of `choice_fields`, the paths from each of the subgraphs."""


def requirement_ids(graph: Graph, store: Store) -> List[Int]:
    """Intern the requirements of every edge by type and text.

    Args:
        graph: The graph.
        store: The store with the selections.

    Returns:
        For each edge, the id of its requirements, or `NONE`.
    """
    var ids = Dict[String, Int]()
    var out = List[Int]()
    var index = 0
    while index < len(graph.edges):
        ref edge = graph.edges[index]
        index += 1
        if edge.requirements == NONE:
            out.append(NONE)
            continue
        var key = store.name(edge.requirement_type) + set_text(
            store, edge.requirements
        )
        var found = ids.get(key)
        if found:
            out.append(found.value())
        else:
            var id = len(ids)
            ids[key^] = id
            out.append(id)
    return out^


@fieldwise_init
struct EdgeRequirements(Movable):
    """What an edge needs, as upstream `EdgeRequirements`."""

    var paths: List[OperationPath]
    """The paths to the required fields; empty for none."""
    var context: Int
    """The context values, an index into `PlanSpace.context_lists`, or
    `NONE`."""


@fieldwise_init
struct _MoveRequirement(Copyable, Movable):
    """A requirement selection and the paths it starts from."""

    var paths: Int
    """The index of the path list in the search."""
    var selection: Int
    """The selection item."""


def _same_field_identity(store: Store, a: Int, b: Int) -> Bool:
    """Return True for two fields of one name and the same arguments."""
    return (
        store.items[a].name == store.items[b].name
        and store.items[a].args == store.items[b].args
    )


def _contains(list: List[Int], value: Int) -> Bool:
    """Return True if a list holds a value."""
    for item in list:
        if item == value:
            return True
    return False


def _has_type_move(graph: Graph, node: Int, type_name: Int) -> Bool:
    """Return True if a node has a move to an object type."""
    for edge in graph.edges_from(node):
        if (
            graph.edges[edge].kind == EdgeKind.ABSTRACT_MOVE
            and graph.edges[edge].name == type_name
        ):
            return True
    return False


def _no_paths(name: String) -> Error:
    """Return upstream `NoPathsFound`."""
    return Error("No paths found for selection item: " + name)


struct Walker(Movable):
    """The state of one walk, as upstream `PathSearch`."""

    var space: PlanSpace
    """The paths and trees of the plan."""
    var requirement_ids: List[Int]
    """The interned requirements of each edge."""
    var active_edge_checks: List[Int]
    """The `(tail, edge)` pairs whose requirements are being checked."""
    var typename_field: Int
    """A `__typename` field item, the upstream `FieldSelection::new_typename`.
    """
    var stuck_type: Int
    """The type at the field that the last walk found no path to, or `NONE`."""
    var stuck_field: Int
    """The field that the last walk found no path to, or `NONE` when the walk
    failed for another reason."""
    var fragment_types: Dict[Int, Int]
    """The type set of each fragment that is planned for several types, from
    `group_fragments`."""

    def __init__(out self, var requirement_ids: List[Int], typename_field: Int):
        """Start a walker.

        Args:
            requirement_ids: The value of `requirement_ids` for the graph.
            typename_field: A `__typename` field item.
        """
        self.space = PlanSpace()
        self.requirement_ids = requirement_ids^
        self.active_edge_checks = List[Int]()
        self.typename_field = typename_field
        self.stuck_type = NONE
        self.stuck_field = NONE
        self.fragment_types = Dict[Int, Int]()

    def _unreachable_field(
        mut self,
        graph: Graph,
        store: Store,
        paths: List[OperationPath],
        name: Int,
    ) -> Error:
        """Return upstream `NoPathsFound` for a field, and keep the type that
        the paths to it were at, as upstream `unreachable_field`."""
        if len(paths) > 0:
            self.stuck_type = graph.nodes[self.space.tail(paths[0])].name
            self.stuck_field = name
        return _no_paths(store.name(name))

    # --- helpers --------------------------------------------------------

    def _type_condition_matches(
        self, state: SupergraphState, current: Int, condition: Int
    ) -> Bool:
        """Return True if a type is the condition, implements it, or is one
        of its union members."""
        if current == condition:
            return True
        var found = state.interface_to_object_types.get(condition)
        if found:
            return _contains(found.value(), current)
        var definition = state.definition(condition)
        return definition != NONE and _contains(
            state.definitions[definition].union_types, current
        )

    def _advance(
        mut self,
        graph: Graph,
        store: Store,
        path: OperationPath,
        edge: Int,
        requirement: Int,
        context: Int,
        target: Target,
    ) -> OperationPath:
        """Advance a path toward a target."""
        return self.space.advance(
            graph,
            store,
            path,
            edge,
            requirement,
            context,
            target.field,
            target.cond,
            target.types,
        )

    # --- direct paths ---------------------------------------------------

    def find_direct_paths(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        target: Target,
    ) raises -> List[OperationPath]:
        """Return the paths one move longer that reach a target, as
        upstream `find_direct_paths`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            ctx: The override context.
            path: The path.
            target: The target.

        Returns:
            The paths.

        Raises:
            Error: When a requirement search fails.
        """
        var out = List[OperationPath]()
        if not target.is_field() and not self.space.can_resolve_union_member(
            path, target.type_name
        ):
            return out^
        var name = target.type_name
        if target.is_field():
            name = store.items[target.field].name
            # A path that knows its object type, but is at an interface again
            # after a key move, can only read a field that the type resolves
            # in that subgraph.
            var narrowed = self.space.narrowed_to(graph, path)
            if narrowed != NONE and not graph.field_resolvable_for(
                store, self.space.tail(path), narrowed, name, ctx
            ):
                return out^
        var edge = graph.first_out[self.space.tail(path)]
        while edge != NONE:
            ref found = graph.edges[edge]
            var matches: Bool
            if target.is_field():
                matches = (
                    found.kind == EdgeKind.FIELD_MOVE
                    or found.kind == EdgeKind.REENTRY_MOVE
                ) and found.name == name
            else:
                matches = (
                    found.kind == EdgeKind.ABSTRACT_MOVE
                    or found.kind == EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
                ) and found.name == name
            if matches:
                var advanced = self._try_advance_direct_path(
                    graph, store, state, ctx, path, edge, target
                )
                if advanced:
                    out.append(advanced.value())
            edge = found.next_out
        return out^

    def _try_advance_direct_path(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        edge: Int,
        target: Target,
    ) raises -> Optional[OperationPath]:
        """Advance a path by an edge whose requirements are met."""
        var satisfied = self.can_satisfy_edge(
            graph,
            store,
            state,
            ctx,
            edge,
            path,
            List[Int](),
            List[Int](),
            False,
        )
        if not satisfied:
            return None
        ref needed = satisfied.value()
        var tree = self.space.tree_from_paths(graph, needed.paths, NONE)
        return self._advance(
            graph, store, path, edge, tree, needed.context, target
        )

    def find_self_referencing_direct_path(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        type_name: Int,
        cond: Cond,
    ) raises -> Optional[OperationPath]:
        """Return the path one selfie longer, as upstream
        `find_self_referencing_direct_path`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            ctx: The override context.
            path: The path.
            type_name: The type condition, as a symbol.
            cond: The condition.

        Returns:
            The path, or None when the type has no selfie of that name.

        Raises:
            Error: When the requirements of the edge cannot be checked.
        """
        var edge = graph.first_out[self.space.tail(path)]
        while edge != NONE:
            ref found = graph.edges[edge]
            if found.kind == EdgeKind.SELFIE and found.name == type_name:
                # A selfie has no requirements, so it always advances.
                return self._try_advance_direct_path(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    edge,
                    Target.for_type(type_name, cond),
                )
            edge = found.next_out
        return None

    # --- indirect paths -------------------------------------------------

    def find_indirect_paths(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        target: Target,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
    ) raises -> List[OperationPath]:
        """Return the cheapest paths to a target through entity calls, as
        upstream `find_indirect_paths`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            ctx: The override context.
            path: The path.
            target: The target.
            excluded_graphs: The subgraphs not to call, as name symbols.
            excluded_requirements: The requirement ids already visited.

        Returns:
            The cheapest paths, by subgraph.

        Raises:
            Error: When the path tail is a root, or a search fails.
        """
        var tracker = BestPathTracker()
        # Pairs of a tail and the type that the path got down to.
        var seen = List[Tuple[Int, Int]]()
        var tail_node = self.space.tail(path)
        var source_graph = graph.nodes[tail_node].subgraph
        if source_graph == NONE:
            raise Error("Tail node missing info")
        var current_type = graph.nodes[tail_node].name
        if not target.is_field() and not self.space.can_resolve_union_member(
            path, target.type_name
        ):
            return List[OperationPath]()
        var queue_graphs: List[List[Int]] = [excluded_graphs.copy()]
        var queue_requirements: List[List[Int]] = [excluded_requirements.copy()]
        var queue_paths: List[OperationPath] = [path]
        while len(queue_paths) > 0:
            var visited_graphs = queue_graphs.pop()
            var visited_requirements = queue_requirements.pop()
            var current = queue_paths.pop()
            var current_tail = self.space.tail(current)
            # A field of an interface depends on the type of the object too.
            var state_key = (
                current_tail,
                self.space.narrowed_to(graph, current),
            )
            var searched = False
            for known in seen:
                if known[0] == state_key[0] and known[1] == state_key[1]:
                    searched = True
                    break
            if searched:
                continue
            seen.append(state_key)
            var edge = graph.first_out[current_tail]
            while edge != NONE:
                ref found = graph.edges[edge]
                var next_edge = found.next_out
                if (
                    found.kind != EdgeKind.ENTITY_MOVE
                    and found.kind != EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
                ):
                    edge = next_edge
                    continue
                ref edge_tail = graph.nodes[found.tail]
                var tail_graph = edge_tail.subgraph
                if target.has_subgraph_ids and not _contains(
                    target.subgraph_ids, edge_tail.subgraph_index
                ):
                    edge = next_edge
                    continue
                if _contains(visited_graphs, tail_graph):
                    edge = next_edge
                    continue
                if (
                    tail_graph == source_graph
                    and found.kind != EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
                ):
                    edge = next_edge
                    continue
                # An entity move and a type move always have requirements.
                if (
                    target.is_field()
                    and self._requirements_depend_on_target_field(
                        store,
                        state,
                        current_type,
                        found.requirement_type,
                        found.requirements,
                        target.field,
                    )
                ):
                    edge = next_edge
                    continue
                # An entity move and a type move always have requirements.
                var requirement_id = self.requirement_ids[edge]
                if _contains(visited_requirements, requirement_id):
                    edge = next_edge
                    continue
                var new_graphs = visited_graphs.copy()
                new_graphs.append(tail_graph)
                var satisfied = self.can_satisfy_edge(
                    graph,
                    store,
                    state,
                    ctx,
                    edge,
                    current,
                    new_graphs,
                    visited_requirements,
                    False,
                )
                if not satisfied:
                    edge = next_edge
                    continue
                ref needed = satisfied.value()
                var tree = self.space.tree_from_paths(graph, needed.paths, NONE)
                var next_path = self._advance(
                    graph, store, current, edge, tree, needed.context, target
                )
                var direct = self.find_direct_paths(
                    graph, store, state, ctx, next_path, target
                )
                for direct_path in direct:
                    tracker.add(graph, store, self.space, direct_path)
                if len(direct) > 0:
                    edge = next_edge
                    continue
                var next_requirements = visited_requirements.copy()
                next_requirements.append(requirement_id)
                queue_graphs.append(new_graphs^)
                queue_requirements.append(next_requirements^)
                queue_paths.append(next_path)
                edge = next_edge
        return tracker^.best_paths()

    # --- requirements ---------------------------------------------------

    def can_satisfy_edge(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        edge: Int,
        path: OperationPath,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
    ) raises -> Optional[EdgeRequirements]:
        """Return the paths that satisfy an edge's requirements, as upstream
        `can_satisfy_edge`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            ctx: The override context.
            edge: The edge.
            path: The path the edge leaves.
            excluded_graphs: The subgraphs not to call.
            excluded_requirements: The requirement ids already visited.
            use_only_direct_edges: Whether to skip entity calls.

        Returns:
            The paths to the requirements, empty when there are none, or
            `None` when they cannot be met, or the edge is already being
            checked from this tail.

        Raises:
            Error: When a search fails.
        """
        var key = (self.space.tail(path) << 32) | edge
        if key in self.active_edge_checks:
            return None
        self.active_edge_checks.append(key)
        # Nothing below raises for a path that leaves a subgraph type, so
        # the check is always removed again, and it is the last one. `walk_operation` also starts
        # from an empty set.
        var result = self._check_edge_requirements(
            graph,
            store,
            state,
            ctx,
            edge,
            path,
            excluded_graphs,
            excluded_requirements,
            use_only_direct_edges,
        )
        _ = self.active_edge_checks.pop()
        return result^

    def _check_edge_requirements(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        edge: Int,
        path: OperationPath,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
    ) raises -> Optional[EdgeRequirements]:
        """Check the requirements of an edge, as upstream
        `check_edge_requirements`."""
        ref found = graph.edges[edge]
        if not satisfies_override_rules(store, found, ctx):
            return None
        var paths = List[OperationPath]()
        if found.requirements != NONE:
            var resolved = self._resolve_requirements(
                graph,
                store,
                state,
                ctx,
                path,
                found.requirements,
                excluded_graphs,
                excluded_requirements,
                use_only_direct_edges,
                False,
            )
            if not resolved:
                return None
            paths = resolved.take()
        var context = NONE
        if len(found.context_arguments) > 0:
            var resolved = self._resolve_context(
                graph,
                store,
                state,
                ctx,
                edge,
                path,
                excluded_graphs,
                excluded_requirements,
                use_only_direct_edges,
            )
            if not resolved:
                return None
            context = resolved.value()
        return EdgeRequirements(paths^, context)

    def _has_own_key(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        edge: Int,
        path: OperationPath,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
    ) raises -> Bool:
        """Return True if the subgraph of a field has a key of the parent
        type that the path can satisfy there."""
        var parent = graph.edges[edge].head
        for key_edge in graph.edges_from(parent):  # pragma: no branch
            # The field is an edge of the parent.
            if graph.edges[key_edge].kind != EdgeKind.ENTITY_MOVE:
                continue
            ref destination = graph.nodes[graph.edges[key_edge].tail]
            if (
                destination.name != graph.nodes[parent].name
                or destination.subgraph != graph.nodes[parent].subgraph
            ):
                continue
            var satisfied = self.can_satisfy_edge(
                graph,
                store,
                state,
                ctx,
                key_edge,
                path,
                excluded_graphs,
                excluded_requirements,
                True,
            )
            if satisfied:
                return True
        return False

    def _tree_cost(self, graph: Graph, store: Store, tree: Int) -> Int:
        """Return the cost of the edges of a context requirement tree."""
        ref node = self.space.trees[tree]
        var cost = 0
        if node.edge_from_parent != NONE:
            cost += graph.edges[node.edge_from_parent].cost(store)
        if node.context != NONE:
            for needed in self.space.node_contexts[node.context].resolved:
                cost += self.space.context_requirements[needed].cost
        for child in node.children:
            cost += self._tree_cost(graph, store, child)
        return cost

    def _resolve_context(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        edge: Int,
        path: OperationPath,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
    ) raises -> Optional[Int]:
        """Find the value of each `@fromContext` argument of a field at the
        nearest ancestor that sets the context, as the context part of
        upstream `check_edge_requirements`.

        The result is an index into `PlanSpace.context_lists`, or `None`
        when an argument has no value."""
        if not self._has_own_key(
            graph,
            store,
            state,
            ctx,
            edge,
            path,
            excluded_graphs,
            excluded_requirements,
        ):
            return None
        var needed = List[Int]()
        for argument in range(
            len(graph.edges[edge].context_arguments)
        ):  # pragma: no branch
            # The caller checks that there is an argument.
            ref wanted = graph.edges[edge].context_arguments[argument]
            var levels = 0
            var back = 0
            var chosen = NONE
            var segment = path.last_segment
            while segment != NONE:
                back += 1
                ref move = graph.edges[self.space.segments[segment].edge]
                if (
                    move.kind == EdgeKind.FIELD_MOVE
                    or move.kind == EdgeKind.REENTRY_MOVE
                ):
                    levels += 1
                    var head = graph.nodes[move.head].name
                    for index in range(len(wanted.types)):
                        if self._type_condition_matches(
                            state, head, wanted.types[index]
                        ):
                            chosen = index
                            break
                    if chosen != NONE:
                        break
                segment = self.space.segments[segment].prev
            if chosen == NONE:
                return None
            var ancestor = self.space.before_segment(graph, path, segment)
            var paths = self._resolve_requirements(
                graph,
                store,
                state,
                ctx,
                ancestor,
                wanted.selections[chosen],
                excluded_graphs,
                excluded_requirements,
                use_only_direct_edges,
                True,
            )
            if not paths:
                return None
            var tree = self.space.tree_from_paths(graph, paths.value(), NONE)
            if tree == NONE:
                tree = self.space.tree_from_path(
                    graph,
                    OperationPath(
                        self.space.tail(ancestor), NONE, 0, NONE, NONE
                    ),
                    NONE,
                )
            var cost = self._tree_cost(graph, store, tree)
            tree = self.space.with_coordinate(graph, tree, edge, argument)
            self.space.context_requirements.append(
                ContextRequirement(argument, chosen, levels, back, cost, tree)
            )
            needed.append(len(self.space.context_requirements) - 1)
        self.space.context_lists.append(needed^)
        return len(self.space.context_lists) - 1

    def _skips_fragment(
        self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        path: OperationPath,
        item: Int,
    ) -> Bool:
        """Return True if a fragment of a context selection is for another
        ancestor type."""
        if store.items[item].kind != ItemKind.FRAGMENT:
            return False
        var condition = store.items[item].name
        var current = graph.nodes[self.space.tail(path)].name
        if state.definitions[
            state.definition(current)
        ].kind == DefinitionKind.OBJECT and not self._type_condition_matches(
            state, current, condition
        ):
            return True
        return not self.space.can_resolve_union_member(path, condition)

    def _resolve_requirements(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        set: Int,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
        skip_inapplicable_fragments: Bool,
    ) raises -> Optional[List[OperationPath]]:
        """Find the paths to every leaf of a required selection, as upstream
        `resolve_requirements`."""
        var path_lists: List[List[OperationPath]] = [[path]]
        var queue = List[_MoveRequirement]()
        var child = store.items[set].first
        while child != NONE:
            if not skip_inapplicable_fragments or not self._skips_fragment(
                graph, store, state, path, child
            ):
                queue.append(_MoveRequirement(0, child))
            child = store.items[child].next
        var tied = List[List[OperationPath]]()
        # The subgraphs that `path` gets its object from, for a leaf with more
        # than one path.
        var entered = List[Int]()
        var head = 0
        while head < len(queue):
            var selection = queue[head].selection
            ref paths = path_lists[queue[head].paths]
            head += 1
            var next_paths: List[OperationPath]
            if store.items[selection].kind == ItemKind.FIELD:
                next_paths = self._field_requirement_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    paths,
                    selection,
                    excluded_graphs,
                    excluded_requirements,
                    use_only_direct_edges,
                )
                if len(next_paths) == 0:
                    return None
                if store.items[selection].first == NONE:
                    if len(queue) == 1 and len(next_paths) == 1:
                        # One leaf with one path leaves nothing to choose.
                        next_paths[0] = self.space.requirement_continuation(
                            path, next_paths[0]
                        )
                        return next_paths^
                    if len(next_paths) > 1 and len(entered) == 0:
                        var came_from = List[Int]()
                        entered = self.space.object_sources(
                            graph, store, path, came_from
                        )
                    tied.append(
                        self._best_requirement_paths(
                            graph, store, path, entered, next_paths
                        )
                    )
            else:
                # A normalized field set has fields and inline fragments.
                next_paths = self._fragment_requirement_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    paths,
                    store.items[selection].name,
                    excluded_graphs,
                    excluded_requirements,
                    use_only_direct_edges,
                )
                if len(next_paths) == 0:
                    return None
            if store.items[selection].first == NONE:
                continue
            var children = store.children(selection)
            path_lists.append(next_paths^)
            var index = len(children) - 1
            while index >= 0:
                queue.append(
                    _MoveRequirement(len(path_lists) - 1, children[index])
                )
                index -= 1
        # Every requirement ends in leaf fields, so `tied` has one entry per
        # leaf and each entry has paths.
        var best = pick_shared_paths(self.space, path, tied)
        var out = List[OperationPath]()
        var at = 0
        while at < len(best):
            out.append(self.space.requirement_continuation(path, best[at]))
            at += 1
        return out^

    def _best_requirement_paths(
        self,
        graph: Graph,
        store: Store,
        start: OperationPath,
        entered: List[Int],
        paths: List[OperationPath],
    ) -> List[OperationPath]:
        """Return the cheapest paths to a requirement leaf, as upstream
        `find_best_requirement_paths`."""
        if len(paths) == 1:
            return paths.copy()
        var out = List[OperationPath]()
        var cheapest = Int.max
        for path in paths:  # pragma: no branch
            # There are at least two paths.
            var cost = self.space.requirement_cost(
                graph, store, path, start, entered
            )
            if cost < cheapest:
                cheapest = cost
                out.clear()
            if cost == cheapest:
                out.append(path)
        return out^

    def _field_requirement_paths(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        paths: List[OperationPath],
        field: Int,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
    ) raises -> List[OperationPath]:
        """Return the paths to a required field, as upstream
        `validate_field_requirement`."""
        var target = Target.for_field(field)
        var has_target_ids = False
        var is_leaf = store.items[field].first == NONE
        var direct_results = List[OperationPath]()
        var indirect_results = List[OperationPath]()
        var at = 0
        while at < len(paths):
            var path = paths[at]
            at += 1
            var direct = self.find_direct_paths(
                graph, store, state, ctx, path, Target.for_field(field)
            )
            var found_leaf = len(direct) > 0 and is_leaf
            for item in direct:
                direct_results.append(item)
            if not use_only_direct_edges and not found_leaf:
                if not has_target_ids:
                    has_target_ids = True
                    var ids = self.field_target_subgraph_ids(
                        graph, store, state, field, paths
                    )
                    if ids:
                        target.subgraph_ids = ids.take()
                        target.has_subgraph_ids = True
                for item in self.find_indirect_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    target,
                    excluded_graphs,
                    excluded_requirements,
                ):
                    indirect_results.append(item)
        for item in indirect_results:
            direct_results.append(item)
        return direct_results^

    def _fragment_requirement_paths(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        paths: List[OperationPath],
        type_name: Int,
        excluded_graphs: List[Int],
        excluded_requirements: List[Int],
        use_only_direct_edges: Bool,
    ) raises -> List[OperationPath]:
        """Return the paths to a required type condition, as upstream
        `validate_fragment_requirement`."""
        # The paths of a requirement are never empty.
        var out = List[OperationPath]()
        var at = 0
        while at < len(paths):
            var path = paths[at]
            at += 1
            var current = graph.nodes[self.space.tail(path)].name
            if self._type_condition_matches(state, current, type_name):
                out.append(path)
            else:
                for item in self.find_direct_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    Target.for_type(type_name, Cond.none()),
                ):
                    out.append(item)
        if use_only_direct_edges:
            return out^
        at = 0
        while at < len(paths):
            for item in self.find_indirect_paths(
                graph,
                store,
                state,
                ctx,
                paths[at],
                Target.for_type(type_name, Cond.none()),
                excluded_graphs,
                excluded_requirements,
            ):
                out.append(item)
            at += 1
        return out^

    def field_target_subgraph_ids(
        self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        field: Int,
        paths: List[OperationPath],
    ) -> Optional[List[Int]]:
        """Return the subgraphs that resolve a field from the tails of
        paths, as upstream `field_target_subgraph_ids`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            field: The field item.
            paths: The paths.

        Returns:
            The sorted subgraph indices, or `None` when there are none.
        """
        var ids = Optional[List[Int]](None)
        var name = store.items[field].name
        for path in paths:
            var parent = graph.nodes[self.space.tail(path)].name
            var definition = state.definition(parent)
            if definition == NONE:
                continue
            var index = state.definitions[definition].field_index(name)
            if index == NONE:
                continue
            ref field_ids = (
                state.definitions[definition].fields[index].resolvable_in
            )
            if not ids:
                ids = field_ids.copy()
                continue
            var all_in = True
            for id in field_ids:
                if not _contains(ids.value(), id):
                    all_in = False
                    break
            if all_in:
                continue
            # `field_ids` has an id that `ids` lacks.
            var merged = ids.value().copy()
            var at = 0
            while at < len(field_ids):
                if not _contains(merged, field_ids[at]):
                    merged.append(field_ids[at])
                at += 1
            sort(merged)
            ids = merged^
        if ids and len(ids.value()) == 0:
            return None
        return ids^

    # --- requirement cycles ---------------------------------------------

    def _requirements_depend_on_target_field(
        self,
        store: Store,
        state: SupergraphState,
        current_type: Int,
        requirement_type: Int,
        requirements: Int,
        target_field: Int,
    ) -> Bool:
        """Return upstream `requirements_depend_on_target_field`."""
        if not self._type_condition_matches(
            state, current_type, requirement_type
        ):
            return False
        var child = store.items[requirements].first
        while child != NONE:
            if self._item_depends(
                store, state, current_type, child, target_field
            ):
                return True
            child = store.items[child].next
        return False

    def _item_depends(
        self,
        store: Store,
        state: SupergraphState,
        current_type: Int,
        requirement: Int,
        target_field: Int,
    ) -> Bool:
        """Return upstream `requirement_item_depends_on_target_field`."""
        ref item = store.items[requirement]
        if item.kind == ItemKind.FIELD:
            if not _same_field_identity(store, requirement, target_field):
                return False
            return self._sets_overlap(
                store, state, current_type, requirement, target_field
            )
        # A normalized field set has fields and inline fragments.
        if not self._type_condition_matches(state, current_type, item.name):
            return False
        var child = item.first
        while child != NONE:
            if self._item_depends(
                store, state, current_type, child, target_field
            ):
                return True
            child = store.items[child].next
        return False

    def _sets_overlap(
        self,
        store: Store,
        state: SupergraphState,
        current_type: Int,
        requirement: Int,
        target: Int,
    ) -> Bool:
        """Return upstream `selection_sets_overlap` of two items' children."""
        if (
            store.items[target].first == NONE
            or store.items[requirement].first == NONE
        ):
            return True
        var target_item = store.items[target].first
        while target_item != NONE:
            var requirement_item = store.items[requirement].first
            while requirement_item != NONE:
                if self._items_overlap(
                    store, state, current_type, requirement_item, target_item
                ):
                    return True
                requirement_item = store.items[requirement_item].next
            target_item = store.items[target_item].next
        return False

    def _items_overlap(
        self,
        store: Store,
        state: SupergraphState,
        current_type: Int,
        requirement: Int,
        target: Int,
    ) -> Bool:
        """Return upstream `selection_items_overlap`."""
        # An item is a field or an inline fragment: normalization inlines
        # every fragment spread.
        ref t = store.items[target]
        ref r = store.items[requirement]
        if t.kind == ItemKind.FIELD:
            if r.kind == ItemKind.FIELD:
                if _same_field_identity(store, target, requirement):
                    return self._sets_overlap(
                        store, state, current_type, target, requirement
                    )
                return False
            if not self._type_condition_matches(state, current_type, r.name):
                return False
            var inner = r.first
            while inner != NONE:
                if self._items_overlap(
                    store, state, current_type, inner, target
                ):
                    return True
                inner = store.items[inner].next
            return False
        if not self._type_condition_matches(state, current_type, t.name):
            return False
        if r.kind == ItemKind.FIELD:
            var inner = t.first
            while inner != NONE:
                if self._items_overlap(
                    store, state, current_type, requirement, inner
                ):
                    return True
                inner = store.items[inner].next
            return False
        if not self._type_condition_matches(state, current_type, r.name):
            return False
        return self._sets_overlap(
            store, state, current_type, requirement, target
        )

    # --- the walk -------------------------------------------------------

    def walk_operation(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        kind: OperationKind,
        selection_set: Int,
    ) raises -> ResolvedOperation:
        """Find the best paths of each leaf of an operation, as upstream
        `walk_operation`.

        Args:
            graph: The graph.
            store: The store with the selections.
            state: The supergraph.
            ctx: The override context.
            kind: The operation kind.
            selection_set: The operation's root selection set.

        Returns:
            The best paths of each leaf, by root field.

        Raises:
            Error: When the root is missing, or a selection has no path.
        """
        self.active_edge_checks.clear()
        # A root of the supergraph has an entrypoint into each subgraph
        # that resolves one of its fields.
        var entrypoints = graph.entrypoints(kind)
        var initial = List[OperationPath]()
        var at = 0
        while at < len(entrypoints):
            initial.append(
                self.space.new_entrypoint(graph, store, entrypoints[at])
            )
            at += 1
        # A mutation field must run in one subgraph, or its side effects
        # happen twice. Two event streams of a subscription cannot be put
        # together. So the walk of such a field starts from one entrypoint at
        # a time, and the planner picks one of the walks.
        var one_subgraph = kind != OperationKind.QUERY and len(initial) > 1
        var groups = List[List[List[OperationPath]]]()
        var choice_fields = List[Int]()
        var all_choices = List[List[List[List[OperationPath]]]]()
        for root_item in store.children(selection_set):
            if not one_subgraph:
                groups.append(
                    self._walk_root_field(
                        graph, store, state, ctx, root_item, initial
                    )
                )
                continue
            var choices = List[List[List[OperationPath]]]()
            for entrypoint in initial:  # pragma: no branch
                # A root type is in at least one subgraph.
                try:
                    choices.append(
                        self._walk_root_field(
                            graph, store, state, ctx, root_item, [entrypoint]
                        )
                    )
                except:
                    # The only error of a walk is that there are no paths.
                    continue
            if len(choices) == 0:
                # The walk from all the entrypoints gives the error to show.
                # When it finds paths, it splits the field across subgraphs,
                # and that is never a plan.
                _ = self._walk_root_field(
                    graph, store, state, ctx, root_item, initial
                )
                self.stuck_field = NONE
                var text = String()
                write_item(store, text, root_item)
                raise _no_paths(text)
            if len(choices) == 1:
                groups.append(choices[0].copy())
                continue
            choice_fields.append(len(groups))
            all_choices.append(choices^)
            groups.append(List[List[OperationPath]]())
        return ResolvedOperation(kind, groups^, choice_fields^, all_choices^)

    def _walk_root_field(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        root_item: Int,
        initial: List[OperationPath],
    ) raises -> List[List[OperationPath]]:
        """Find the paths to every leaf of a root field, as upstream
        `root_field`."""
        self.active_edge_checks.clear()
        var stack_items: List[Int] = [root_item]
        var stack_paths: List[List[OperationPath]] = [initial.copy()]
        var per_leaf = List[List[OperationPath]]()
        while len(stack_items) > 0:
            var item = stack_items.pop()
            var paths = stack_paths.pop()
            var next_items = List[Int]()
            var next_paths = List[List[OperationPath]]()
            self._process_selection(
                graph,
                store,
                state,
                ctx,
                item,
                paths,
                False,
                next_items,
                next_paths,
                per_leaf,
            )
            var index = len(next_items) - 1
            while index >= 0:
                stack_items.append(next_items[index])
                stack_paths.append(next_paths.pop())
                index -= 1
        return per_leaf^

    def _process_selection(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        item: Int,
        paths: List[OperationPath],
        local_only: Bool,
        mut next_items: List[Int],
        mut next_paths: List[List[OperationPath]],
        mut per_leaf: List[List[OperationPath]],
    ) raises:
        """Resolve one selection, as upstream `process_selection`. Only a
        fragment looks at `local_only`: a field can always jump."""
        if store.items[item].kind == ItemKind.FRAGMENT:
            self._process_inline_fragment(
                graph,
                store,
                state,
                ctx,
                item,
                paths,
                local_only,
                next_items,
                next_paths,
                per_leaf,
            )
        else:
            # Normalization inlines every fragment spread.
            self._process_field(
                graph,
                store,
                state,
                ctx,
                item,
                paths,
                next_items,
                next_paths,
                per_leaf,
            )

    def _process_selection_set(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        set: Int,
        paths: List[OperationPath],
        local_only: Bool,
        mut next_items: List[Int],
        mut next_paths: List[List[OperationPath]],
        mut per_leaf: List[List[OperationPath]],
    ) raises:
        """Resolve each selection of a set, as upstream
        `process_selection_set`."""
        for child in store.children(set):
            self._process_selection(
                graph,
                store,
                state,
                ctx,
                child,
                paths,
                local_only,
                next_items,
                next_paths,
                per_leaf,
            )

    def _applies_at(
        self,
        graph: Graph,
        state: SupergraphState,
        path: OperationPath,
        type_condition: Int,
        possible: List[Int],
    ) -> Bool:
        """Return True if a fragment applies to every object at the tail of a
        path, as upstream `applies_at`. `possible` has the object types of the
        fragment's type when that is abstract."""
        var name = graph.nodes[self.space.tail(path)].name
        if name == type_condition or name in possible:
            return True
        # Normalization keeps a fragment on an abstract type only below a field
        # of that type. So each object of a narrower type is of that type too.
        return len(possible) > 0

    def _held_type_path(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        fragment: Int,
    ) raises -> Optional[OperationPath]:
        """Keep the condition of a fragment on the type that a narrowed field
        holds, as upstream `on_held_type`.

        The node of such a field has no selfie in a subgraph without the
        interface. When the field holds one type there, the condition goes on
        the move to that type. When it holds more, the condition goes on the
        selfie of the narrowed type.
        """
        ref item = store.items[fragment]
        var cond = Cond(item.skip, item.include)
        ref node = graph.nodes[self.space.tail(path)]
        if node.union_object == NONE:
            return None
        var held = node.union_object
        if not node.is_union_members():
            if path.held == NONE or len(self.space.type_lists[path.held]) != 1:
                return self.find_self_referencing_direct_path(
                    graph, store, state, ctx, path, held, cond
                )
            held = self.space.type_lists[path.held][0]
        var direct = self.find_direct_paths(
            graph,
            store,
            state,
            ctx,
            path,
            Target.for_type(held, cond),
        )
        if len(direct) == 0:
            return None
        return direct[0]

    def _process_inline_fragment(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        fragment: Int,
        paths: List[OperationPath],
        local_only: Bool,
        mut next_items: List[Int],
        mut next_paths: List[List[OperationPath]],
        mut per_leaf: List[List[OperationPath]],
    ) raises:
        """Resolve an inline fragment, as upstream
        `process_inline_fragment`.

        A fragment on the type at the tail of a path applies to every object
        there, so there is nothing to look for. Without a condition, the path
        goes to the selections of the fragment. With one, the
        path keeps the fragment through a selfie edge.
        """
        var type_condition = store.items[fragment].name
        var cond = Cond(
            store.items[fragment].skip, store.items[fragment].include
        )
        var possible = state.possible_types(type_condition)
        var found = List[OperationPath]()
        var is_at_the_type = False
        var types = self.fragment_types.get(fragment)
        if types:
            self._find_planned_types(
                graph,
                store,
                state,
                ctx,
                store.type_sets[types.value()],
                cond,
                paths,
                local_only,
                found,
            )
        else:
            for path in paths:  # pragma: no branch
                # A selection always comes with paths.
                if path.held != NONE and not self._holds(
                    path.held, type_condition, possible
                ):
                    is_at_the_type = is_at_the_type or self._applies_at(
                        graph, state, path, type_condition, possible
                    )
                    continue
                if self._applies_at(
                    graph, state, path, type_condition, possible
                ):
                    is_at_the_type = True
                    if not cond.is_some():
                        found.append(path)
                        continue
                    var kept = self.find_self_referencing_direct_path(
                        graph,
                        store,
                        state,
                        ctx,
                        path,
                        graph.nodes[self.space.tail(path)].name,
                        cond,
                    )
                    if not kept:
                        kept = self._held_type_path(
                            graph, store, state, ctx, path, fragment
                        )
                    if kept:
                        found.append(kept.value())
                        continue
                _ = self._advance_to_type(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    Target.for_type(type_condition, cond),
                    local_only,
                    found,
                )
        if len(found) == 0:
            # A path at the type means that the type can be there, and the
            # fields of the fragment would be fetched nowhere. A fragment for
            # several types keeps every path at one of them.
            if is_at_the_type:
                self.stuck_field = NONE
                raise _no_paths(store.name(type_condition))
            per_leaf.append(
                self._typename_leaf(graph, store, state, ctx, paths)
            )
            return
        self._process_selection_set(
            graph,
            store,
            state,
            ctx,
            fragment,
            found,
            local_only,
            next_items,
            next_paths,
            per_leaf,
        )

    def _advance_to_type(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        path: OperationPath,
        target: Target,
        local_only: Bool,
        mut found: List[OperationPath],
    ) raises -> Bool:
        """Add the paths that go on to a type, as upstream `advance` in
        `process_inline_fragment`. Return False when there are none."""
        var before = len(found)
        var direct = self.find_direct_paths(
            graph, store, state, ctx, path, target
        )
        if len(direct) > 0:
            found.append(direct[0])
        if not local_only:
            # The best path of each subgraph: the fields of the fragment can
            # be in only one of them.
            found.extend(
                self.find_indirect_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    target,
                    List[Int](),
                    List[Int](),
                )
            )
        return len(found) > before

    def _find_planned_types(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        types: List[Int],
        cond: Cond,
        paths: List[OperationPath],
        local_only: Bool,
        mut found: List[OperationPath],
    ) raises:
        """Add the paths to a fragment that is planned for several types, as
        the group part of upstream `process_inline_fragment`.

        A path at one of the types stays there. Another path takes the first
        type, by name, that its field leads to, and plans the other types that
        the field leads to with it. So the paths at the members of a union
        field make one path for the field. A path that cannot take that type
        takes, at the end, a type that no other path got to.
        """
        var covered = List[Int]()
        var missed_paths = List[OperationPath]()
        var missed_types = List[List[Int]]()
        for path in paths:  # pragma: no branch
            # A selection always comes with paths.
            var name = graph.nodes[self.space.tail(path)].name
            if name in types:
                # An object type has a selfie in each subgraph.
                var kept = path
                if cond.is_some():
                    kept = self.find_self_referencing_direct_path(
                        graph, store, state, ctx, path, name, cond
                    ).value()
                found.append(kept)
                continue
            var held = List[Int]()
            for type_name in types:  # pragma: no branch
                # There are at least two types.
                if (
                    path.held == NONE
                    or type_name in self.space.type_lists[path.held]
                ):
                    held.append(type_name)
            var reachable = self._reachable_types(graph, path, held)
            if len(reachable) > 0:
                if self._advance_to_type(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    Target.for_type(
                        reachable[0], cond, self.space.type_list(reachable)
                    ),
                    local_only,
                    found,
                ):
                    covered.extend(reachable^)
                else:
                    missed_paths.append(path)
                    missed_types.append(reachable^)
                continue
            # The path moves to none of them itself, but another subgraph can
            # have one.
            for type_name in held:
                if self._advance_to_type(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    Target.for_type(type_name, cond),
                    local_only,
                    found,
                ):
                    break
        for index in range(len(missed_paths)):
            for type_name in missed_types[index]:  # pragma: no branch
                # The path can reach at least one type.
                if type_name not in covered and self._advance_to_type(
                    graph,
                    store,
                    state,
                    ctx,
                    missed_paths[index],
                    Target.for_type(
                        type_name,
                        cond,
                        self.space.type_list(missed_types[index]),
                    ),
                    local_only,
                    found,
                ):
                    break

    def _reachable_types(
        self, graph: Graph, path: OperationPath, types: List[Int]
    ) -> List[Int]:
        """Return the types that can be where a path is, as upstream
        `reachable_types`.

        A field that returns a union or an interface leads to a node for each
        type, each with its own type move. A narrowed field has the move only
        in some subgraphs."""
        # The edge that got to this object. A `... on Union @include` around
        # the fragment adds a selfie, which does not move.
        var segment = path.last_segment
        while (
            graph.edges[self.space.segments[segment].edge].kind
            == EdgeKind.SELFIE
        ):
            segment = self.space.segments[segment].prev
        ref last = graph.edges[self.space.segments[segment].edge]
        var nodes: List[Int] = [last.tail]
        if last.kind == EdgeKind.FIELD_MOVE:
            for edge in graph.edges_from(last.head):  # pragma: no branch
                # `last` is one of these edges.
                ref other = graph.edges[edge]
                if (
                    other.kind == EdgeKind.FIELD_MOVE
                    and other.name == last.name
                ):
                    nodes.append(other.tail)
        var out = List[Int]()
        for type_name in types:
            if path.union_context != NONE:
                var shared = self.space.unions[path.union_context].shared
                if (
                    shared != NONE
                    and type_name not in self.space.type_lists[shared]
                ):
                    continue
            for node in nodes:  # pragma: no branch
                # There is at least the tail of the path.
                if _has_type_move(graph, node, type_name):
                    out.append(type_name)
                    break
        return out^

    def _holds(self, held: Int, type_name: Int, possible: List[Int]) -> Bool:
        """Return True if a narrowed field can hold an object of a type."""
        for name in self.space.type_lists[held]:
            if name == type_name or name in possible:
                return True
        return False

    def _typename_leaf(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        paths: List[OperationPath],
    ) raises -> List[OperationPath]:
        """Return the paths to `__typename`, for a selection that has nothing
        else to read, as upstream `typename_leaf`."""
        var tracker = BestPathTracker()
        for path in paths:  # pragma: no branch
            # A selection always comes with paths.
            var direct = self.find_direct_paths(
                graph,
                store,
                state,
                ctx,
                path,
                Target.for_field(self.typename_field),
            )
            if len(direct) == 0:
                self.stuck_field = NONE
                raise _no_paths("__typename")
            for found in direct:  # pragma: no branch
                # There is at least one path.
                tracker.add(graph, store, self.space, found)
        return find_leaf_paths(tracker^.best_paths())

    def _hold_narrowed_types(
        mut self, graph: Graph, mut paths: List[OperationPath]
    ):
        """Set the types that a narrowed field holds: those that every
        subgraph of the paths returns, as upstream `hold_narrowed_types`."""
        if len(graph.narrowed_fields) == 0:
            return
        var held = List[Int]()
        var is_known = False
        for path in paths:  # pragma: no branch
            # A selection always comes with paths.
            ref edge = graph.edges[self.space.segments[path.last_segment].edge]
            if edge.kind != EdgeKind.FIELD_MOVE:
                continue
            ref head = graph.nodes[edge.head]
            var returned = graph.narrowed_types(
                head.name, edge.name, head.subgraph
            )
            if len(returned) == 0:
                continue
            if not is_known:
                is_known = True
                held = returned^
                continue
            var kept = List[Int]()
            for name in held:
                if name in returned:
                    kept.append(name)
            held = kept^
        if not is_known:
            return
        var types = self.space.type_list(held)
        for index in range(len(paths)):  # pragma: no branch
            # A selection always comes with paths.
            paths[index].held = types

    def _narrow_partial_union_paths(mut self, mut paths: List[OperationPath]):
        """Keep only the union members every subgraph resolves, as upstream
        `narrow_partial_union_paths`."""
        if len(paths) <= 1 or paths[0].union_context == NONE:
            return
        # From here on, there are at least two paths and two members lists.
        var first = paths[0].union_context
        var at = 0
        while at < len(paths):
            var union_context = paths[at].union_context
            at += 1
            if union_context == NONE:
                return
            ref context = self.space.unions[union_context]
            if (
                context.parent_type_name
                != self.space.unions[first].parent_type_name
                or context.field_name != self.space.unions[first].field_name
            ):
                return
        var graphs = List[Int]()
        var members = List[List[Int]]()
        at = 0
        while at < len(paths):
            ref context = self.space.unions[paths[at].union_context]
            at += 1
            if not _contains(graphs, context.graph_id):
                graphs.append(context.graph_id)
                members.append(context.possible_members.copy())
        if len(graphs) <= 1:
            return
        var least = 0
        var index = 1
        while index < len(members):
            if len(members[index]) < len(members[least]):
                least = index
            index += 1
        var shared = members[least].copy()
        index = 0
        while index < len(members):
            var kept = List[Int]()
            for member in shared:
                if _contains(members[index], member):
                    kept.append(member)
            shared = kept^
            if len(shared) == 0:
                paths.clear()
                return
            index += 1
        var shared_types = self.space.type_list(shared)
        var out = List[OperationPath]()
        at = 0
        while at < len(paths):
            var path = paths[at]
            at += 1
            var context = self.space.unions[path.union_context].copy()
            if not _contains(shared, context.member_name):
                continue
            # The path is already for one member, so it keeps only that one.
            context.possible_members = [context.member_name]
            context.shared = shared_types
            self.space.unions.append(context^)
            var narrowed = path
            narrowed.union_context = len(self.space.unions) - 1
            out.append(narrowed)
        paths = out^

    def _can_leave(self, graph: Graph, path: OperationPath) -> Bool:
        """Return True if an edge leads from the tail of a path to another
        subgraph."""
        var edge = graph.first_out[self.space.tail(path)]
        while edge != NONE:
            var kind = graph.edges[edge].kind
            if (
                kind == EdgeKind.ENTITY_MOVE
                or kind == EdgeKind.INTERFACE_OBJECT_TYPE_MOVE
            ):
                return True
            edge = graph.edges[edge].next_out
        return False

    def _process_field(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        field: Int,
        paths: List[OperationPath],
        mut next_items: List[Int],
        mut next_paths: List[List[OperationPath]],
        mut per_leaf: List[List[OperationPath]],
    ) raises:
        """Resolve a field, as upstream `process_field`."""
        var tracker = BestPathTracker()
        var name = store.items[field].name
        var is_leaf = store.items[field].first == NONE
        # A field always comes with paths to its parent.
        var target = Target.for_field(field)
        var has_target_ids = False
        for path in paths:  # pragma: no branch
            # A field always comes with paths to its parent.
            # A leaf in this subgraph cannot be beaten by going elsewhere,
            # unless it needs `@requires`: that is another fetch, and a
            # subgraph that has the field without it can be one hop away.
            var found_leaf = False
            for direct_path in self.find_direct_paths(
                graph, store, state, ctx, path, Target.for_field(field)
            ):
                if (
                    is_leaf
                    and self.space.segments[
                        direct_path.last_segment
                    ].requirement_tree
                    == NONE
                ):
                    found_leaf = True
                tracker.add(graph, store, self.space, direct_path)
            if not found_leaf and self._can_leave(graph, path):
                if not has_target_ids:
                    has_target_ids = True
                    var ids = self.field_target_subgraph_ids(
                        graph, store, state, field, paths
                    )
                    if ids:
                        target.subgraph_ids = ids.take()
                        target.has_subgraph_ids = True
                for indirect in self.find_indirect_paths(
                    graph,
                    store,
                    state,
                    ctx,
                    path,
                    target,
                    List[Int](),
                    List[Int](),
                ):
                    tracker.add(graph, store, self.space, indirect)
        var found = tracker^.best_paths()
        self._narrow_partial_union_paths(found)
        if len(found) == 0:
            raise self._unreachable_field(graph, store, paths, name)
        if is_leaf:
            per_leaf.append(find_leaf_paths(found^))
            return
        self._hold_narrowed_types(graph, found)
        if self._resolves_locally(graph, state, store, field, found):
            var valid = List[OperationPath]()
            for candidate in found:  # pragma: no branch
                # There is at least one path.
                if self._resolves_children(
                    graph, store, state, ctx, field, candidate
                ):
                    valid.append(candidate)
            found = valid^
            if len(found) == 0:
                raise self._unreachable_field(graph, store, paths, name)
        var children = store.children(field)
        var has_selection = False
        for child in children:  # pragma: no branch
            # The field has selections.
            if (
                store.items[child].kind == ItemKind.FIELD
                or store.items[child].first != NONE
            ):
                has_selection = True
        if not has_selection:
            # Normalization emptied every fragment of the field, but the field
            # is still in the response.
            per_leaf.append(
                self._typename_leaf(graph, store, state, ctx, found)
            )
            return
        for _ in range(len(children) - 1):
            next_paths.append(found.copy())
        next_paths.append(found^)
        next_items.extend(children^)

    def _resolves_children(
        mut self,
        graph: Graph,
        store: Store,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        field: Int,
        candidate: OperationPath,
    ) raises -> Bool:
        """Return True if one path can resolve every selection of a field
        without a jump to another subgraph."""
        for child in store.children(field):  # pragma: no branch
            # The field has selections.
            if (
                store.items[child].kind == ItemKind.FRAGMENT
                and store.items[child].first == NONE
            ):
                # Normalization emptied it, so there is nothing to resolve.
                continue
            var child_items = List[Int]()
            var child_paths = List[List[OperationPath]]()
            var child_leaves = List[List[OperationPath]]()
            try:
                self._process_selection(
                    graph,
                    store,
                    state,
                    ctx,
                    child,
                    [candidate],
                    True,
                    child_items,
                    child_paths,
                    child_leaves,
                )
            except:
                # The only error of a walk is that there are no paths.
                return False
            if len(child_items) == 0 and len(child_leaves) == 0:
                return False
        return True

    def _resolves_locally(
        self,
        graph: Graph,
        state: SupergraphState,
        store: Store,
        field: Int,
        paths: List[OperationPath],
    ) -> Bool:
        """Return True if one subgraph must resolve every fragment of a field:
        the field returns an interface, more than one subgraph resolves it, and
        it selects more than one type condition."""
        var fragments = 0
        for child in store.children(field):  # pragma: no branch
            # The field has selections.
            if store.items[child].kind == ItemKind.FRAGMENT:
                # A fragment that is planned for several types stands for all
                # of them.
                var types = self.fragment_types.get(child)
                fragments += len(store.type_sets[types.value()]) if types else 1
        if fragments < 2:
            return False
        for path in paths:  # pragma: no branch
            # A selection always comes with paths.
            ref edge = graph.edges[self.space.segments[path.last_segment].edge]
            if edge.kind != EdgeKind.FIELD_MOVE:
                continue
            # The graph has a field move only for a field of the supergraph.
            var parent = state.definition(graph.nodes[edge.head].name)
            ref definition = state.definitions[parent]
            var index = definition.field_index(edge.name)
            var output = state.definition(graph.nodes[edge.tail].name)
            return (
                state.definitions[output].kind == DefinitionKind.INTERFACE
                and definition.fields[index].is_shared
            )
        return False
