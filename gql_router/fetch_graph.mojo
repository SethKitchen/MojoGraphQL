# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The fetch graph builder: from a query tree to fetch steps.

Port of Hive Router `0.6.2`
`query_planner/planner/fetch/fetch_graph.rs`, from
`create_noop_fetch_step` to `requirements_resolve_in_place`, and
`build_fetch_graph_from_query_tree`; and `add_variables_to_fetch_steps`
of `planner/mod.rs`.

`build_fetch_graph` walks the query tree once. Each tree node adds a field,
a fragment or a new fetch step, and connects the steps that depend on each
other. The result is the graph before optimization.

**Differences from upstream.** Upstream keeps `entity_owners` and
`response_keys` in `FetchGraph` while it builds the graph. This port keeps
them in `FetchGraphBuilder`, and `FetchGraph` holds only the steps.
`build_fetch_graph` does not optimize the graph and does not collect the
variable usages; the caller does that. `find_satisfiable_key` checks the
keys with a `Walker` of its own, made on first use. Upstream returns a
`FetchGraphError` for states the builder never makes: an edge of the wrong
kind, an end that is not a subgraph type, a node with an edge but no
parent step, a missing entity owner or a fetch graph without one root.
This port leaves those checks out.
"""

from gql_router.ast import NONE, Cond, ItemKind, ValueKind
from gql_router.federation_spec import OperationKind
from gql_router.fetch_step import (
    FetchGraph,
    FetchNodePathSegment,
    FetchRewrite,
    FetchStepData,
    FetchStepFlags,
    FetchStepKind,
    FetchStepSelections,
)
from gql_router.graph import EdgeKind, Graph, PlannerOverrideContext
from gql_router.merge_path import MergePath, Segment, SegmentKind
from gql_router.operation import OperationDefinition, VariableDefinition
from gql_router.query_tree import OperationPath, PlanSpace
from gql_router.response_keys import ResponseKeys
from gql_router.fetch_covered import drop_covered_requirement_steps
from gql_router.fetch_optimize_batch import finish_batched_steps
from gql_router.selection_set import (
    items_are_subset_of,
    response_keys_conflict,
)
from gql_router.store import Store
from gql_router.supergraph_state import SupergraphState
from gql_router.walker import Walker, requirement_ids


@fieldwise_init
struct TypeAwareSelection(ImplicitlyCopyable, Movable):
    """A selection set of a type, as upstream `TypeAwareSelection`."""

    var type_name: Int
    """The type, as a symbol."""
    var selection_set: Int
    """The set, a `ROOT` item."""


def _single_field_set(
    mut store: Store,
    name: Int,
    alias: Int,
    args: Int,
    cond: Cond,
    with_typename: Bool,
) -> Int:
    """Return a set with one field, and `__typename` below it when asked."""
    var set = store.new_set()
    var field = store.add_item(
        ItemKind.FIELD,
        name,
        alias=alias,
        args=args,
        skip=cond.skip,
        include=cond.include,
    )
    if with_typename:
        store.append(
            field, store.add_item(ItemKind.FIELD, store.sym("__typename"))
        )
    store.append(set, field)
    return set


def _typename_rewrite(mut store: Store, type_name: Int) -> FetchRewrite:
    """Return the `ValueSetter` that sets `__typename` of `... on Type` to
    the type."""
    var path: List[FetchNodePathSegment] = [
        FetchNodePathSegment(False, NONE, store.single_type_set(type_name)),
        FetchNodePathSegment(True, store.sym("__typename"), NONE),
    ]
    return FetchRewrite(True, path^, type_name)


def _condition_in_path(fetch_path: MergePath, cond: Cond) -> Bool:
    """Return True if a field or type condition step of a path has the
    condition."""
    for segment in fetch_path.segments:
        if (
            segment.kind != SegmentKind.LIST
            and segment.cond.is_some()
            and segment.cond == cond
        ):
            return True
    return False


def requirements_resolve_in_place(
    graph: Graph, space: PlanSpace, query_node: Int
) -> Bool:
    """Return True if the required fields of a node can be fetched in the
    same fetch as the field, as upstream `requirements_resolve_in_place`.

    Args:
        graph: The planner graph.
        space: The plan space with the trees.
        query_node: The tree node.

    Returns:
        Whether every path to the requirements stays in the subgraph.
    """
    ref requirements = space.trees[query_node].requirements
    var index = 0
    while index < len(requirements):
        if not _stays_in_subgraph(graph, space, requirements[index]):
            return False
        index += 1
    return True


def _stays_in_subgraph(graph: Graph, space: PlanSpace, node: Int) -> Bool:
    """Return upstream `stays_in_subgraph`."""
    ref tree = space.trees[node]
    if len(tree.requirements) > 0:
        return False
    if (
        tree.context != NONE
        and len(space.node_contexts[tree.context].resolved) > 0
    ):
        return False
    if tree.edge_from_parent != NONE:
        var kind = graph.edges[tree.edge_from_parent].kind
        if (
            kind != EdgeKind.FIELD_MOVE
            and kind != EdgeKind.ABSTRACT_MOVE
            and kind != EdgeKind.SELFIE
        ):
            return False
    for child in tree.children:
        if not _stays_in_subgraph(graph, space, child):
            return False
    return True


def add_variables_to_fetch_steps(
    mut fetch_graph: FetchGraph,
    variables: List[VariableDefinition],
    has_variables: Bool,
):
    """Give each step the definitions of the variables it uses, as upstream
    `add_variables_to_fetch_steps`.

    Args:
        fetch_graph: The fetch graph, with the variable usages collected.
        variables: The operation's variable definitions.
        has_variables: False when upstream `variable_definitions` is `None`.
    """
    var indices = fetch_graph.step_indices()
    var at = 0
    while at < len(indices):
        ref step = fetch_graph.steps[indices[at]]
        at += 1
        var from_context = 0
        while from_context < len(step.context_variable_definitions):
            step.has_variable_usages = True
            step.variable_usages.append(
                step.context_variable_definitions[from_context].name
            )
            from_context += 1
        if not step.has_variable_usages:
            continue
        var relevant = List[VariableDefinition]()
        var used = 0
        while used < len(step.variable_usages):
            var known = 0
            while known < len(variables):
                if variables[known].name == step.variable_usages[used]:
                    relevant.append(variables[known].copy())
                    break
                known += 1
            used += 1
        for definition in step.context_variable_definitions:
            relevant.append(definition.copy())
        if has_variables or len(relevant) > 0:
            step.variable_definitions = relevant^
            step.has_variable_definitions = True


def _jumps(graph: Graph, space: PlanSpace, requirements: Int) -> List[Int]:
    """Return the entity moves that a requirement starts with, in the order of
    the edges of the graph."""
    var used = List[Int]()
    for child in space.trees[requirements].children:  # pragma: no branch
        # A requirement has at least one field.
        used.append(space.trees[child].edge_from_parent)
    var out = List[Int]()
    for edge in graph.edges_from(
        space.trees[requirements].node_index
    ):  # pragma: no branch
        # The node has the edges of the requirement.
        if graph.edges[edge].kind == EdgeKind.ENTITY_MOVE and edge in used:
            out.append(edge)
    return out^


def _only_asked_types(
    store: Store, graph: Graph, space: PlanSpace, query_node: Int
) -> List[Int]:
    """Return the object types an entity call asks something of, as upstream
    `only_asked_types`. The list is empty when something is asked of every
    object."""
    var types = List[Int]()
    for child in space.trees[query_node].children:  # pragma: no branch
        # An entity call is for something below it.
        # Only the root node has no edge.
        ref edge = graph.edges[space.trees[child].edge_from_parent]
        if edge.kind == EdgeKind.ABSTRACT_MOVE:
            if edge.name not in types:
                types.append(edge.name)
        elif (
            edge.kind != EdgeKind.FIELD_MOVE
            or store.name(edge.name) != "__typename"
        ):
            return List[Int]()
    return types^


def _takes_another_fetch(
    graph: Graph, space: PlanSpace, nodes: List[Int]
) -> Bool:
    """Return True if it takes a fetch of its own to read some nodes, as
    upstream `takes_another_fetch`: an entity call, a reentry or a requirement
    is somewhere in them."""
    for node in nodes:
        ref tree = space.trees[node]
        if len(tree.requirements) > 0 or tree.context != NONE:
            return True
        if tree.edge_from_parent != NONE:
            var kind = graph.edges[tree.edge_from_parent].kind
            if (
                kind != EdgeKind.FIELD_MOVE
                and kind != EdgeKind.ABSTRACT_MOVE
                and kind != EdgeKind.SELFIE
            ):
                return True
        if _takes_another_fetch(graph, space, tree.children):
            return True
    return False


def _planned_requires_key(
    store: Store,
    path: MergePath,
    edge: Int,
    response_key: Int,
    args: Int,
    conditions: Conditions,
    gates: List[Cond],
) -> String:
    """Return what makes two `@requires` fields one value, as upstream
    `PlannedRequires`."""
    var out = _producer_key(store, path, edge, response_key)
    out += ":"
    out += String(args)
    for gate in gates:
        out += ":"
        out += String(gate.skip)
        out += ","
        out += String(gate.include)
    out += "/"
    out += String(conditions.current.skip)
    out += ","
    out += String(conditions.current.include)
    return out^


def _producer_key(
    store: Store, path: MergePath, edge: Int, argument: Int
) -> String:
    """Return the key of a context value in `context_producers`."""
    var out = path.text(store)
    out += " "
    for segment in path.segments:
        out += String(segment.args)
        out += ","
    out += String(edge)
    out += ":"
    out += String(argument)
    return out^


def _ancestor_path(path: MergePath, levels: Int) -> Optional[MergePath]:
    """Return the path of the object a number of fields up, or `None` when
    the path is too short."""
    var left = levels
    var index = len(path.segments)
    while index > 0:
        index -= 1
        if path.segments[index].kind != SegmentKind.FIELD:
            continue
        left -= 1
        if left == 0:
            var out = List[Segment]()
            for at in range(index):
                out.append(path.segments[at])
            return MergePath(out^)
    return None


def _context_selection_rewrites(
    mut store: Store,
    item: Int,
    path: List[FetchNodePathSegment],
    variable: Int,
    mut rewrites: List[FetchRewrite],
):
    """Add a rewrite for each leaf of a context selection, as upstream
    `context_selection_rewrites`."""
    var own = path.copy()
    if store.items[item].kind == ItemKind.FIELD:
        own.append(FetchNodePathSegment(True, store.response_key(item), NONE))
        if store.items[item].first == NONE:
            rewrites.append(FetchRewrite(False, own^, variable))
            return
    else:
        own.append(
            FetchNodePathSegment(
                False, NONE, store.single_type_set(store.items[item].name)
            )
        )
    for child in store.children(item):
        _context_selection_rewrites(store, child, own, variable, rewrites)


@fieldwise_init
struct Conditions(ImplicitlyCopyable, Movable):
    """The `@include` and `@skip` conditions a query node is under, as
    upstream `Conditions`."""

    var from_root: Int
    """The innermost entry of `FetchGraphBuilder.gates`, or `NONE`. A step
    made here copies the whole chain into `gated_by`."""
    var current: Cond
    """The condition the next field or fragment puts on itself. It is most
    often the innermost of `from_root`. It is not set after a move into a
    subgraph, because the field of the move has it already."""

    def without_current(self) -> Self:
        """Return the conditions for the nodes directly below a move into a
        subgraph.

        Returns:
            The same chain, with no current condition.
        """
        return Self(self.from_root, Cond.none())


@fieldwise_init
struct _Gate(ImplicitlyCopyable, Movable):
    """One condition of a chain."""

    var cond: Cond
    """The condition."""
    var outer: Int
    """The entry around it, or `NONE`."""


def _gates(gates: List[_Gate], conditions: Conditions) -> List[Cond]:
    """Return the conditions from the root, outermost first."""
    var out = List[Cond]()
    var gate = conditions.from_root
    while gate != NONE:
        out.append(gates[gate].cond)
        gate = gates[gate].outer
    out.reverse()
    return out^


def _pair(step: Int, node: Int) -> Int:
    """Return the key of a step or an edge, and a graph node."""
    return (step << 32) | node


def _joins_other_types(
    store: Store, path: MergePath, input_type_name: Int, output_type_name: Int
) -> Bool:
    """Return True if an entity call can also take the objects of other types
    at its path, as upstream `joins_other_types`.

    The path ends with a type condition on the type of the call, like
    `search.@|[Book]`. The calls for `Movie` there go to the same subgraph with
    their own key and fields, and each type has its own selection set. Two type
    conditions in a row mean both, so a union of them would be wrong."""
    var last = len(path) - 1
    return (
        input_type_name == output_type_name
        and path.ends_with_type_condition()
        and input_type_name in store.type_sets[path.segments[last].types]
        and not path.without_last().ends_with_type_condition()
    )


def _planned_with(store: Store, path: MergePath, type_name: Int) -> List[Int]:
    """Return the types that are planned with a type at the end of a path, as
    upstream `planned_with`: those of the type condition there, when it has
    several and the type is one of them."""
    if path.ends_with_type_condition():
        ref names = store.type_sets[path.segments[len(path) - 1].types]
        if len(names) > 1 and type_name in names:
            return names.copy()
    return List[Int]()


def _same_but_last_types(left: MergePath, right: MergePath) -> Bool:
    """Return True if two paths are the same but for the types of the type
    condition at their end."""
    var last = len(right) - 1
    return (
        len(left) == len(right)
        and left.ends_with_type_condition()
        and left.segments[last].cond == right.segments[last].cond
        and left.common_prefix_len(right) >= last
    )


struct FetchGraphBuilder(Movable):
    """The fetch graph while it is built, with the builder-only state of
    upstream `FetchGraph<SingleTypeFetchStep>`."""

    var fetch_graph: FetchGraph
    """The steps and their dependencies."""
    var entity_owners: Dict[Int, Int]
    """The step whose output each entity call gets its representations
    from: the step that holds the object the entity call extends."""
    var entity_sources: Dict[Int, Int]
    """The graph node that the objects of an entity call came from, by the step
    and the graph node of the type it calls, see `_pair`."""
    var entity_moves: Dict[Int, Int]
    """The entity move an entity call was made for, by the same key."""
    var batched: Dict[Int, Bool]
    """The entity calls that take the objects of several types at one place,
    as upstream `SeveralTypes`."""
    var others: Dict[Int, Bool]
    """The other steps that take the types that are planned with their own, as
    the `others` of upstream `SeveralTypes`."""
    var planned_requires: Dict[String, Int]
    """The step that resolves each `@requires` field, by the field, its place
    and its conditions. The same field at the same place is planned once."""
    var satisfiable: Dict[Int, Bool]
    """Whether the requirements of an edge resolve where a node is, by the
    edge and the node."""
    var gates: List[_Gate]
    """The chains of conditions, see `Conditions.from_root`."""
    var response_keys: ResponseKeys
    """The keys of the fields the planner adds itself."""
    var walker: Walker
    """The walker that checks the keys of `find_satisfiable_key`."""
    var walker_ready: Bool
    """Whether `walker` has the graph's requirement ids."""
    var context_producers: Dict[String, List[Int]]
    """The steps that fetch each context value, by the path of the ancestor
    and by the argument."""
    var context_variables: Dict[String, Int]
    """The variable of each context value, by where the value comes from, as
    upstream `ContextVariableKey`."""
    var context_variable_counter: Int
    """The number of the next `__context_{n}` variable."""
    var operation_variables: List[Int]
    """The operation variables that look like a context variable."""

    def __init__(out self, kind: OperationKind):
        """Start an empty graph.

        Args:
            kind: The operation kind.
        """
        self.fetch_graph = FetchGraph(kind)
        self.entity_owners = Dict[Int, Int]()
        self.entity_sources = Dict[Int, Int]()
        self.entity_moves = Dict[Int, Int]()
        self.batched = Dict[Int, Bool]()
        self.others = Dict[Int, Bool]()
        self.planned_requires = Dict[String, Int]()
        self.satisfiable = Dict[Int, Bool]()
        self.gates = List[_Gate]()
        self.response_keys = ResponseKeys()
        self.walker = Walker(List[Int](), NONE)
        self.walker_ready = False
        self.context_producers = Dict[String, List[Int]]()
        self.context_variables = Dict[String, Int]()
        self.context_variable_counter = 0
        self.operation_variables = List[Int]()

    def into_fetch_graph(deinit self) -> FetchGraph:
        """Return the fetch graph and drop the builder-only state, as
        upstream `to_multi_type`.

        Returns:
            The fetch graph.
        """
        return self.fetch_graph^

    # --- conditions -----------------------------------------------------

    def _condition_to_apply(
        self,
        step_index: Int,
        requiring_step_index: Int,
        fetch_path: MergePath,
        condition: Cond,
    ) raises -> Cond:
        """Return the condition that a field or fragment at a path of a step
        needs, as upstream `condition_to_apply`: none when a field or fragment
        on the way, or a step, has it already."""
        if (
            not condition.is_some()
            or _condition_in_path(fetch_path, condition)
            or self.fetch_graph.is_condition_on_step(
                step_index, requiring_step_index, condition
            )
        ):
            return Cond.none()
        return condition

    # --- response keys --------------------------------------------------

    def read_at(
        mut self,
        mut store: Store,
        response_path: MergePath,
        selection: TypeAwareSelection,
    ) -> TypeAwareSelection:
        """Return a key or requirement of the objects at a path, the way an
        entity call reads it, as upstream `read_at`.

        Args:
            store: The store.
            response_path: The response path of the objects.
            selection: The key or requirement.

        Returns:
            The selection with each planner field read from its key.
        """
        return TypeAwareSelection(
            selection.type_name,
            self.response_keys.input(
                store, response_path, selection.selection_set
            ),
        )

    def alias_at(
        mut self,
        mut store: Store,
        space: PlanSpace,
        response_path: MergePath,
        query_node: Int,
        field_name: Int,
        created_from_requires: Bool,
    ) -> Int:
        """Return the alias of a field on the objects at a path, as upstream
        `alias_at`.

        Args:
            store: The store.
            space: The plan space with the trees.
            response_path: The response path of the objects.
            query_node: The tree node of the field.
            field_name: The field name, as a symbol.
            created_from_requires: Whether the planner adds the field itself.

        Returns:
            The client alias, or for a planner field the key it gets when
            that is not its name; `NONE` for no alias.
        """
        var alias = space.trees[query_node].alias
        var args = space.trees[query_node].args
        if not created_from_requires:
            return alias
        var key = self.response_keys.wire_key_of(
            store, response_path, field_name, args
        )
        if key != field_name:
            return key
        return NONE

    # --- steps ----------------------------------------------------------

    def create_noop_fetch_step(mut self, created_from_requires: Bool) -> Int:
        """Add the root step that fetches nothing, as upstream
        `create_noop_fetch_step`.

        Args:
            created_from_requires: Whether to flag it `USED_FOR_REQUIRES`.

        Returns:
            The step index.
        """
        var flags = FetchStepFlags.EMPTY
        if created_from_requires:
            flags = FetchStepFlags.USED_FOR_REQUIRES
        var id = self.fetch_graph.create_fetch_id()
        return self.fetch_graph.add_step(
            FetchStepData(
                id,
                NONE,
                MergePath(),
                FetchStepSelections.new_empty(),
                FetchStepSelections.new_empty(),
                FetchStepKind.ROOT,
                OperationKind.QUERY,
                flags,
                Cond.none(),
                NONE,
            )
        )

    def create_fetch_step_for_entity_call(
        mut self,
        mut store: Store,
        owner_index: Int,
        subgraph_name: Int,
        input_type_name: Int,
        output_type_name: Int,
        response_path: MergePath,
        conditions: Conditions,
        used_for_requires: Bool,
    ) raises -> Int:
        """Add an entity call, as upstream
        `create_fetch_step_for_entity_call`.

        Args:
            store: The store.
            owner_index: The step that holds the objects.
            subgraph_name: The subgraph, as a symbol.
            input_type_name: The type of the representations.
            output_type_name: The type of the output.
            response_path: The response path.
            conditions: The conditions of the fetch.
            used_for_requires: Whether to flag it `USED_FOR_REQUIRES`.

        Returns:
            The step index.

        Raises:
            Error: On a response key conflict.
        """
        var flags = FetchStepFlags.EMPTY
        if used_for_requires:
            flags = FetchStepFlags.USED_FOR_REQUIRES
        var input = FetchStepSelections.new(store, input_type_name)
        var typename = store.new_set()
        store.append(
            typename, store.add_item(ItemKind.FIELD, store.sym("__typename"))
        )
        input.add(store, typename)
        var output = FetchStepSelections.new(store, output_type_name)
        var id = self.fetch_graph.create_fetch_id()
        var step_index = self.fetch_graph.add_step(
            FetchStepData(
                id,
                subgraph_name,
                response_path.copy(),
                input^,
                output^,
                FetchStepKind.ENTITY,
                OperationKind.QUERY,
                flags,
                conditions.current,
                NONE,
            )
        )
        self.fetch_graph.steps[step_index].gated_by = _gates(
            self.gates, conditions
        )
        self.entity_owners[step_index] = owner_index
        return step_index

    def create_fetch_step_for_root_move(
        mut self,
        mut store: Store,
        root_step_index: Int,
        subgraph_name: Int,
        type_name: Int,
        operation_kind: OperationKind,
        mutation_field_position: Int,
        response_path: MergePath,
        conditions: Conditions,
    ) -> Int:
        """Add a root call below a step, as upstream
        `create_fetch_step_for_root_move`.

        Args:
            store: The store.
            root_step_index: The parent step.
            subgraph_name: The subgraph, as a symbol.
            type_name: The root type, as a symbol.
            operation_kind: The operation kind of the fetch.
            mutation_field_position: The mutation field position, or `NONE`.
            response_path: The response path.
            conditions: The conditions of the fetch.

        Returns:
            The step index.
        """
        var input = FetchStepSelections.new(store, type_name)
        var output = FetchStepSelections.new(store, type_name)
        var id = self.fetch_graph.create_fetch_id()
        var index = self.fetch_graph.add_step(
            FetchStepData(
                id,
                subgraph_name,
                response_path.copy(),
                input^,
                output^,
                FetchStepKind.ROOT,
                operation_kind,
                FetchStepFlags.EMPTY,
                conditions.current,
                mutation_field_position,
            )
        )
        self.fetch_graph.steps[index].gated_by = _gates(self.gates, conditions)
        _ = self.fetch_graph.connect(root_step_index, index)
        return index

    def _matches_entity_call(
        self,
        step: FetchStepData,
        subgraph_name: Int,
        conditions: Conditions,
        gates: List[Cond],
    ) -> Bool:
        """Return True if an entity call to a subgraph under some conditions
        could use a step, as upstream `matches_entity_call`. The callers check
        the path and the type."""
        return (
            step.service_name == subgraph_name
            and step.condition == conditions.current
            and step.gated_by == gates
        )

    def ensure_fetch_step_for_subgraph(
        mut self,
        mut store: Store,
        parent_fetch_step_index: Int,
        subgraph_name: Int,
        input_type_name: Int,
        output_type_name: Int,
        response_path: MergePath,
        key: TypeAwareSelection,
        conditions: Conditions,
        created_from_requires: Bool,
        batchable: Bool,
    ) raises -> Int:
        """Return a child entity call that can take a key, or add one, as
        upstream `ensure_fetch_step_for_subgraph`.

        Args:
            store: The store.
            parent_fetch_step_index: The parent step.
            subgraph_name: The subgraph, as a symbol.
            input_type_name: The type of the representations.
            output_type_name: The type of the output.
            response_path: The response path.
            key: The key.
            conditions: The conditions of the fetch.
            created_from_requires: Whether a `@requires` needs the step.
            batchable: Whether the call can go in one step with the calls for
                other types at the same place.

        Returns:
            The step index.

        Raises:
            Error: On a response key conflict.
        """
        if batchable and _joins_other_types(
            store, response_path, input_type_name, output_type_name
        ):
            return self._ensure_batched_fetch_step(
                store,
                parent_fetch_step_index,
                subgraph_name,
                input_type_name,
                response_path,
                key,
                conditions,
                created_from_requires,
            )
        var gates = _gates(self.gates, conditions)
        for child in self.fetch_graph.child_steps(parent_fetch_step_index):
            ref step = self.fetch_graph.steps[child]
            if (
                self._matches_entity_call(
                    step, subgraph_name, conditions, gates
                )
                and child not in self.batched
                and step.input.is_selecting_definition(input_type_name)
                and step.response_path == response_path
                and step.input.contains(store, key.type_name, key.selection_set)
                # A step for requirements is only used again for requirements,
                # and the other way around: the optimizer keeps them apart too.
                and step.flags.contains(FetchStepFlags.USED_FOR_REQUIRES)
                == created_from_requires
            ):
                return child
        var step_index = self.create_fetch_step_for_entity_call(
            store,
            parent_fetch_step_index,
            subgraph_name,
            input_type_name,
            output_type_name,
            response_path,
            conditions,
            created_from_requires,
        )
        ref step = self.fetch_graph.steps[step_index]
        if created_from_requires:
            step.flags = step.flags.with_flag(
                FetchStepFlags.FETCHES_REQUIREMENTS
            )
        step.input.add(store, key.selection_set)
        return step_index

    def _ensure_batched_fetch_step(
        mut self,
        mut store: Store,
        parent_fetch_step_index: Int,
        subgraph_name: Int,
        type_name: Int,
        response_path: MergePath,
        key: TypeAwareSelection,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> Int:
        """Return the step for an entity call that can also take the objects of
        other types at its place, as upstream `ensure_batched_fetch_step`.

        The first choice is a step with the type and the key, then a step with
        the type whose key fits, then a step that does not have the type yet,
        and then a new step."""
        var gates = _gates(self.gates, conditions)
        var with_type = NONE
        var without_type = NONE
        var step_index = NONE
        for child in self.fetch_graph.child_steps(parent_fetch_step_index):
            if child not in self.batched:
                continue
            ref step = self.fetch_graph.steps[child]
            if (
                not self._matches_entity_call(
                    step, subgraph_name, conditions, gates
                )
                or step.flags.contains(FetchStepFlags.USED_FOR_REQUIRES)
                != created_from_requires
                or not _same_but_last_types(step.response_path, response_path)
            ):
                continue
            var input = step.input.selections_for_definition(type_name)
            if input == NONE:
                if without_type == NONE:
                    without_type = child
            elif items_are_subset_of(store, input, key.selection_set):
                step_index = child
                break
            elif with_type == NONE and not response_keys_conflict(
                store, input, key.selection_set
            ):
                with_type = child
        if step_index == NONE:
            step_index = with_type if with_type != NONE else without_type
        if step_index == NONE:
            step_index = self.create_fetch_step_for_entity_call(
                store,
                parent_fetch_step_index,
                subgraph_name,
                type_name,
                type_name,
                response_path,
                conditions,
                created_from_requires,
            )
            self.batched[step_index] = True
        # The type of the call, and the types that are planned with it. They
        # read the same key.
        var last = response_path.segments[len(response_path) - 1]
        for name in store.type_sets[last.types].copy():  # pragma: no branch
            # A type condition has at least one type.
            if not self.fetch_graph.steps[
                step_index
            ].input.is_selecting_definition(name):
                self._take_type(store, step_index, name)
                ref step = self.fetch_graph.steps[step_index]
                var at = len(step.response_path) - 1
                var segment = step.response_path.segments[at]
                var types = store.type_sets[segment.types].copy()
                types.append(name)
                step.response_path = step.response_path.with_segment_at(
                    at,
                    Segment.type_condition(store.type_set(types), segment.cond),
                )
            self.fetch_graph.step(step_index).input.add_to(
                store, name, key.selection_set
            )
        return step_index

    def _take_type(
        mut self, mut store: Store, step_index: Int, type_name: Int
    ) raises:
        """Make a step take the objects of a type too, as upstream
        `take_type`: an input and an output for it."""
        ref step = self.fetch_graph.steps[step_index]
        if step.input.is_selecting_definition(type_name):
            return
        step.input.declare_known_type(store, type_name)
        var typename = store.new_set()
        store.append(
            typename,
            store.add_item(ItemKind.FIELD, store.sym("__typename")),
        )
        step.input.add_to(store, type_name, typename)
        step.output.declare_known_type(store, type_name)

    def _add_input_for_types(
        mut self,
        mut store: Store,
        step_index: Int,
        response_path: MergePath,
        type_name: Int,
        set: Int,
    ) raises:
        """Add a set to what a step reads of a type, and of the types that
        are planned with it, as upstream `add_input_for_types`. The step
        takes those types too, and `finish_batched_steps` finishes it."""
        var types = _planned_with(store, response_path, type_name)
        if len(types) > 0 and step_index not in self.batched:
            self.others[step_index] = True
        for name in types:
            self._take_type(store, step_index, name)
            self.fetch_graph.step(step_index).input.add_to(store, name, set)
        if len(types) == 0:
            self.fetch_graph.step(step_index).input.add_to(
                store, type_name, set
            )

    def ensure_fetch_step_for_requirement(
        mut self,
        mut store: Store,
        parent_fetch_step_index: Int,
        subgraph_name: Int,
        type_name: Int,
        response_path: MergePath,
        conditions: Conditions,
        requirement: TypeAwareSelection,
    ) raises -> Int:
        """Return a child entity call whose input has a requirement, or add
        one, as upstream `ensure_fetch_step_for_requirement`.

        Args:
            store: The store.
            parent_fetch_step_index: The parent step.
            subgraph_name: The subgraph, as a symbol.
            type_name: The entity type, as a symbol.
            response_path: The response path.
            conditions: The conditions of the fetch.
            requirement: The requirement.

        Returns:
            The step index.

        Raises:
            Error: On a response key conflict.
        """
        var gates = _gates(self.gates, conditions)
        for child in self.fetch_graph.child_steps(parent_fetch_step_index):
            ref step = self.fetch_graph.steps[child]
            if (
                self._matches_entity_call(
                    step, subgraph_name, conditions, gates
                )
                and child not in self.batched
                and not step.has_context_rewrites
                and step.input.is_selecting_definition(type_name)
                and step.response_path == response_path
                and step.input.contains(
                    store, requirement.type_name, requirement.selection_set
                )
            ):
                return child
        return self.create_fetch_step_for_entity_call(
            store,
            parent_fetch_step_index,
            subgraph_name,
            type_name,
            type_name,
            response_path,
            conditions,
            True,
        )

    # --- keys -----------------------------------------------------------

    def find_satisfiable_key(
        mut self,
        store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        node_index: Int,
        from_node: Int,
        local_only: Bool,
    ) raises -> Optional[TypeAwareSelection]:
        """Return the key of an entity call to the node's own subgraph that
        the subgraph can satisfy, as upstream `find_satisfiable_key`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            node_index: The graph node that needs the key.
            from_node: The node of the subgraph type that the objects are in.
            local_only: Take only a key of the node's own subgraph.

        Returns:
            The key of the most expensive satisfiable entity move, or
            nothing when the subgraph can satisfy no key.

        Raises:
            Error: When a requirement cannot be searched.
        """
        var moves = List[Int]()
        var costs = List[Int]()
        var edges = graph.edges_from(node_index)
        var index = 0
        while index < len(edges):
            var edge = edges[index]
            index += 1
            if graph.edges[edge].kind != EdgeKind.ENTITY_MOVE:
                continue
            if local_only:
                ref source = graph.nodes[node_index]
                ref target = graph.nodes[graph.edges[edge].tail]
                if (
                    source.name != target.name
                    or source.subgraph != target.subgraph
                ):
                    continue
            # A stable sort, most expensive first.
            var cost = graph.edges[edge].cost(store)
            var at = len(moves)
            while at > 0 and costs[at - 1] < cost:
                at -= 1
            moves.insert(at, edge)
            costs.insert(at, cost)
        # An entity move always has its key as its requirements.
        for edge in moves:
            if self._satisfiable_from(
                store, graph, state, ctx, edge, from_node
            ):
                ref found = graph.edges[edge]
                return TypeAwareSelection(
                    found.requirement_type, found.requirements
                )
        return None

    def _satisfiable_from(
        mut self,
        store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        edge: Int,
        from_node: Int,
    ) raises -> Bool:
        """Return True if the requirements of an edge resolve where a node is,
        without a move to another subgraph, as upstream `satisfiable_from`."""
        var key = _pair(edge, from_node)
        var known = self.satisfiable.get(key)
        if known:
            return known.value()
        if not self.walker_ready:
            self.walker.requirement_ids = requirement_ids(graph, store)
            self.walker_ready = True
        var found = self.walker.can_satisfy_edge(
            graph,
            store,
            state,
            ctx,
            edge,
            OperationPath(from_node, NONE, 0, NONE, NONE),
            List[Int](),
            List[Int](),
            True,
        )
        var is_satisfiable = Bool(found)
        self.satisfiable[key] = is_satisfiable
        return is_satisfiable

    def _leave_right_away(
        mut self,
        store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        requirements: Int,
        holder_node: Int,
    ) raises -> Bool:
        """Return True if each requirement starts with an entity call that the
        subgraph of the holder can make, as upstream `leave_right_away`."""
        for child in space.trees[requirements].children:  # pragma: no branch
            # A requirement has at least one field.
            # Only a root node has no edge.
            var edge = space.trees[child].edge_from_parent
            if graph.edges[
                edge
            ].kind != EdgeKind.ENTITY_MOVE or not self._satisfiable_from(
                store, graph, state, ctx, edge, holder_node
            ):
                return False
        return True

    def _required_key(
        mut self,
        store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        node_index: Int,
        local_only: Bool,
    ) raises -> TypeAwareSelection:
        """Return a key that a node resolves itself, or raise."""
        var key = self.find_satisfiable_key(
            store, graph, state, ctx, node_index, node_index, local_only
        )
        if not key:
            raise Error("Internal Error: Failed to find Satisfiable Key")
        return key.value()

    def _key_of_entity_call(
        self, graph: Graph, step_index: Int, node_index: Int
    ) raises -> TypeAwareSelection:
        """Return the key an entity call to a node was made with, as upstream
        `key_of_entity_call`."""
        ref edge = graph.edges[self.entity_moves[_pair(step_index, node_index)]]
        return TypeAwareSelection(edge.requirement_type, edge.requirements)

    # --- children and requirements --------------------------------------

    def process_children_for_fetch_steps(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process each child of a node, as upstream
        `process_children_for_fetch_steps`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the children go into.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The step that requires these fields,
                or `NONE`.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps; the parent alone when there is no child.

        Raises:
            Error: When a step cannot be built.
        """
        ref children = space.trees[query_node].children
        if len(children) == 0:
            return [parent_fetch_step_index]
        var leaves = self.process_query_node(
            store,
            graph,
            state,
            ctx,
            space,
            children[0],
            parent_fetch_step_index,
            response_path,
            fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )
        var index = 1
        while index < len(children):
            leaves.extend(
                self.process_query_node(
                    store,
                    graph,
                    state,
                    ctx,
                    space,
                    children[index],
                    parent_fetch_step_index,
                    response_path,
                    fetch_path,
                    requiring_fetch_step_index,
                    conditions,
                    created_from_requires,
                )
            )
            index += 1
        return leaves^

    def _connect_leaves(mut self, leaves: List[Int], child: Int):
        """Make each leaf step a parent of a step. Upstream also connects
        the requirements step when there is no leaf, but a node always has
        a leaf: its parent step when it has no child."""
        var index = 0
        while index < len(leaves):
            _ = self.fetch_graph.connect(leaves[index], child)
            index += 1

    def process_requirements_for_fetch_steps(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        requiring_fetch_step_index: Int,
        conditions: Conditions,
        response_path: MergePath,
        fetch_path: MergePath,
    ) raises:
        """Process each requirement of a node, as upstream
        `process_requirements_for_fetch_steps`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the requirements go into.
            requiring_fetch_step_index: The step that requires them, or
                `NONE`.
            conditions: The conditions.
            response_path: The response path.
            fetch_path: The path in the parent's output.

        Raises:
            Error: When a step cannot be built.
        """
        var requirements = space.trees[query_node].requirements.copy()
        for requirement in requirements:
            _ = self.process_query_node(
                store,
                graph,
                state,
                ctx,
                space,
                requirement,
                parent_fetch_step_index,
                response_path,
                fetch_path,
                requiring_fetch_step_index,
                conditions,
                True,
            )

    def process_noop_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a node with no edge: the root, as upstream
        `process_noop_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The parent step, or `NONE` to add the
                root step.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        var fetch_step_index = parent_fetch_step_index
        if fetch_step_index == NONE:
            fetch_step_index = self.create_noop_fetch_step(
                created_from_requires
            )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            fetch_step_index,
            response_path,
            fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    # --- entity moves ---------------------------------------------------

    def process_entity_move_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        edge_index: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process an entity call, as upstream `process_entity_move_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step that holds the objects.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            edge_index: The entity move.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        # The caller dispatches on the edge kind, and both ends of an entity
        # move are subgraph types.
        ref edge = graph.edges[edge_index]
        var requirement = self.read_at(
            store,
            response_path,
            TypeAwareSelection(edge.requirement_type, edge.requirements),
        )
        ref head = graph.nodes[edge.head]
        var input_type_name = head.name
        var is_interface = edge.is_interface
        # A key of an interface sends every object. When each child is in a
        # type fragment, only the objects of those types have a use. The data
        # of an `@interfaceObject` has the name of the interface in
        # `__typename`, so its input stays as it is.
        if is_interface and not head.is_interface_object:
            var asked_types = _only_asked_types(store, graph, space, query_node)
            if len(asked_types) > 0:
                is_interface = False
                var narrowed = store.new_set()
                for type_name in asked_types:  # pragma: no branch
                    # There is a type.
                    var fragment = store.add_item(ItemKind.FRAGMENT, type_name)
                    store.set_children(
                        fragment,
                        store.children(
                            store.copy_set(requirement.selection_set)
                        ),
                    )
                    store.append(narrowed, fragment)
                requirement.selection_set = narrowed
        ref tail = graph.nodes[edge.tail]
        var output_type_name = tail.name
        var subgraph_name = tail.subgraph
        var fetch_step_index = self.ensure_fetch_step_for_subgraph(
            store,
            parent_fetch_step_index,
            subgraph_name,
            input_type_name,
            output_type_name,
            response_path,
            requirement,
            conditions,
            created_from_requires,
            # A key that needs another fetch first makes this call wait, and a
            # call that it joins would wait with it. The optimizer knows where
            # they all run.
            not edge.is_interface
            and not head.is_interface_object
            and not _takes_another_fetch(
                graph, space, space.trees[query_node].requirements
            ),
        )
        var pair = _pair(fetch_step_index, edge.tail)
        if pair not in self.entity_sources:
            self.entity_sources[pair] = edge.head
        if pair not in self.entity_moves:
            self.entity_moves[pair] = edge_index
        self._add_input_for_types(
            store,
            fetch_step_index,
            response_path,
            input_type_name,
            requirement.selection_set,
        )
        if is_interface:
            var rewrite = _typename_rewrite(store, output_type_name)
            self.fetch_graph.step(fetch_step_index).add_input_rewrite(rewrite^)
            var flags = self.fetch_graph.step(fetch_step_index).flags
            self.fetch_graph.step(fetch_step_index).flags = flags.with_flag(
                FetchStepFlags.USED_FOR_TYPE_CONDITION
            )
        self.fetch_graph.step(parent_fetch_step_index).add_output_typename_at(
            store, response_path, fetch_path
        )
        _ = self.fetch_graph.connect(parent_fetch_step_index, fetch_step_index)
        self.process_requirements_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            parent_fetch_step_index,
            fetch_step_index,
            conditions,
            response_path,
            fetch_path,
        )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            fetch_step_index,
            response_path,
            MergePath(),
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    def process_interface_object_type_move_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        edge_index: Int,
        object_type_name: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a move from an `@interfaceObject` to an object type, as
        upstream `process_interface_object_type_move_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step that holds the objects.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            edge_index: The interface object type move.
            object_type_name: The object type, as a symbol.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        # The caller dispatches on the edge kind, and both ends of the move
        # are subgraph types.
        ref edge = graph.edges[edge_index]
        var requirement = self.read_at(
            store,
            response_path,
            TypeAwareSelection(edge.requirement_type, edge.requirements),
        )
        var head_subgraph_name = graph.nodes[edge.head].subgraph
        ref tail = graph.nodes[edge.tail]
        var interface_type_name = tail.name
        var subgraph_name = tail.subgraph
        var step_for_children_index = self.ensure_fetch_step_for_subgraph(
            store,
            parent_fetch_step_index,
            subgraph_name,
            object_type_name,
            interface_type_name,
            response_path,
            requirement,
            conditions,
            created_from_requires,
            False,
        )
        var requirement_tree = space.trees[query_node].requirements[0]
        var key = self._required_key(
            store,
            graph,
            state,
            ctx,
            space.trees[requirement_tree].node_index,
            False,
        )
        var key_to_reenter_subgraph = self.read_at(store, response_path, key)
        self.fetch_graph.step(step_for_children_index).input.add(
            store, requirement.selection_set
        )
        self.fetch_graph.step(step_for_children_index).input.add(
            store, key_to_reenter_subgraph.selection_set
        )
        var rewrite = _typename_rewrite(store, interface_type_name)
        self.fetch_graph.step(step_for_children_index).add_input_rewrite(
            rewrite^
        )
        self.fetch_graph.step(parent_fetch_step_index).add_output_typename_at(
            store, response_path, fetch_path
        )
        var step_for_requirements_index = (
            self.create_fetch_step_for_entity_call(
                store,
                parent_fetch_step_index,
                head_subgraph_name,
                object_type_name,
                interface_type_name,
                response_path,
                conditions,
                False,
            )
        )
        self.fetch_graph.step(step_for_requirements_index).input.add(
            store, key_to_reenter_subgraph.selection_set
        )
        # parent -> step_for_requirements -> step_for_children
        _ = self.fetch_graph.connect(
            parent_fetch_step_index, step_for_requirements_index
        )
        var leaves = self.process_query_node(
            store,
            graph,
            state,
            ctx,
            space,
            requirement_tree,
            step_for_requirements_index,
            response_path,
            MergePath(),
            NONE,
            conditions,
            True,
        )
        self._connect_leaves(leaves, step_for_children_index)
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            step_for_children_index,
            response_path,
            MergePath(),
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    # --- root moves -----------------------------------------------------

    def process_subgraph_entrypoint_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        subgraph_name: Int,
        type_name: Int,
        operation_kind: OperationKind,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process an entrypoint into a subgraph's root type, as upstream
        `process_subgraph_entrypoint_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The root step.
            subgraph_name: The subgraph, as a symbol.
            type_name: The root type, as a symbol.
            operation_kind: The operation kind.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        var fetch_step_index = self.create_fetch_step_for_root_move(
            store,
            parent_fetch_step_index,
            subgraph_name,
            type_name,
            operation_kind,
            space.trees[query_node].mutation_field_position,
            MergePath(),
            conditions.without_current(),
        )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            fetch_step_index,
            MergePath(),
            MergePath(),
            NONE,
            conditions.without_current(),
            created_from_requires,
        )

    def process_subgraph_reentry(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        edge_index: Int,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        created_from_requires: Bool,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        conditions: Conditions,
    ) raises -> List[Int]:
        """Process a field that reenters a root type in another fetch, as
        upstream `process_subgraph_reentry`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            edge_index: The reentry move.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the field goes into.
            created_from_requires: Whether the planner adds the fields.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            conditions: The conditions.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        ref edge = graph.edges[edge_index]
        var field_name = edge.name
        var list_depth = edge.list_depth
        # The tail of a reentry move is the root type of a subgraph.
        ref tail = graph.nodes[edge.tail]
        var type_name = tail.name
        var subgraph_name = tail.subgraph
        var field_cond = self._condition_to_apply(
            parent_fetch_step_index,
            requiring_fetch_step_index,
            fetch_path,
            conditions.current,
        )
        var field_alias = self.alias_at(
            store,
            space,
            response_path,
            query_node,
            field_name,
            created_from_requires,
        )
        var set = _single_field_set(
            store,
            field_name,
            field_alias,
            space.trees[query_node].args,
            field_cond,
            True,
        )
        self.fetch_graph.step(parent_fetch_step_index).add_output_at(
            store, response_path, fetch_path, set
        )
        var child_response_path = response_path.push(
            Segment.field(field_name, field_alias, NONE, Cond.none())
        )
        for _ in range(list_depth):
            child_response_path = child_response_path.push(Segment.list())
        var fetch_step_index = self.create_fetch_step_for_root_move(
            store,
            parent_fetch_step_index,
            subgraph_name,
            type_name,
            OperationKind.QUERY,
            space.trees[query_node].mutation_field_position,
            child_response_path,
            conditions,
        )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            fetch_step_index,
            child_response_path,
            MergePath(),
            requiring_fetch_step_index,
            conditions.without_current(),
            created_from_requires,
        )

    # --- type conditions ------------------------------------------------

    def process_selfie_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        requiring_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        target_type_name: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a type condition on the same type, as upstream
        `process_selfie_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the fragment goes into.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            target_type_name: The type, as a symbol.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        var condition = conditions.current
        var condition_on_step = condition.is_some() and (
            self.fetch_graph.is_condition_on_step(
                parent_fetch_step_index, requiring_fetch_step_index, condition
            )
        )
        var segment_condition = Cond.none() if condition_on_step else condition
        var set = store.new_set()
        store.append(
            set,
            store.add_item(
                ItemKind.FRAGMENT,
                target_type_name,
                skip=segment_condition.skip,
                include=segment_condition.include,
            ),
        )
        self.fetch_graph.step(parent_fetch_step_index).add_output_at(
            store, response_path, fetch_path, set
        )
        var types = store.single_type_set(target_type_name)
        var child_response_path = response_path.push(
            Segment.type_condition(types, segment_condition)
        )
        var child_fetch_path = fetch_path.push(
            Segment.type_condition(types, segment_condition)
        )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            parent_fetch_step_index,
            child_response_path,
            child_fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    def process_abstract_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        requiring_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        target_type_name: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a move from an abstract type to an object type, as
        upstream `process_abstract_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the fragment goes into.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            target_type_name: The object type, as a symbol.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        # The condition goes down to the children, and each child applies it.
        # A child with another condition carries only its own, so then the
        # fragment has to keep the condition.
        var condition = conditions.current
        var segment_condition = Cond.none()
        if condition.is_some():
            for child in space.trees[query_node].children:  # pragma: no branch
                # A type move is for something below it.
                var own = space.trees[child].cond
                if own.is_some() and own != condition:
                    segment_condition = self._condition_to_apply(
                        parent_fetch_step_index,
                        requiring_fetch_step_index,
                        fetch_path,
                        condition,
                    )
                    break
        var set = store.new_set()
        store.append(
            set, store.add_item(ItemKind.FIELD, store.sym("__typename"))
        )
        # The type, or all the types that the fragment is planned for.
        var types = store.single_type_set(target_type_name)
        var planned = space.trees[query_node].types
        if planned != NONE:
            types = store.type_set(space.type_lists[planned])
        # A type set has at least one type.
        for type_name in store.type_sets[types].copy():  # pragma: no branch
            store.append(
                set,
                store.add_item(
                    ItemKind.FRAGMENT,
                    type_name,
                    skip=segment_condition.skip,
                    include=segment_condition.include,
                ),
            )
        self.fetch_graph.step(parent_fetch_step_index).add_output_at(
            store, response_path, fetch_path, set
        )
        var child_response_path = response_path.push(
            Segment.type_condition(types, segment_condition)
        )
        var child_fetch_path = fetch_path.push(
            Segment.type_condition(types, segment_condition)
        )
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            parent_fetch_step_index,
            child_response_path,
            child_fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    # --- fields ---------------------------------------------------------

    def process_plain_field_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        requiring_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        edge_index: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a field the parent step fetches itself, as upstream
        `process_plain_field_edge`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The step the field goes into.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            edge_index: The field move.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the field.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        if requiring_fetch_step_index != NONE:
            _ = self.fetch_graph.connect(
                parent_fetch_step_index, requiring_fetch_step_index
            )
        var field_name = graph.edges[edge_index].name
        var list_depth = graph.edges[edge_index].list_depth
        var segment_condition = self._condition_to_apply(
            parent_fetch_step_index,
            requiring_fetch_step_index,
            fetch_path,
            conditions.current,
        )
        var field_alias = self.alias_at(
            store,
            space,
            response_path,
            query_node,
            field_name,
            created_from_requires,
        )
        var args = space.trees[query_node].args
        var set = _single_field_set(
            store, field_name, field_alias, args, segment_condition, False
        )
        self.fetch_graph.step(parent_fetch_step_index).add_output_at(
            store, response_path, fetch_path, set
        )
        if len(space.trees[query_node].children) == 0:
            # A leaf needs no path to its children.
            return [parent_fetch_step_index]
        var segment = Segment.field(
            field_name, field_alias, args, segment_condition
        )
        var child_response_path = response_path.push(segment)
        var child_fetch_path = fetch_path.push(segment)
        for _ in range(list_depth):
            child_response_path = child_response_path.push(Segment.list())
            child_fetch_path = child_fetch_path.push(Segment.list())
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            parent_fetch_step_index,
            child_response_path,
            child_fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    def process_requires_field_edge(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        requiring_fetch_step_index: Int,
        edge_index: Int,
        conditions: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process a field with `@requires`, as upstream
        `process_requires_field_edge`.

        The field goes into an entity call that waits for every step that
        fetches a required field, and the step that holds the objects
        writes the key.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The current step.
            response_path: The response path.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            edge_index: The field move.
            conditions: The conditions.
            created_from_requires: Whether the planner adds the field.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        # The caller sends only a field move with `@requires` or
        # `@fromContext` here, and its head is a subgraph type.
        ref edge = graph.edges[edge_index]
        var requires = TypeAwareSelection(
            edge.requirement_type, edge.requirements
        )
        var field_name = edge.name
        var list_depth = edge.list_depth
        var has_requires = edge.requirements != NONE
        var has_context = len(edge.context_arguments) > 0
        ref head = graph.nodes[edge.head]
        var head_type_name = head.name
        var head_subgraph_name = head.subgraph
        var is_interface_object = head.is_interface_object
        var is_using_provides = head.is_using_provides()
        var real_parent_fetch_step_index = parent_fetch_step_index
        # The type and subgraph the objects came from.
        var holder_node = edge.head
        var selecting = self.fetch_graph.step(
            parent_fetch_step_index
        ).output.is_selecting_definition(head_type_name)
        var parent_path_len = len(
            self.fetch_graph.step(parent_fetch_step_index).response_path
        )
        if selecting and not (parent_path_len < len(response_path)):
            # The parent is an entity call of the same type: go to the step
            # that holds the object the entity call extends. Every entity
            # call records its owner when it is made.
            real_parent_fetch_step_index = self.entity_owners[
                parent_fetch_step_index
            ]
            holder_node = self.entity_sources.get(
                _pair(parent_fetch_step_index, edge.head)
            ).or_else(NONE)
        # The objects go back into this subgraph with one of its keys. When the
        # subgraph they came from resolves a key, it fetches the key too. When
        # not, the entity call above was made with a key of this subgraph. The
        # key is in the response before that call runs, so use the same key,
        # and wait for the same steps. A step with a holder but no entity move
        # is a reentry, and that used a key that its holder resolves.
        var key_already_fetched_by = List[Int]()
        var found_key: Optional[TypeAwareSelection] = None
        if (
            holder_node != NONE
            and real_parent_fetch_step_index != parent_fetch_step_index
        ):
            found_key = self.find_satisfiable_key(
                store, graph, state, ctx, edge.head, holder_node, True
            )
            if not found_key:
                found_key = self._key_of_entity_call(
                    graph, parent_fetch_step_index, edge.head
                )
                key_already_fetched_by = self.fetch_graph.parent_steps(
                    parent_fetch_step_index
                )
                holder_node = NONE
        if not found_key:
            found_key = self._required_key(
                store, graph, state, ctx, edge.head, True
            )
        var key = found_key.value()
        # What the entity calls read, and the keys the step holding the
        # objects writes.
        var requires_input = TypeAwareSelection(NONE, NONE)
        if has_requires:
            requires_input = self.read_at(store, response_path, requires)
        var key_input = self.read_at(store, response_path, key)
        var key_output = self.response_keys.output(
            store, response_path, key.selection_set
        )
        var field_alias = self.alias_at(
            store,
            space,
            response_path,
            query_node,
            field_name,
            created_from_requires,
        )
        # A scalar with `@requires` that is planned at this place already, under
        # the same conditions, has its value on the way.
        var planned = String()
        if len(space.trees[query_node].children) == 0 and not has_context:
            planned = _planned_requires_key(
                store,
                response_path,
                edge_index,
                field_alias,
                space.trees[query_node].args,
                conditions,
                _gates(self.gates, conditions),
            )
            var known = self.planned_requires.get(planned)
            if known:
                return [known.value()]
        # On a `@provides` path, the fetch that went through the path gets the
        # required fields that only exist on that path. And when all the
        # requirements leave right away to other subgraphs, a fetch here would
        # get nothing of its own.
        var requirements_start_at_reentry = (
            not has_requires
            or is_using_provides
            or (
                holder_node != NONE
                and len(key_already_fetched_by) == 0
                and not has_context
                and not is_interface_object
                and self._leave_right_away(
                    store,
                    graph,
                    state,
                    ctx,
                    space,
                    space.trees[query_node].requirements[0],
                    holder_node,
                )
            )
        )
        var step_for_children_index: Int
        var jump_keys = List[TypeAwareSelection]()
        if requirements_start_at_reentry:
            pass
        elif len(key_already_fetched_by) > 0:
            jump_keys = self._jump_keys_in(
                store,
                graph,
                space,
                space.trees[query_node].requirements[0],
                key,
            )
        elif holder_node != NONE:
            jump_keys = self._jump_keys(
                store,
                graph,
                state,
                ctx,
                space,
                space.trees[query_node].requirements[0],
                holder_node,
            )
        var args = space.trees[query_node].args
        if has_context:
            step_for_children_index = self.create_fetch_step_for_entity_call(
                store,
                real_parent_fetch_step_index,
                head_subgraph_name,
                head_type_name,
                head_type_name,
                response_path,
                conditions,
                True,
            )
            args = self._add_context_arguments(
                store,
                graph,
                space,
                query_node,
                edge_index,
                response_path,
                step_for_children_index,
            )
        else:
            step_for_children_index = self.ensure_fetch_step_for_requirement(
                store,
                real_parent_fetch_step_index,
                head_subgraph_name,
                head_type_name,
                response_path,
                conditions,
                requires_input,
            )
        for name in _planned_with(store, response_path, head_type_name):
            self._take_type(store, step_for_children_index, name)
        var source = _pair(step_for_children_index, edge.head)
        if holder_node != NONE and source not in self.entity_sources:
            self.entity_sources[source] = holder_node
        var field_set = _single_field_set(
            store, field_name, field_alias, args, Cond.none(), False
        )
        self.fetch_graph.step(step_for_children_index).add_output_at(
            store, response_path, MergePath(), field_set
        )
        if is_interface_object:
            var rewrite = _typename_rewrite(store, head_type_name)
            self.fetch_graph.step(step_for_children_index).add_input_rewrite(
                rewrite^
            )
        if has_requires:
            self._add_input_for_types(
                store,
                step_for_children_index,
                response_path,
                head_type_name,
                requires_input.selection_set,
            )
        self._add_input_for_types(
            store,
            step_for_children_index,
            response_path,
            head_type_name,
            key_input.selection_set,
        )
        # The step holding the objects is above them.
        var real_parent_path_len = len(
            self.fetch_graph.step(real_parent_fetch_step_index).response_path
        )
        var key_to_reenter_at = response_path.slice_from(real_parent_path_len)
        # A key that is already in the response only needs this step to wait
        # for the steps that put it there.
        if len(key_already_fetched_by) == 0:
            self.fetch_graph.step(real_parent_fetch_step_index).add_output_at(
                store, response_path, key_to_reenter_at, key_output
            )
            self.fetch_graph.step(
                real_parent_fetch_step_index
            ).add_output_typename_at(store, response_path, key_to_reenter_at)
        self._connect_leaves(key_already_fetched_by, step_for_children_index)
        var step_for_requirements_index = real_parent_fetch_step_index
        var requirements_fetch_path = key_to_reenter_at.copy()
        if not requirements_start_at_reentry:
            step_for_requirements_index = (
                self.create_fetch_step_for_entity_call(
                    store,
                    real_parent_fetch_step_index,
                    head_subgraph_name,
                    head_type_name,
                    head_type_name,
                    response_path,
                    conditions,
                    True,
                )
            )
            ref requirements_step = self.fetch_graph.steps[
                step_for_requirements_index
            ]
            requirements_step.flags = requirements_step.flags.with_flag(
                FetchStepFlags.FETCHES_REQUIREMENTS
            )
            self._add_input_for_types(
                store,
                step_for_requirements_index,
                response_path,
                head_type_name,
                key_input.selection_set,
            )
            _ = self.fetch_graph.connect(
                real_parent_fetch_step_index, step_for_requirements_index
            )
            self._connect_leaves(
                key_already_fetched_by, step_for_requirements_index
            )
            requirements_fetch_path = MergePath()
            if holder_node != NONE:
                self.entity_sources[
                    _pair(step_for_requirements_index, edge.head)
                ] = holder_node
            # The requirements need another key to get to their subgraph. When
            # the response has that key already, or the subgraph of the objects
            # can fetch it too, the entity call sends it.
            for jump in jump_keys:
                var input = self.read_at(store, response_path, jump)
                self._add_input_for_types(
                    store,
                    step_for_requirements_index,
                    response_path,
                    head_type_name,
                    input.selection_set,
                )
                if len(key_already_fetched_by) > 0:
                    continue
                var output = self.response_keys.output(
                    store, response_path, jump.selection_set
                )
                self.fetch_graph.step(
                    real_parent_fetch_step_index
                ).add_output_at(store, response_path, key_to_reenter_at, output)
        var segment = Segment.field(field_name, field_alias, args, Cond.none())
        var child_response_path = response_path.push(segment)
        var child_fetch_path = MergePath().push(segment)
        for _ in range(list_depth):
            child_response_path = child_response_path.push(Segment.list())
            child_fetch_path = child_fetch_path.push(Segment.list())
        var leaves: List[Int]
        if has_requires:
            leaves = self.process_query_node(
                store,
                graph,
                state,
                ctx,
                space,
                space.trees[query_node].requirements[0],
                step_for_requirements_index,
                response_path,
                requirements_fetch_path,
                NONE,
                conditions,
                True,
            )
        else:
            leaves = [step_for_requirements_index]
        # Every leaf of the requirements becomes a parent of the step with
        # the field: f0 -> f2 -> f1 for `f0 { f1 @requires(fields: f2) }`.
        self._connect_leaves(leaves, step_for_children_index)
        if planned:
            self.planned_requires[planned] = step_for_children_index
        return self.process_children_for_fetch_steps(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            step_for_children_index,
            child_response_path,
            child_fetch_path,
            requiring_fetch_step_index,
            conditions,
            created_from_requires,
        )

    def _jump_keys_in(
        self,
        store: Store,
        graph: Graph,
        space: PlanSpace,
        requirements: Int,
        key: TypeAwareSelection,
    ) -> List[TypeAwareSelection]:
        """Return the keys of the entity calls a requirement starts with that
        are a part of a key in the response."""
        var out = List[TypeAwareSelection]()
        for edge in _jumps(graph, space, requirements):
            ref found = graph.edges[edge]
            if found.requirement_type == key.type_name and items_are_subset_of(
                store, key.selection_set, found.requirements
            ):
                out.append(
                    TypeAwareSelection(
                        found.requirement_type, found.requirements
                    )
                )
        return out^

    def _jump_keys(
        mut self,
        store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        requirements: Int,
        holder_node: Int,
    ) raises -> List[TypeAwareSelection]:
        """Return the keys of the entity calls a requirement starts with that
        the subgraph of the objects resolves in place."""
        var out = List[TypeAwareSelection]()
        for edge in _jumps(graph, space, requirements):
            if self._satisfiable_from(
                store, graph, state, ctx, edge, holder_node
            ):
                ref found = graph.edges[edge]
                out.append(
                    TypeAwareSelection(
                        found.requirement_type, found.requirements
                    )
                )
        return out^

    # --- context --------------------------------------------------------

    def _process_context_requirements(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        conditions: Conditions,
    ) raises:
        """Fetch the context values that a field below a node reads from this
        node's parent object."""
        ref requirements = space.node_contexts[
            space.trees[query_node].context
        ].requirements
        for requirement in requirements:
            self.fetch_graph.step(
                parent_fetch_step_index
            ).add_output_typename_at(store, response_path, fetch_path)
            var producers = self.process_query_node(
                store,
                graph,
                state,
                ctx,
                space,
                requirement,
                parent_fetch_step_index,
                response_path,
                fetch_path,
                NONE,
                conditions,
                True,
            )
            # A context requirement tree always has its coordinate.
            ref context = space.node_contexts[space.trees[requirement].context]
            var key = _producer_key(
                store, response_path, context.edge, context.argument
            )
            var known = self.context_producers.get(key).or_else(List[Int]())
            known.extend(producers^)
            self.context_producers[key] = known^

    def _new_context_variable(mut self, mut store: Store) -> Int:
        """Return the next free `__context_{n}` name, as a symbol."""
        while True:
            var name = store.sym(
                "__context_" + String(self.context_variable_counter)
            )
            self.context_variable_counter += 1
            if name not in self.operation_variables:
                return name

    def _add_context_arguments(
        mut self,
        mut store: Store,
        graph: Graph,
        space: PlanSpace,
        query_node: Int,
        edge_index: Int,
        response_path: MergePath,
        step_index: Int,
    ) raises -> Int:
        """Give a field its `@fromContext` arguments: a variable for each
        one, and the rewrites that read its value from the ancestor.

        Returns the interned arguments of the field."""
        var names = List[Int]()
        var values = List[Int]()
        var own = space.trees[query_node].args
        if own != NONE:
            names = store.args[own].names.copy()
            values = store.args[own].values.copy()
        ref tree = space.trees[query_node]
        for needed in space.node_contexts[
            tree.context
        ].resolved:  # pragma: no branch
            # The field has a context argument.
            ref requirement = space.context_requirements[needed]
            ref argument = graph.edges[edge_index].context_arguments[
                requirement.argument
            ]
            # A contextual field inside a `@requires` or a context selection
            # sees only the ancestors below the root of that selection.
            var ancestor = _ancestor_path(response_path, requirement.levels)
            var producers = Optional[List[Int]](None)
            if ancestor:
                producers = self.context_producers.get(
                    _producer_key(
                        store,
                        ancestor.value(),
                        edge_index,
                        requirement.argument,
                    )
                )
            if not producers:
                raise Error(
                    "@fromContext on a field selected by @requires or another"
                    " @fromContext selection is not supported"
                )
            self.fetch_graph.uses_context = True
            for producer in producers.value():  # pragma: no branch
                # A context selection has a leaf, and a step fetches it.
                _ = self.fetch_graph.connect(producer, step_index)
                var id = self.fetch_graph.steps[producer].id
                ref step = self.fetch_graph.steps[step_index]
                if id not in step.context_producers:
                    step.context_producers.append(id)
            # The same field and ancestor give the same value, so one variable
            # is enough. Two copies of a field then have the same arguments and
            # can merge.
            var variable_key = _producer_key(
                store, ancestor.value(), edge_index, requirement.argument
            )
            variable_key += ":"
            variable_key += String(requirement.selection)
            variable_key += ":"
            variable_key += String(requirement.levels)
            var variable = self.context_variables.get(variable_key).or_else(
                NONE
            )
            if variable == NONE:
                variable = self._new_context_variable(store)
                self.context_variables[variable_key] = variable
            var value = store.add_value(ValueKind.VARIABLE)
            store.values[value].text = variable
            names.append(argument.name)
            values.append(value)
            var type_name = argument.types[requirement.selection]
            var output = self.response_keys.output(
                store,
                ancestor.value(),
                argument.selections[requirement.selection],
            )
            var prefix = List[FetchNodePathSegment]()
            for _ in range(requirement.levels):  # pragma: no branch
                # The ancestor is at least one level up.
                prefix.append(FetchNodePathSegment.parent())
            var field_prefix = prefix.copy()
            field_prefix.append(
                FetchNodePathSegment(
                    False, NONE, store.single_type_set(type_name)
                )
            )
            var rewrites = List[FetchRewrite]()
            for item in store.children(output):
                # A root field is read from the ancestor type. A root
                # fragment has its own type.
                var path = (
                    field_prefix.copy() if store.items[item].kind
                    == ItemKind.FIELD else prefix.copy()
                )
                _context_selection_rewrites(
                    store, item, path, variable, rewrites
                )
            # The step is new, and each argument has its own variable.
            ref step = self.fetch_graph.steps[step_index]
            step.has_context_rewrites = True
            step.context_rewrites.extend(rewrites^)
            step.context_variable_definitions.append(
                VariableDefinition(
                    variable, argument.type_in_graph.copy(), NONE
                )
            )
        return store.intern_args(names, values)

    # --- dispatch -------------------------------------------------------

    def process_query_node(
        mut self,
        mut store: Store,
        graph: Graph,
        state: SupergraphState,
        ctx: PlannerOverrideContext,
        space: PlanSpace,
        query_node: Int,
        parent_fetch_step_index: Int,
        response_path: MergePath,
        fetch_path: MergePath,
        requiring_fetch_step_index: Int,
        around: Conditions,
        created_from_requires: Bool,
    ) raises -> List[Int]:
        """Process one tree node by the kind of its edge, as upstream
        `process_query_node`.

        Args:
            store: The store.
            graph: The planner graph.
            state: The supergraph.
            ctx: The override context.
            space: The plan space with the trees.
            query_node: The tree node.
            parent_fetch_step_index: The parent step, or `NONE` at the root.
            response_path: The response path.
            fetch_path: The path in the parent's output.
            requiring_fetch_step_index: The requiring step, or `NONE`.
            around: The conditions from above; the node's own condition
                wins.
            created_from_requires: Whether the planner adds the fields.

        Returns:
            The leaf steps.

        Raises:
            Error: When a step cannot be built.
        """
        # A condition of the node itself goes on top of the ones around it.
        var own = space.trees[query_node].cond
        var conditions = around
        if own.is_some():
            conditions.current = own
            if (
                around.from_root == NONE
                or self.gates[around.from_root].cond != own
            ):
                self.gates.append(_Gate(own, around.from_root))
                conditions.from_root = len(self.gates) - 1
        var edge_index = space.trees[query_node].edge_from_parent
        if edge_index == NONE:
            return self.process_noop_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                response_path,
                fetch_path,
                requiring_fetch_step_index,
                conditions,
                created_from_requires,
            )
        # Only the root node has no edge, so every other node has a parent
        # step.
        ref edge = graph.edges[edge_index]
        var kind = edge.kind
        # Only a field has values to fetch for a field below it.
        if space.trees[query_node].context != NONE:
            self._process_context_requirements(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                response_path,
                fetch_path,
                conditions,
            )
        if kind == EdgeKind.SUBGRAPH_ENTRYPOINT:
            return self.process_subgraph_entrypoint_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                edge.name,
                graph.nodes[edge.tail].name,
                edge.operation_kind,
                conditions,
                created_from_requires,
            )
        if kind == EdgeKind.ENTITY_MOVE:
            return self.process_entity_move_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                response_path,
                fetch_path,
                requiring_fetch_step_index,
                edge_index,
                conditions,
                created_from_requires,
            )
        if kind == EdgeKind.REENTRY_MOVE:
            return self.process_subgraph_reentry(
                store,
                graph,
                state,
                edge_index,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                created_from_requires,
                response_path,
                fetch_path,
                requiring_fetch_step_index,
                conditions,
            )
        if kind == EdgeKind.FIELD_MOVE:
            if len(edge.context_arguments) > 0 or (
                edge.requirements != NONE
                and not requirements_resolve_in_place(graph, space, query_node)
            ):
                return self.process_requires_field_edge(
                    store,
                    graph,
                    state,
                    ctx,
                    space,
                    query_node,
                    parent_fetch_step_index,
                    response_path,
                    requiring_fetch_step_index,
                    edge_index,
                    conditions,
                    created_from_requires,
                )
            # Required fields we can get from here go into the same fetch as
            # the field.
            self.process_requirements_for_fetch_steps(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                requiring_fetch_step_index,
                conditions,
                response_path,
                fetch_path,
            )
            return self.process_plain_field_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                requiring_fetch_step_index,
                response_path,
                fetch_path,
                edge_index,
                conditions,
                created_from_requires,
            )
        if kind == EdgeKind.SELFIE:
            return self.process_selfie_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                requiring_fetch_step_index,
                response_path,
                fetch_path,
                edge.name,
                conditions,
                created_from_requires,
            )
        if kind == EdgeKind.ABSTRACT_MOVE:
            return self.process_abstract_edge(
                store,
                graph,
                state,
                ctx,
                space,
                query_node,
                parent_fetch_step_index,
                requiring_fetch_step_index,
                response_path,
                fetch_path,
                edge.name,
                conditions,
                created_from_requires,
            )
        return self.process_interface_object_type_move_edge(
            store,
            graph,
            state,
            ctx,
            space,
            query_node,
            parent_fetch_step_index,
            response_path,
            fetch_path,
            requiring_fetch_step_index,
            edge_index,
            edge.name,
            conditions,
            created_from_requires,
        )


