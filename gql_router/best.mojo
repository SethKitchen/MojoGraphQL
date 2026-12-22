# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The choice of one path per leaf.

Port of Hive Router `0.6.2` `src/query_planner/planner/best.rs`.

A plan is better with fewer waves of fetches that run one after another, then
with fewer fetches, then with a smaller tree. A fetch is counted as the fetch
graph makes it: the root fetch of a subgraph, or the entity calls to a
subgraph after the same number of other entity calls, however many paths need
them.

The number of plans is the product of the number of choices of each leaf, so
the search is greedy. The leaves with one path go into the plan first. Then
each other leaf, fewest choices first, takes the candidate that adds the
least to the plan so far.

**Differences from upstream.** Upstream works out the cost and the fetches of
a candidate from its path, and it builds the tree only when it needs it. Here a
tree node keeps its cost, so each candidate has its tree from the start. The
result is the same: the tests of upstream compare the two.
"""

from gql_router.ast import NONE
from gql_router.federation_spec import OperationKind
from gql_router.graph import EdgeKind, Graph
from gql_router.query_tree import (
    CROSS_SUBGRAPH_COST,
    OperationPath,
    PlanSpace,
)
from gql_router.walker import ResolvedOperation


@fieldwise_init
struct FetchKey(Equatable, Hashable, ImplicitlyCopyable, Movable):
    """A fetch as the fetch graph makes it, as upstream `FetchKey`.

    The parts are packed in the sort order of upstream: whether it is an
    entity call, the subgraph, how many entity calls run before it, and the
    position of the mutation field.
    """

    var value: Int
    """The packed parts."""

    @staticmethod
    def of(
        is_entity_call: Bool, subgraph: Int, depth: Int, position: Int
    ) -> FetchKey:
        """Pack the parts of a key.

        Args:
            is_entity_call: Whether it is an entity call or a root fetch.
            subgraph: The index of the subgraph.
            depth: How many entity calls run before it.
            position: The position of the mutation field, or `NONE`.

        Returns:
            The key.
        """
        return FetchKey(
            (Int(is_entity_call) << 60)
            | (subgraph << 40)
            | (depth << 20)
            | (position + 1)
        )

    def wave(self) -> Int:
        """Return the wave the fetch runs in, from 1.

        Returns:
            1 for a root fetch. An entity call runs after as many waves as
            there are entity calls before it.
        """
        if self.value >> 60 == 0:
            return 1
        return ((self.value >> 20) & 0xFFFFF) + 2

    def position(self) -> Int:
        """Return the position of the mutation field.

        Returns:
            The position, or `NONE`.
        """
        return (self.value & 0xFFFFF) - 1

    def is_root(self) -> Bool:
        """Return True for a root fetch.

        Returns:
            Whether the key is not an entity call.
        """
        return self.value >> 60 == 0


struct _FetchWalk(Movable):
    """The fetches of a query tree, as upstream `FetchWalk`."""

    var fetches: List[FetchKey]
    """The fetches, without repeats."""
    var crossings: Int
    """The nodes that resolve a context, a fetch each."""

    def __init__(out self):
        """Start with no fetch."""
        self.fetches = List[FetchKey]()
        self.crossings = 0

    def _insert(mut self, key: FetchKey):
        """Add a fetch once."""
        if key not in self.fetches:
            self.fetches.append(key)

    def node(
        mut self,
        graph: Graph,
        space: PlanSpace,
        tree: Int,
        depth: Int,
        object_depth: Int,
        outer_position: Int,
    ) -> Int:
        """Add the fetches of a tree, as upstream `FetchWalk::node`.

        `object_depth` is where the calls for a `@requires` on the object of
        this node go: next to the entity call that got the object, because the
        requirement is read from where the object came from.

        Returns:
            The depth of the deepest entity call of the tree, or `NONE`.
        """
        ref node = space.trees[tree]
        var position = node.mutation_field_position
        if position == NONE:
            position = outer_position
        var subgraph = graph.nodes[node.node_index].subgraph_index
        var is_requires = _is_field(graph, space, tree)
        if (
            node.edge_from_parent != NONE
            and graph.edges[node.edge_from_parent].kind
            == EdgeKind.SUBGRAPH_ENTRYPOINT
        ):
            self._insert(FetchKey.of(False, subgraph, 0, position))
        # An entity call that only gets fields with a `@requires` has no fetch
        # of its own: the calls for those fields ask for the object.
        var only_requires = len(node.children) > 0
        for child in node.children:
            if len(space.trees[child].requirements) == 0 or not _is_field(
                graph, space, child
            ):
                only_requires = False
                break
        # The call waits for the calls that get what it needs.
        var deepest = NONE
        var call_depth = depth
        var requirement_depth = object_depth if is_requires else depth
        for requirement in node.requirements:
            var needs = self.node(
                graph,
                space,
                requirement,
                requirement_depth,
                requirement_depth,
                position,
            )
            call_depth = max(call_depth, needs + 1)
            deepest = max(deepest, needs)
        var has_requirements = len(node.requirements) > 0
        if has_requirements and (is_requires or not only_requires):
            self._insert(FetchKey.of(True, subgraph, call_depth, position))
            deepest = max(deepest, call_depth)
        if node.context != NONE:
            ref context = space.node_contexts[node.context]
            if len(context.resolved) > 0:
                self.crossings += 1
            for requirement in context.requirements:
                deepest = max(
                    deepest,
                    self.node(
                        graph,
                        space,
                        requirement,
                        depth,
                        object_depth,
                        position,
                    ),
                )
        var child_depth = call_depth + 1 if has_requirements else depth
        # The fields of an entity call are on the object it got. The others
        # come after this fetch.
        var child_object_depth = child_depth
        if has_requirements and not is_requires:
            child_object_depth = call_depth
        for child in node.children:
            deepest = max(
                deepest,
                self.node(
                    graph,
                    space,
                    child,
                    child_depth,
                    child_object_depth,
                    position,
                ),
            )
        return deepest


def _is_field(graph: Graph, space: PlanSpace, tree: Int) -> Bool:
    """Return True if a field move reaches a tree node."""
    var edge = space.trees[tree].edge_from_parent
    return edge != NONE and graph.edges[edge].kind == EdgeKind.FIELD_MOVE


@fieldwise_init
struct _Candidate(Copyable, Movable):
    """One way to get a leaf, as upstream `Candidate`."""

    var tree: Int
    """The query tree of the path."""
    var cost: Int
    """The cost of the tree."""
    var fetches: List[FetchKey]
    """The fetches of the tree."""
    var crossings: Int
    """The nodes that resolve a context, a fetch each."""


def _candidate(
    mut space: PlanSpace, graph: Graph, path: OperationPath, position: Int
) -> _Candidate:
    """Return the candidate of a path."""
    var tree = space.tree_from_path(graph, path, position)
    var walk = _FetchWalk()
    _ = walk.node(graph, space, tree, 0, 0, NONE)
    return _Candidate(
        tree, space.trees[tree].cost, walk.fetches.copy(), walk.crossings
    )


struct _Fetches(Movable):
    """The fetches of the plan so far, as upstream `Fetches`."""

    var keys: Dict[FetchKey, Bool]
    """The fetches."""
    var waves: Dict[Int, Int]
    """The waves of each mutation field. The fields of a mutation run one
    after another; the fields of a query run at the same time."""

    def __init__(out self):
        """Start with no fetch."""
        self.keys = Dict[FetchKey, Bool]()
        self.waves = Dict[Int, Int]()

    def add(mut self, candidate: _Candidate):
        """Add the fetches of a candidate."""
        for key in candidate.fetches:  # pragma: no branch
            # A path has a root fetch.
            var position = key.position()
            self.waves[position] = max(self.waves.get(position, 0), key.wave())
            self.keys[key] = True

    def added_by(self, candidate: _Candidate) -> Tuple[Int, Int]:
        """Return the waves and the fetches that a candidate adds to the
        plan. The fetches of a path are all at the position of its field."""
        var fetches = candidate.crossings
        var most = 0
        var position = NONE
        for key in candidate.fetches:  # pragma: no branch
            # A path has a root fetch.
            most = max(most, key.wave())
            position = key.position()
            if key not in self.keys:
                fetches += 1
        return (max(most - self.waves.get(position, 0), 0), fetches)


struct _Coverage(Movable):
    """Which leaves the fetches of the plan cover, as upstream `Coverage`. It
    changes when a pick adds a fetch, so a tie-break does not go through every
    leaf for every tied candidate."""

    var needed_by: Dict[FetchKey, List[Tuple[Int, Int]]]
    """The candidates, as a leaf and a position, that need each fetch that
    the plan does not make yet."""
    var missing: List[List[Int]]
    """For each candidate of each leaf, how many fetches are missing."""
    var covered: List[Bool]
    """The leaves with a candidate that misses no fetch."""

    def __init__(out self, groups: List[List[_Candidate]], plan: _Fetches):
        """Count what each candidate misses in the first plan."""
        self.needed_by = Dict[FetchKey, List[Tuple[Int, Int]]]()
        self.missing = List[List[Int]](capacity=len(groups))
        self.covered = List[Bool](capacity=len(groups))
        for leaf in range(len(groups)):  # pragma: no branch
            # There is a leaf.
            var counts = List[Int](capacity=len(groups[leaf]))
            for at in range(len(groups[leaf])):  # pragma: no branch
                # A leaf has two paths or more.
                var count = 0
                for key in groups[leaf][at].fetches:  # pragma: no branch
                    # A path has a root fetch.
                    if key not in plan.keys:
                        count += 1
                        self.needed_by.setdefault(key, []).append((leaf, at))
                counts.append(count)
            self.covered.append(0 in counts)
            self.missing.append(counts^)

    def made(mut self, key: FetchKey):
        """Record that the plan makes a fetch now."""
        for entry in self.needed_by.pop(key, []):  # pragma: no branch
            # A candidate needs each fetch that the plan did not make.
            self.missing[entry[0]][entry[1]] -= 1
            if self.missing[entry[0]][entry[1]] == 0:
                self.covered[entry[0]] = True

    def served_by(
        self,
        groups: List[List[_Candidate]],
        position: Int,
        added: List[FetchKey],
        plan: _Fetches,
    ) -> Int:
        """Return how many leaves after `position`, not covered yet, need only
        the fetches of the plan and `added`."""
        var served = List[Int]()
        for key in added:
            # The plan does not make the fetch, so the key is there.
            var needed = self.needed_by.get(key)
            for entry in needed.value():  # pragma: no branch
                # A candidate needs it.
                var leaf = entry[0]
                if (
                    leaf <= position
                    or self.covered[leaf]
                    or self.missing[leaf][entry[1]] > len(added)
                    or leaf in served
                ):
                    continue
                var has_all = True
                for other in groups[leaf][
                    entry[1]
                ].fetches:  # pragma: no branch
                    # A path has a root fetch.
                    if other not in plan.keys and other not in added:
                        has_all = False
                        break
                if has_all:
                    served.append(leaf)
        return len(served)


def find_best_combination(
    mut space: PlanSpace, graph: Graph, var operation: ResolvedOperation
) raises -> Int:
    """Return the best query tree, as upstream `find_best_combination`.

    Args:
        space: The plan space with the paths.
        graph: The graph.
        operation: The paths of each leaf.

    Returns:
        The root tree node.

    Raises:
        Error: When there is no leaf, or a leaf has no path.
    """
    _pick_entrypoints(space, graph, operation)
    if len(operation.root_field_groups) == 0:
        raise Error("Failed to build a plan")
    var is_mutation = operation.operation_kind == OperationKind.MUTATION
    var plan = NONE
    var fetches = _Fetches()
    # The leaves with one path are in every plan.
    var groups = List[List[_Candidate]]()
    for index in range(len(operation.root_field_groups)):  # pragma: no branch
        # There is a root field; see above.
        var position = index if is_mutation else NONE
        for ref paths in operation.root_field_groups[index]:
            if len(paths) == 0:
                raise Error("Failed to build a plan")
            if len(paths) == 1:
                var single = _candidate(space, graph, paths[0], position)
                fetches.add(single)
                plan = _merged(space, graph, plan, single.tree)
                continue
            var candidates = List[_Candidate](capacity=len(paths))
            for path in paths:  # pragma: no branch
                # There are two paths or more; see above.
                # The cheapest one first; equal costs keep their order.
                var candidate = _candidate(space, graph, path, position)
                var at = len(candidates)
                while at > 0 and candidates[at - 1].cost > candidate.cost:
                    at -= 1
                candidates.insert(at, candidate^)
            groups.append(candidates^)
    if len(groups) == 0:
        if plan == NONE:
            raise Error("Failed to build a plan")
        return plan
    _sort_by_len(groups)
    return _pick_candidates(space, graph, plan, fetches, groups)


def _pick_candidates(
    mut space: PlanSpace,
    graph: Graph,
    base: Int,
    mut fetches: _Fetches,
    groups: List[List[_Candidate]],
) -> Int:
    """Add a candidate of each leaf to the plan, and return the plan."""
    # The fetches that each leaf can use, and how many of the leaves still to
    # pick can use each of them.
    var usable = List[List[FetchKey]](capacity=len(groups))
    var users = Dict[FetchKey, Int]()
    for candidates in groups:  # pragma: no branch
        # There is a leaf.
        var keys = List[FetchKey]()
        for candidate in candidates:  # pragma: no branch
            # A leaf has two paths or more.
            for key in candidate.fetches:  # pragma: no branch
                # A path has a root fetch.
                if key not in keys:
                    keys.append(key)
                    users[key] = users.get(key, 0) + 1
        usable.append(keys^)
    var base_keys = fetches.keys.copy()
    var coverage = _Coverage(groups, fetches)
    var plan = base
    var picks = List[Int](capacity=len(groups))
    for position in range(len(groups)):  # pragma: no branch
        # There is a leaf.
        for key in usable[position]:  # pragma: no branch
            # A path has a root fetch.
            users[key] = users.get(key, 0) - 1
        var pick = _cheapest_to_add(
            space, graph, plan, fetches, users, coverage, groups, position
        )
        ref candidate = groups[position][pick]
        for key in candidate.fetches:  # pragma: no branch
            # A path has a root fetch.
            if key not in fetches.keys:
                coverage.made(key)
        fetches.add(candidate)
        plan = _merged(space, graph, plan, candidate.tree)
        picks.append(pick)
    if _drop_fetches(groups, picks, base_keys):
        plan = base
        for position in range(len(groups)):  # pragma: no branch
            # There is a leaf.
            plan = _merged(
                space, graph, plan, groups[position][picks[position]].tree
            )
    return plan


def _sort_by_len(mut groups: List[List[_Candidate]]):
    """Sort groups by length, keeping equal lengths in order."""
    for index in range(1, len(groups)):
        var at = index
        while at > 0 and len(groups[at - 1]) > len(groups[at]):
            groups.swap_elements(at - 1, at)
            at -= 1


def _merged(
    mut space: PlanSpace, graph: Graph, tree_so_far: Int, candidate: Int
) -> Int:
    """Merge a candidate into the tree so far."""
    if tree_so_far == NONE:
        return candidate
    return space.merge(graph, tree_so_far, candidate)


def _cheapest_to_add(
    space: PlanSpace,
    graph: Graph,
    plan: Int,
    fetches: _Fetches,
    users: Dict[FetchKey, Int],
    coverage: _Coverage,
    groups: List[List[_Candidate]],
    position: Int,
) -> Int:
    """Return the candidate that adds the least to the plan, as upstream
    `cheapest_to_add`.

    The order is: the fewest waves, the fewest fetches, the new fetches that
    the most leaves still to pick can use, the new fetches that serve the most
    leaves on their own, and the smallest tree. Each tie-break is only worked
    out for the candidates that are still tied.
    """
    ref candidates = groups[position]
    var tied = List[Int]()
    var least = (Int.max, Int.max)
    for index in range(len(candidates)):  # pragma: no branch
        # A leaf has two paths or more.
        var added = fetches.added_by(candidates[index])
        if added[0] < least[0] or (
            added[0] == least[0] and added[1] < least[1]
        ):
            least = added
            tied.clear()
        if added[0] == least[0] and added[1] == least[1]:
            tied.append(index)
    if len(tied) == 1:
        return tied[0]
    var added_keys = List[List[FetchKey]]()
    for index in tied:  # pragma: no branch
        # At least two are tied.
        var keys = List[FetchKey]()
        for key in candidates[index].fetches:  # pragma: no branch
            # A path has a root fetch.
            if key not in fetches.keys:
                keys.append(key)
        added_keys.append(keys^)
    var scores = List[Int]()
    for keys in added_keys:  # pragma: no branch
        # At least two are tied.
        var score = 0
        for key in keys:
            score += users.get(key, 0)
        scores.append(score)
    _keep_highest(tied, added_keys, scores)
    if len(tied) == 1:
        return tied[0]
    scores = List[Int]()
    for keys in added_keys:  # pragma: no branch
        # At least two are tied.
        scores.append(coverage.served_by(groups, position, keys, fetches))
    _keep_highest(tied, added_keys, scores)
    if len(tied) == 1:
        return tied[0]
    var best = NONE
    var best_cost = Int.max
    for index in tied:  # pragma: no branch
        # At least two are tied.
        var cost = candidates[index].cost
        if plan != NONE:
            cost = _added_by_merge(space, graph, plan, candidates[index].tree)
        if cost < best_cost:
            best_cost = cost
            best = index
    return best


def _keep_highest(
    mut tied: List[Int], mut keys: List[List[FetchKey]], scores: List[Int]
):
    """Keep the entries with the highest score, in order."""
    var highest = 0
    for score in scores:  # pragma: no branch
        # At least two are tied.
        highest = max(highest, score)
    var kept = List[Int]()
    var kept_keys = List[List[FetchKey]]()
    for index in range(len(tied)):  # pragma: no branch
        # At least two are tied.
        if scores[index] == highest:
            kept.append(tied[index])
            kept_keys.append(keys[index].copy())
    tied = kept^
    keys = kept_keys^


def _drop_fetches(
    groups: List[List[_Candidate]],
    mut picks: List[Int],
    base: Dict[FetchKey, Bool],
) -> Bool:
    """Take out the fetches that the plan can do without, as upstream
    `drop_fetches`.

    A fetch goes when every leaf that uses it has another candidate whose
    fetches the plan makes anyway. The greedy search goes a leaf at a time, so
    it can open a fetch for some leaves that later fetches cover too.

    Returns:
        Whether a pick changed.
    """
    var uses = Dict[FetchKey, Int]()
    for leaf in range(len(groups)):  # pragma: no branch
        # There is a leaf.
        for key in groups[leaf][picks[leaf]].fetches:  # pragma: no branch
            # A path has a root fetch.
            uses[key] = uses.get(key, 0) + 1
    var changed = False
    while True:
        # The least used fetch first.
        var keys = List[Tuple[Int, Int]]()
        for entry in uses.items():  # pragma: no branch
            # There is a leaf, and a path has a root fetch.
            if entry.value == 0 or entry.key in base:
                continue
            var at = len(keys)
            while at > 0 and (
                keys[at - 1][0] > entry.value
                or (
                    keys[at - 1][0] == entry.value
                    and keys[at - 1][1] > entry.key.value
                )
            ):
                at -= 1
            keys.insert(at, (entry.value, entry.key.value))
        var dropped = False
        for entry in keys:
            var key = FetchKey(entry[1])
            var leaves = List[Int]()
            var others = List[Int]()
            var all_move = True
            for leaf in range(len(groups)):  # pragma: no branch
                # There is a leaf.
                if key not in groups[leaf][picks[leaf]].fetches:
                    continue
                var other = _candidate_without(groups[leaf], key, uses, base)
                if other == NONE:
                    all_move = False
                    break
                leaves.append(leaf)
                others.append(other)
            if not all_move:
                continue
            for index in range(len(leaves)):  # pragma: no branch
                # A leaf uses the fetch.
                var leaf = leaves[index]
                for old in groups[leaf][
                    picks[leaf]
                ].fetches:  # pragma: no branch
                    # A path has a root fetch.
                    uses[old] = uses.get(old, 0) - 1
                for new in groups[leaf][
                    others[index]
                ].fetches:  # pragma: no branch
                    # A path has a root fetch.
                    uses[new] = uses.get(new, 0) + 1
                picks[leaf] = others[index]
            dropped = True
            changed = True
            break
        if not dropped:
            return changed


def _candidate_without(
    candidates: List[_Candidate],
    key: FetchKey,
    uses: Dict[FetchKey, Int],
    base: Dict[FetchKey, Bool],
) -> Int:
    """Return the first candidate whose fetches the plan makes without one of
    its fetches, or `NONE`."""
    for index in range(len(candidates)):  # pragma: no branch
        # A leaf has two paths or more.
        var is_made = True
        for other in candidates[index].fetches:  # pragma: no branch
            # A path has a root fetch.
            if other == key or (other not in base and uses.get(other, 0) == 0):
                is_made = False
                break
        if is_made:
            return index
    return NONE


def _added_by_merge(
    space: PlanSpace, graph: Graph, target: Int, source: Int
) -> Int:
    """Return how much a tree adds to the cost of the tree it merges into, as
    upstream `added_by_merge`."""
    ref into = space.trees[target]
    ref new = space.trees[source]
    var cost = _added_by_list(space, graph, into.children, new.children)
    cost += _added_by_list(space, graph, into.requirements, new.requirements)
    for requirement in new.requirements:
        if _match(space, into.requirements, requirement) == NONE:
            cost += CROSS_SUBGRAPH_COST
    if new.context != NONE:
        var known = space.context_of(into)
        ref context = space.node_contexts[new.context]
        cost += _added_by_list(
            space, graph, known.requirements, context.requirements
        )
        if len(known.resolved) == 0 and len(context.resolved) > 0:
            cost += CROSS_SUBGRAPH_COST
    return cost


def _match(space: PlanSpace, nodes: List[Int], node: Int) -> Int:
    """Return the first node of a list that a node merges into, or `NONE`."""
    for candidate in nodes:
        if space.trees_equal(candidate, node):
            return candidate
    return NONE


def _added_by_list(
    space: PlanSpace, graph: Graph, target: List[Int], source: List[Int]
) -> Int:
    """Return what the nodes of a list add to the cost of another list."""
    var cost = 0
    for node in source:
        var known = _match(space, target, node)
        if known != NONE:
            cost += _added_by_merge(space, graph, known, node)
            continue
        cost += space.trees[node].cost
        var edge = space.trees[node].edge_from_parent
        if (
            edge != NONE
            and graph.edges[edge].kind == EdgeKind.SUBGRAPH_ENTRYPOINT
        ):
            cost += CROSS_SUBGRAPH_COST
    return cost


# --- entrypoints ----------------------------------------------------------


@fieldwise_init
struct _FieldPlan(ImplicitlyCopyable, Movable):
    """What the plan of one root field on its own costs, as upstream
    `FieldPlan`."""

    var waves: Int
    """The waves."""
    var fetches: Int
    """The fetches."""
    var cost: Int
    """The cost of the tree."""
    var subgraph: Int
    """Where its root fetch goes."""

    def shares_request(self, next: _FieldPlan) -> Bool:
        """Return True if the next field runs in the request of this one. When
        this field needs more than its root fetch, the next one waits for all
        of it, in a request of its own."""
        return self.fetches <= 1 and self.subgraph == next.subgraph

    def is_less(self, other: _FieldPlan) -> Bool:
        """Compare the waves, then the fetches, then the cost."""
        if self.waves != other.waves:
            return self.waves < other.waves
        if self.fetches != other.fetches:
            return self.fetches < other.fetches
        return self.cost < other.cost


def _field_plan(space: PlanSpace, graph: Graph, tree: Int) -> _FieldPlan:
    """Return what the plan of a root field costs."""
    var walk = _FetchWalk()
    _ = walk.node(graph, space, tree, 0, 0, NONE)
    var waves = 0
    for key in walk.fetches:  # pragma: no branch
        # A path has a root fetch.
        waves = max(waves, key.wave())
    return _FieldPlan(
        waves,
        len(walk.fetches) + walk.crossings,
        space.trees[tree].cost,
        # The root fetch of the field is the first one.
        walk.fetches[0].value >> 40,
    )


def _pick_entrypoints(
    mut space: PlanSpace, graph: Graph, mut operation: ResolvedOperation
) raises:
    """Pick the subgraph of each mutation or subscription field that more than
    one subgraph can run, as upstream `pick_entrypoints`.

    Each root field is planned on its own, once for each subgraph that can run
    it. The fields cannot be picked one by one: mutation fields next to each
    other share a request when they run in the same subgraph. So the whole
    list is picked at once, and the cheapest way through it wins.
    """
    if len(operation.choice_fields) == 0:
        return
    var next_choice = 0
    # The cheapest way to each option of the field so far, and for each
    # field, the option of the field before.
    var options = List[_FieldPlan]()
    var totals = List[_FieldPlan]()
    var previous = List[List[Int]]()
    for index in range(len(operation.root_field_groups)):  # pragma: no branch
        # There is a root field with a choice.
        var field_options = List[_FieldPlan]()
        var choices: List[List[List[OperationPath]]] = [
            operation.root_field_groups[index].copy()
        ]
        if (
            next_choice < len(operation.choice_fields)
            and operation.choice_fields[next_choice] == index
        ):
            choices = operation.choices[next_choice].copy()
            next_choice += 1
        for choice in choices:  # pragma: no branch
            # A field has one choice or more.
            var tree = find_best_combination(
                space,
                graph,
                ResolvedOperation(
                    operation.operation_kind,
                    [choice.copy()],
                    List[Int](),
                    List[List[List[List[OperationPath]]]](),
                ),
            )
            field_options.append(_field_plan(space, graph, tree))
        var field_totals = List[_FieldPlan]()
        var field_previous = List[Int]()
        for option in field_options:  # pragma: no branch
            # A field has one choice or more.
            if index == 0:
                field_totals.append(option)
                continue
            var picked = NONE
            var best = option
            for before in range(len(options)):  # pragma: no branch
                # The field before has one choice or more.
                var shared = Int(options[before].shares_request(option))
                var total = _FieldPlan(
                    totals[before].waves + option.waves - shared,
                    totals[before].fetches + option.fetches - shared,
                    totals[before].cost + option.cost,
                    NONE,
                )
                if picked == NONE or total.is_less(best):
                    picked = before
                    best = total
            field_totals.append(best)
            field_previous.append(picked)
        options = field_options^
        totals = field_totals^
        previous.append(field_previous^)
    # Walk back from the cheapest option of the last field.
    var picked = 0
    for option in range(1, len(totals)):
        if totals[option].is_less(totals[picked]):
            picked = option
    next_choice = len(operation.choice_fields) - 1
    for index in reversed(range(len(previous))):  # pragma: no branch
        # There is a root field.
        if next_choice >= 0 and operation.choice_fields[next_choice] == index:
            operation.root_field_groups[index] = operation.choices[next_choice][
                picked
            ].copy()
            next_choice -= 1
        if index > 0:
            picked = previous[index][picked]
