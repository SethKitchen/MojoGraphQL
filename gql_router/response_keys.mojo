# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Response keys for the fields the planner adds on its own.

Port of Hive Router `0.6.2`
`query_planner/planner/fetch/response_keys.rs`.

A key belongs to a place in the response, not to a fetch or a fragment.
A place is the response keys from the root, without lists, type
conditions or conditions. A planner field gets its key once, for the
whole operation, from everything the client and other planner fields use
at that place. The client's fields keep their keys.

A place is a list of key symbols. A signature is a field name and its
interned argument map, so two equal signatures have equal ids.
"""

from gql_router.ast import NONE, ItemKind
from gql_router.merge_path import MergePath, SegmentKind
from gql_router.store import Store


@fieldwise_init
struct Signature(Equatable, ImplicitlyCopyable, Movable):
    """A field name and its arguments, as upstream `Signature`."""

    var name: Int
    """The field name, as a symbol."""
    var args: Int
    """The interned argument map, or `NONE`."""


@fieldwise_init
struct _Place(Copyable, Movable):
    """The keys at one place, as upstream `Place`."""

    var occupant_keys: List[Int]
    """Each key something writes here, as a symbol."""
    var occupants: List[List[Signature]]
    """Who writes each key in `occupant_keys`."""
    var picked_signatures: List[Signature]
    """The planner fields that got a key so far."""
    var picked_keys: List[Int]
    """The key each of `picked_signatures` got."""
    var children: Dict[Int, Int]
    """The place under each key."""

    @staticmethod
    def empty() -> _Place:
        """Return a place that nothing writes to."""
        return _Place(
            List[Int](),
            List[List[Signature]](),
            List[Signature](),
            List[Int](),
            Dict[Int, Int](),
        )

    def occupant_index(self, key: Int) -> Int:
        """Return the position of a key in `occupant_keys`."""
        for index in range(len(self.occupant_keys)):
            if self.occupant_keys[index] == key:
                return index
        return NONE

    def occupy(mut self, key: Int, signature: Signature):
        """Record one more writer of a key."""
        var index = self.occupant_index(key)
        if index == NONE:
            self.occupant_keys.append(key)
            self.occupants.append([signature])
        else:
            self.occupants[index].append(signature)


struct ResponseKeys(Copyable, Movable):
    """The keys of the planner's own fields, as upstream `ResponseKeys`."""

    var places: List[_Place]
    """Every place seen so far, the root first. A place knows its children, so
    a lookup copies nothing."""

    def __init__(out self):
        """Start with the root only."""
        self.places = [_Place.empty()]

    @staticmethod
    def from_operation(store: Store, selection_set: Int) -> ResponseKeys:
        """Return the keys the client's operation uses.

        Args:
            store: The store with the selections.
            selection_set: The root selection set of the operation.

        Returns:
            The response keys.
        """
        var keys = ResponseKeys()
        keys._take_client_keys(store, 0, selection_set)
        return keys^

    def _child(mut self, place: Int, key: Int) -> Int:
        """Return the place under a key, and add it when it is new."""
        var found = self.places[place].children.get(key)
        if found:
            return found.value()
        self.places.append(_Place.empty())
        var index = len(self.places) - 1
        self.places[place].children[key] = index
        return index

    def _place_of(mut self, path: MergePath) -> Int:
        """Return the place a path points at, by its response keys, as
        upstream `place_of`."""
        var place = 0
        for segment in path.segments:
            if segment.kind == SegmentKind.FIELD:
                place = self._child(place, segment.response_key())
        return place

    def _take_client_keys(
        mut self, store: Store, place: Int, selection_set: Int
    ):
        """Record each client field at its place, recursively."""
        var child = store.items[selection_set].first
        while child != NONE:
            var item = store.items[child]
            if item.kind == ItemKind.FIELD:
                var key = store.response_key(child)
                self.places[place].occupy(key, Signature(item.name, item.args))
                # A leaf needs no place under it.
                if item.first != NONE:
                    self._take_client_keys(
                        store, self._child(place, key), child
                    )
            elif item.kind == ItemKind.FRAGMENT:
                self._take_client_keys(store, place, child)
            child = item.next

    def wire_key(
        mut self, mut store: Store, path: MergePath, field: Int
    ) -> Int:
        """Return the key a field goes under at a place, as upstream
        `wire_key`.

        Args:
            store: The store with the selections.
            path: The response path of the place.
            field: The field item.

        Returns:
            The field's own name, unless something else writes that key
            there; then the first `_internal_qp_alias_N` nobody uses there.
        """
        return self.wire_key_of(
            store, path, store.items[field].name, store.items[field].args
        )

    def wire_key_of(
        mut self, mut store: Store, path: MergePath, name: Int, args: Int
    ) -> Int:
        """Return the key of a field given by name and arguments, as
        upstream `wire_key` of a field with no selections.

        Args:
            store: The store with the names.
            path: The response path of the place.
            name: The field name, as a symbol.
            args: The interned argument map, or `NONE`.

        Returns:
            The key, as a symbol.
        """
        return self._wire_key(store, self._place_of(path), name, args)

    def _wire_key(
        mut self, mut store: Store, index: Int, name: Int, args: Int
    ) -> Int:
        """Return the key of a field at a place, as upstream `wire_key_at`."""
        if name == store.sym("__typename"):
            return name
        var signature = Signature(name, args)
        ref found = self.places[index]
        for at in range(len(found.picked_signatures)):
            if found.picked_signatures[at] == signature:
                return found.picked_keys[at]
        var name_is_free = True
        var occupant = found.occupant_index(name)
        if occupant != NONE:
            # An occupant has at least one writer.
            ref writers = found.occupants[occupant]
            var writer = 0
            while writer < len(writers):
                if writers[writer] != signature:
                    name_is_free = False
                    break
                writer += 1
        var key = name
        if not name_is_free:
            var counter = 0
            while True:
                var alias = store.sym("_internal_qp_alias_" + String(counter))
                if self.places[index].occupant_index(alias) == NONE:
                    key = alias
                    break
                counter += 1
        self.places[index].occupy(key, signature)
        self.places[index].picked_signatures.append(signature)
        self.places[index].picked_keys.append(key)
        return key

    def output(
        mut self, mut store: Store, path: MergePath, selection_set: Int
    ) -> Int:
        """Return a set the way a fetch writes it at a place:
        `_internal_qp_alias_0: price`, as upstream `output`.

        Args:
            store: The store with the selections.
            path: The response path of the place.
            selection_set: The set.

        Returns:
            A new `ROOT` set.
        """
        return self._map(store, self._place_of(path), selection_set, False)

    def input(
        mut self, mut store: Store, path: MergePath, selection_set: Int
    ) -> Int:
        """Return a set the way a representation reads it at a place:
        `price: _internal_qp_alias_0`, as upstream `input`.

        Args:
            store: The store with the selections.
            path: The response path of the place.
            selection_set: The set.

        Returns:
            A new `ROOT` set.
        """
        return self._map(store, self._place_of(path), selection_set, True)

    def _map(
        mut self,
        mut store: Store,
        place: Int,
        selection_set: Int,
        is_input: Bool,
    ) -> Int:
        """Copy a set with each field under its key, as upstream `map`."""
        var out = store.new_set()
        for child in store.children(selection_set):
            var item = store.items[child]
            if item.kind == ItemKind.FIELD:
                var key = self._wire_key(store, place, item.name, item.args)
                var mapped = NONE
                if item.first != NONE:
                    mapped = self._map(
                        store, self._child(place, key), child, is_input
                    )
                var copy = store.add_item(
                    item.kind,
                    item.name,
                    item.alias,
                    item.args,
                    item.skip,
                    item.include,
                    item.omit,
                )
                store.items[copy].directives = item.directives
                if mapped != NONE:
                    store.set_children(copy, store.children(mapped))
                if key != item.name:
                    if is_input:
                        store.items[copy].alias = item.name
                        store.items[copy].name = key
                    else:
                        store.items[copy].alias = key
                store.append(out, copy)
            elif item.kind == ItemKind.FRAGMENT:
                var mapped = self._map(store, place, child, is_input)
                var copy = store.add_item(
                    item.kind,
                    item.name,
                    item.alias,
                    item.args,
                    item.skip,
                    item.include,
                    item.omit,
                )
                store.items[copy].directives = item.directives
                store.items[copy].defer = item.defer
                store.set_children(copy, store.children(mapped))
                store.append(out, copy)
            else:
                store.append(out, store.copy_item(child))
        return out
