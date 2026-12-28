# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The representations of an entity fetch, grouped by context values.

Port of Hive Router `0.6.2` `src/executor/execution/context.rs`.

A fetch without `@fromContext` arguments sends each entity once. A fetch
with contextual arguments reads their values from the ancestors of each
entity. Entities with the same values form one group, and each group has its
own list of representations. `ContextAliasTemplate` can send several groups
in one request; `unalias_response` then gives the response the shape of the
original operation again.

**Differences from upstream.** Upstream keeps a hash for each entity and
looks up its index in a map of the group. This port keeps the group and the
index in the group, so the merge does no lookup.
"""

from gql_json.value import NO_NODE, JsonDocument, JsonKind
from gql_router.ast import NONE
from gql_router.context_template import ContextAliasTemplate, FetchContext
from gql_router.entity_keys import KeysByType
from gql_router.exec_requires import project_requires, requires_hash
from gql_router.exec_rewrites import apply_rewrite
from gql_router.exec_subgraph_response import SubgraphResponse
from gql_router.exec_traverse import (
    TraverseTargets,
    satisfies_any,
    traverse,
)
from gql_router.exec_value import (
    append_child,
    append_span,
    copy_value,
    object_get,
    take_member,
    typename_node,
    write_value,
)
from gql_router.fetch_step import FetchRewrite
from gql_router.graphql_error import ErrorSegmentKind
from gql_router.plan_nodes import FlattenNodePath
from gql_router.schema_metadata import PossibleTypes, SchemaMetadata
from gql_router.store import Store

comptime _LINEAR = 16
"""Up to this many representations, a hash is found by a scan; above it,
by a dictionary."""


struct Representations(Copyable, Movable):
    """The representations of one `_entities` list while it is built."""

    var buffer: List[UInt8]
    """The JSON array."""
    var hashes: List[UInt64]
    """The hash of each representation, by its entity index."""
    var index: Optional[Dict[UInt64, Int]]
    """The entity index of each hash, once there are more than `_LINEAR`."""
    var count: Int
    """How many representations the array has."""

    def __init__(out self):
        """Start an empty array."""
        # Room for a few representations, so that a small array does not grow.
        self.buffer = List[UInt8](capacity=256)
        self.buffer.append(UInt8(ord("[")))
        self.hashes = List[UInt64]()
        self.index = None
        self.count = 0

    def find(self, hash: UInt64) -> Int:
        """Return the entity index of a hash, or -1.

        Args:
            hash: The hash of a representation.

        Returns:
            The entity index, or -1.
        """
        if self.index:
            return self.index.value().get(hash).or_else(-1)
        var at = 0
        while at < len(self.hashes):
            if self.hashes[at] == hash:
                return at
            at += 1
        return -1

    def add(mut self, hash: UInt64):
        """Give the next entity index to a hash.

        Args:
            hash: The hash of a representation that the array has now.
        """
        self.hashes.append(hash)
        self.count += 1
        if self.index:
            self.index.value()[hash] = self.count - 1
        elif self.count > _LINEAR:
            var index = Dict[UInt64, Int]()
            var at = 0
            while at < self.count:
                index[self.hashes[at]] = at
                at += 1
            self.index = index^

    def array(self) -> List[UInt8]:
        """Return a copy of the finished JSON array.

        Returns:
            The array, with its end bracket.
        """
        var out = self.buffer.copy()
        out.append(UInt8(ord("]")))
        return out^

    def take(deinit self) -> List[UInt8]:
        """Return the finished JSON array.

        Returns:
            The array, with its end bracket.
        """
        var out = self.buffer^
        out.append(UInt8(ord("]")))
        return out^


def _project_entity(
    store: Store,
    metadata: SchemaMetadata,
    keys: KeysByType,
    has_keys: Bool,
    requires: Int,
    rewrites: List[FetchRewrite],
    mut arena: JsonDocument,
    node: Int,
    mut reps: Representations,
) -> Bool:
    """Write one representation. Return False when the entity has no
    complete key."""
    var entity = node
    if len(rewrites) > 0:
        entity = copy_value(arena, node)
        var at = 0
        while at < len(rewrites):
            apply_rewrite(
                store, metadata.possible_types, rewrites[at], arena, entity
            )
            at += 1
    return project_requires(
        store,
        metadata.possible_types,
        requires,
        arena,
        entity,
        reps.buffer,
        reps.count == 0,
        "",
        False,
        False,
        keys,
        has_keys,
    )


def collect_representations(
    store: Store,
    metadata: SchemaMetadata,
    keys: KeysByType,
    has_keys: Bool,
    requires: Int,
    rewrites: List[FetchRewrite],
    mut arena: JsonDocument,
    data: Int,
    path: FlattenNodePath,
    mut reps: Representations,
    mut entities: List[Int],
) -> List[Int]:
    """Write the representation of each entity at a path, once per hash,
    as upstream does in `prepare_job_future`. Returns the values at the
    path, which the merge uses again.

    Args:
        store: The store.
        metadata: The schema metadata.
        keys: The entity keys of the subgraph.
        has_keys: Whether the keys are known.
        requires: The representations selection.
        rewrites: The input rewrites.
        arena: The response arena.
        data: The data object.
        path: The path of the objects.
        reps: Where the representations go.
        entities: Where the entity index of each value goes, or -1.

    Returns:
        The values at the path.
    """
    var targets = TraverseTargets(False)
    traverse(arena, data, path, store, metadata.possible_types, targets)
    for node in targets.nodes:
        if arena.kind(node) == JsonKind.NULL:
            entities.append(-1)
            continue
        var hash = requires_hash(
            store, metadata.possible_types, requires, arena, node
        )
        var found = reps.find(hash)
        if found >= 0:
            entities.append(found)
            continue
        if not _project_entity(
            store,
            metadata,
            keys,
            has_keys,
            requires,
            rewrites,
            arena,
            node,
            reps,
        ):
            entities.append(-1)
            continue
        entities.append(reps.count)
        reps.add(hash)
    return targets^.take_nodes()


# --- contexts -------------------------------------------------------------


def _select_value(
    store: Store,
    possible_types: PossibleTypes,
    arena: JsonDocument,
    node: Int,
    rewrite: FetchRewrite,
    at: Int,
    mut out: List[UInt8],
) -> Bool:
    """Write the value that a context rewrite selects, as upstream
    `select_value`. Return False when the path does not match."""
    var kind = arena.kind(node)
    if at == len(rewrite.path) or kind == JsonKind.NULL:
        write_value(arena, node, out)
        return True
    if kind == JsonKind.ARRAY:
        out.append(UInt8(ord("[")))
        var item = arena.first(node)
        var is_first = True
        while item != NO_NODE:
            if not is_first:
                out.append(UInt8(ord(",")))
            is_first = False
            if not _select_value(
                store, possible_types, arena, item, rewrite, at, out
            ):
                append_span(out, "null".as_bytes())
            item = arena.next(item)
        out.append(UInt8(ord("]")))
        return True
    if kind != JsonKind.OBJECT:
        return False
    ref segment = rewrite.path[at]
    var next = node
    if segment.is_key:
        next = object_get(arena, node, store.name(segment.key))
        if next == NO_NODE:
            return False
    else:
        var type_node = typename_node(arena, node)
        if type_node == NO_NODE or not satisfies_any(
            store, possible_types, arena, type_node, segment.types
        ):
            return False
    var start = len(out)
    if _select_value(store, possible_types, arena, next, rewrite, at + 1, out):
        return True
    out.shrink(start)
    return False


struct ContextGroups(Copyable, Movable):
    """The groups of context values of one entity fetch, as upstream
    `ContextGroups`."""

    var context: FetchContext
    """The variables and the rewrites."""
    var parent_depths: List[Int]
    """For each rewrite, how many objects up it starts."""
    var values: List[List[List[UInt8]]]
    """For each group, the JSON text of each variable."""
    var representations: List[Representations]
    """For each group, its representations."""
    var by_values: Dict[String, Int]
    """The group of each tuple of values."""
    var last_ancestors: List[Int]
    """The ancestors that the previous entity read from, by rewrite."""
    var last_group: Int
    """The group of the previous entity, or -1."""

    def __init__(out self, context: FetchContext):
        """Start with no group.

        Args:
            context: The context part of the fetch.
        """
        self.context = context.copy()
        self.parent_depths = List[Int]()
        self.values = List[List[List[UInt8]]]()
        self.representations = List[Representations]()
        self.by_values = Dict[String, Int]()
        self.last_ancestors = List[Int]()
        self.last_group = -1
        for rewrite in context.rewrites:
            var depth = 0
            while depth < len(rewrite.path) and rewrite.path[depth].is_parent():
                depth += 1
            self.parent_depths.append(depth)
            self.last_ancestors.append(NO_NODE)

    def resolve(
        mut self,
        store: Store,
        possible_types: PossibleTypes,
        arena: JsonDocument,
        entity: Int,
        objects: List[Int],
    ) -> Int:
        """Return the group of an entity, as upstream `resolve`.

        Args:
            store: The store.
            possible_types: The possible types of each abstract type.
            arena: The response arena.
            entity: The entity.
            objects: The objects above the entity, the nearest one last.

        Returns:
            The index of the group.
        """
        # The same ancestors give the same values.
        var same = self.last_group >= 0
        for index in range(len(self.parent_depths)):
            var depth = self.parent_depths[index]
            var ancestor = entity
            if depth > 0:
                ancestor = (
                    objects[len(objects) - depth] if depth
                    <= len(objects) else NO_NODE
                )
            if ancestor != self.last_ancestors[index]:
                same = False
                self.last_ancestors[index] = ancestor
        if same:
            return self.last_group
        var values = List[List[UInt8]]()
        var key = List[UInt8]()
        for variable in self.context.variables:
            var value = List[UInt8]()
            var found = False
            for index in range(len(self.parent_depths)):
                ref rewrite = self.context.rewrites[index]
                if (
                    rewrite.value != variable
                    or self.last_ancestors[index] == NO_NODE
                ):
                    continue
                if _select_value(
                    store,
                    possible_types,
                    arena,
                    self.last_ancestors[index],
                    rewrite,
                    self.parent_depths[index],
                    value,
                ):
                    found = True
                    break
            if not found:
                # The subgraph checks whether the argument can be null.
                append_span(value, "null".as_bytes())
            append_span(key, Span(value))
            key.append(UInt8(ord("\n")))
            values.append(value^)
        var text = String(from_utf8_lossy=Span(key))
        var group = self.by_values.get(text).or_else(-1)
        if group < 0:
            group = len(self.values)
            self.by_values[text^] = group
            self.values.append(values^)
            self.representations.append(Representations())
        self.last_group = group
        return group


struct ContextEntities(Copyable, Movable):
    """The entities of one alias of a contextual fetch."""

    var groups: ContextGroups
    """The groups."""
    var path_groups: List[List[Int]]
    """For each path, the group of each value, or -1."""
    var path_entities: List[List[Int]]
    """For each path, the index of each value in its group, or -1."""
    var path_targets: List[List[Int]]
    """For each path, the values."""

    def __init__(out self, context: FetchContext):
        """Start with no path.

        Args:
            context: The context part of the fetch.
        """
        self.groups = ContextGroups(context)
        self.path_groups = List[List[Int]]()
        self.path_entities = List[List[Int]]()
        self.path_targets = List[List[Int]]()

    def collect(
        mut self,
        store: Store,
        metadata: SchemaMetadata,
        keys: KeysByType,
        has_keys: Bool,
        requires: Int,
        rewrites: List[FetchRewrite],
        mut arena: JsonDocument,
        data: Int,
        path: FlattenNodePath,
    ):
        """Add the entities at a path, as upstream
        `collect_context_entities`.

        Args:
            store: The store.
            metadata: The schema metadata.
            keys: The entity keys of the subgraph.
            has_keys: Whether the keys are known.
            requires: The representations selection.
            rewrites: The input rewrites.
            arena: The response arena.
            data: The data object.
            path: The path of the objects.
        """
        var targets = TraverseTargets(False)
        targets.collect_objects = True
        traverse(arena, data, path, store, metadata.possible_types, targets)
        var groups = List[Int]()
        var entities = List[Int]()
        for index in range(len(targets.nodes)):
            var node = targets.nodes[index]
            var group = -1
            var entity = -1
            if arena.kind(node) != JsonKind.NULL:
                group = self.groups.resolve(
                    store,
                    metadata.possible_types,
                    arena,
                    node,
                    targets.objects[index],
                )
                var hash = requires_hash(
                    store, metadata.possible_types, requires, arena, node
                )
                ref reps = self.groups.representations[group]
                entity = reps.find(hash)
                if entity < 0 and _project_entity(
                    store,
                    metadata,
                    keys,
                    has_keys,
                    requires,
                    rewrites,
                    arena,
                    node,
                    reps,
                ):
                    entity = reps.count
                    reps.add(hash)
            groups.append(group)
            entities.append(entity)
        self.path_groups.append(groups^)
        self.path_entities.append(entities^)
        self.path_targets.append(targets^.take_nodes())

    def count(self, group: Int) -> Int:
        """Return the number of representations of a group.

        Args:
            group: The group, which can be more than the last one.

        Returns:
            The number.
        """
        if group >= len(self.groups.values):
            return 0
        return self.groups.representations[group].count

    def chunk_entities(self, path: Int, waves: List[Int]) -> List[Int]:
        """Return the entity index of each value of a path in a request that
        carries some groups.

        Args:
            path: The index of the path.
            waves: The groups of the request.

        Returns:
            For each value, its index in the entities of the request, or -1.
        """
        var offsets = List[Int](length=len(self.groups.values), fill=-1)
        var offset = 0
        for wave in waves:  # pragma: no branch
            # A request has at least one group.
            if wave < len(offsets):
                offsets[wave] = offset
                offset += self.count(wave)
        var out = List[Int]()
        for index in range(len(self.path_groups[path])):
            var group = self.path_groups[path][index]
            var entity = self.path_entities[path][index]
            if entity < 0 or offsets[group] < 0:
                out.append(-1)
            else:
                out.append(offsets[group] + entity)
        return out^


def unalias_response(
    mut arena: JsonDocument,
    mut response: SubgraphResponse,
    template: ContextAliasTemplate,
    counts: List[List[Int]],
):
    """Give the response of a request with several groups the shape of the
    original operation, as upstream `unalias_response`.

    The entities of the groups form one list for each original field. An
    absent entity is null, and an extra one goes away. The error paths point
    into the joined lists.

    Args:
        arena: The response arena.
        response: The response.
        template: The template that wrote the request.
        counts: For each field of the template, the number of
            representations of each group.
    """
    if (
        response.data != NO_NODE
        and arena.kind(response.data) == JsonKind.OBJECT
    ):
        for field in range(len(template.response_keys)):  # pragma: no branch
            # An entity call has at least one `_entities` field.
            ref key = template.response_keys[field]
            var joined = arena.add_array()
            for group in range(len(counts[field])):  # pragma: no branch
                # The request has several groups.
                var member = take_member(
                    arena, response.data, key + "_" + String(group)
                )
                var item = NO_NODE
                if member != NO_NODE and arena.kind(member) == JsonKind.ARRAY:
                    item = arena.first(member)
                for _ in range(counts[field][group]):
                    var entity = item
                    if item == NO_NODE:
                        entity = arena.add_null()
                    else:
                        item = arena.next(item)
                    append_child(arena, joined, entity)
            arena.add_member(response.data, key, joined)
    for ref error in response.errors:
        ref segments = error.path.segments
        if len(segments) == 0 or segments[0].kind != ErrorSegmentKind.FIELD:
            continue
        var found = template.response_key(segments[0].field)
        if found[0] == NONE or found[1] >= len(counts[found[0]]):
            continue
        ref own = counts[found[0]]
        if len(segments) > 1 and segments[1].kind == ErrorSegmentKind.INDEX:
            if segments[1].index >= own[found[1]]:
                error.path.segments.clear()
                error.has_path = False
                continue
            for group in range(found[1]):
                segments[1].index += own[group]
        segments[0].field = template.response_keys[found[0]].copy()