def build_fetch_graph(
    mut store: Store,
    graph: Graph,
    state: SupergraphState,
    ctx: PlannerOverrideContext,
    space: PlanSpace,
    root_tree: Int,
    operation: OperationDefinition,
    selection_set: Int,
) raises -> FetchGraph:
    """Build the fetch graph of a query tree, as upstream
    `build_fetch_graph_from_query_tree` before it optimizes the graph and
    collects the variable usages.

    Args:
        store: The store.
        graph: The planner graph.
        state: The supergraph.
        ctx: The override context.
        space: The plan space with the trees.
        root_tree: The root tree node, from `find_best_combination`.
        operation: The normalized operation.
        selection_set: The selections that the tree is for, with the
            fragments that `group_fragments` splits.

    Returns:
        The fetch graph, with `root_index` set.

    Raises:
        Error: When a step cannot be built.
    """
    var builder = FetchGraphBuilder(operation.kind)
    builder.response_keys = ResponseKeys.from_operation(store, selection_set)
    for variable in operation.variables:
        if store.name(variable.name).startswith("__context_"):
            builder.operation_variables.append(variable.name)
    _ = builder.process_query_node(
        store,
        graph,
        state,
        ctx,
        space,
        root_tree,
        NONE,
        MergePath(),
        MergePath(),
        NONE,
        Conditions(NONE, Cond.none()),
        False,
    )
    # Every step hangs under the no-op step of the root node, so the graph
    # has that one root step.
    builder.fetch_graph.root_index = builder.fetch_graph.roots()[0]
    var several_types = builder.batched.copy()
    several_types.update(builder.others)
    drop_covered_requirement_steps(
        store, state, builder.fetch_graph, several_types
    )
    var batched = List[Int]()
    for step in several_types.keys():
        batched.append(step)
    var fetch_graph = builder^.into_fetch_graph()
    finish_batched_steps(store, state, fetch_graph, batched)
    return fetch_graph^
