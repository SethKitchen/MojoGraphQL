# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Selection set algorithms: print, compare, merge and find by path.

Port of Hive Router `0.6.2` `query_planner/ast/`:
`selection_set.rs`, `selection_item.rs`, `semantic_eq.rs` and the
pretty printer of `utils/pretty_display.rs`.

Every function takes the `Store` and the index of a set: a field, an
inline fragment or a `ROOT` item. Upstream has three equalities, and so
does this port: `items_equal` is `SelectionItem` `PartialEq` (everything,
in order), `fields_equal` is `FieldSelection` `PartialEq`
(name, alias and arguments), and `semantic_eq` compares
everything, in any order.
"""

from gql_router.ast import NONE, Cond, ItemKind
from gql_router.merge_path import MergePath, Segment, SegmentKind
from gql_router.store import Store


def is_field(store: Store, item: Int) -> Bool:
    """Return True if an item is a field.

    Args:
        store: The store.
        item: The item.

    Returns:
        Whether it is a field.
    """
    return store.items[item].kind == ItemKind.FIELD


# --- printing ---------------------------------------------------------------


def set_text(store: Store, set: Int) -> String:
    """Return a selection set as upstream `Display`: `{a b{c}}`.

    Args:
        store: The store.
        set: The set.

    Returns:
        The text; empty for an empty set.
    """
    var out = String()
    write_set(store, out, set)
    return out^


def write_set(store: Store, mut out: String, set: Int):
    """Write a selection set as upstream `Display`.

    Args:
        store: The store.
        out: The destination.
        set: The set.
    """
    var child = store.items[set].first
    if child == NONE:
        return
    out += "{"
    while child != NONE:
        if child != store.items[set].first:
            out += " "
        write_item(store, out, child)
        child = store.items[child].next
    out += "}"


def write_item(store: Store, mut out: String, item: Int):
    """Write one selection item as upstream `Display`.

    Args:
        store: The store.
        out: The destination.
        item: The item.
    """
    var found = store.items[item]
    if found.kind == ItemKind.SPREAD:
        out += "..."
        out += store.name(found.name)
        return
    if found.kind == ItemKind.FRAGMENT:
        out += "...on "
        out += store.name(found.name)
    else:
        if found.alias != NONE:
            out += store.name(found.alias)
            out += ": "
        out += store.name(found.name)
        if found.args != NONE:
            out += "("
            out += store.args[found.args].text
            out += ")"
    if found.skip != NONE:
        out += " @skip(if: $"
        out += store.name(found.skip)
        out += ")"
    if found.include != NONE:
        out += " @include(if: $"
        out += store.name(found.include)
        out += ")"
    write_set(store, out, item)


def write_indent(mut out: String, depth: Int):
    """Write the indentation of a depth: two spaces per level.

    Args:
        out: The destination.
        depth: The depth.
    """
    for _ in range(depth):
        out += "  "


def pretty_set(store: Store, mut out: String, set: Int, depth: Int):
    """Write a selection set as upstream `PrettyDisplay`, one item a line.

    Args:
        store: The store.
        out: The destination.
        set: The set.
        depth: The indentation depth of the items.
    """
    var child = store.items[set].first
    while child != NONE:
        pretty_item(store, out, child, depth)
        child = store.items[child].next


def pretty_item(store: Store, mut out: String, item: Int, depth: Int):
    """Write one item as upstream `PrettyDisplay`.

    Args:
        store: The store.
        out: The destination.
        item: The item.
        depth: The indentation depth.
    """
    var found = store.items[item]
    write_indent(out, depth)
    if found.kind == ItemKind.SPREAD:
        out += "..."
        out += store.name(found.name)
        out += "\n"
        return
    if found.kind == ItemKind.FRAGMENT:
        out += "... on "
        out += store.name(found.name)
        out += " "
        if found.skip != NONE:
            out += "@skip(if: $"
            out += store.name(found.skip)
            out += ") "
        if found.include != NONE:
            out += "@include(if: $"
            out += store.name(found.include)
            out += ") "
        out += "{\n"
        pretty_set(store, out, item, depth + 1)
        write_indent(out, depth)
        out += "}\n"
        return
    if found.alias != NONE:
        out += store.name(found.alias)
        out += ": "
    out += store.name(found.name)
    if found.args != NONE:
        out += "("
        out += store.args[found.args].text
        out += ")"
    if found.skip != NONE:
        out += " @skip(if: $"
        out += store.name(found.skip)
        out += ")"
    if found.include != NONE:
        out += " @include(if: $"
        out += store.name(found.include)
        out += ")"
    if found.first == NONE:
        out += "\n"
        return
    out += " {\n"
    pretty_set(store, out, item, depth + 1)
    write_indent(out, depth)
    out += "}\n"


# --- measures ---------------------------------------------------------------


def set_cost(store: Store, set: Int) -> Int:
    """Return upstream `SelectionSet::cost`: one, plus each item's cost.

    Args:
        store: The store.
        set: The set.

    Returns:
        The cost.
    """
    var cost = 1
    var child = store.items[set].first
    while child != NONE:
        cost += item_cost(store, child)
        child = store.items[child].next
    return cost


def item_cost(store: Store, item: Int) -> Int:
    """Return upstream `SelectionItem::cost`: one, plus each child's cost.

    Args:
        store: The store.
        item: The item.

    Returns:
        The cost.
    """
    # Each item below counts one, so the cost is the size of the subtree.
    var cost = 0
    var stack: List[Int] = [item]
    while len(stack) > 0:
        cost += 1
        var child = store.items[stack.pop()].first
        while child != NONE:
            stack.append(child)
            child = store.items[child].next
    return cost


def _insert_sorted(store: Store, mut out: List[Int], name: Int):
    """Insert a symbol into a list sorted by name, once."""
    for known in out:
        if known == name:
            return
    var at = len(out)
    while at > 0 and store.less(name, out[at - 1]):
        at -= 1
    out.insert(at, name)


def variable_usages(store: Store, set: Int, mut out: List[Int]):
    """Add the variables a selection set uses, as a sorted set of symbols.

    Args:
        store: The store.
        set: The set.
        out: The variables found so far, sorted by name.
    """
    var stack: List[Int] = [set]
    while len(stack) > 0:
        var child = store.items[stack.pop()].first
        while child != NONE:
            var found = store.items[child]
            if found.args != NONE:
                for variable in store.args[found.args].variables:
                    _insert_sorted(store, out, variable)
            if found.include != NONE:
                _insert_sorted(store, out, found.include)
            if found.skip != NONE:
                _insert_sorted(store, out, found.skip)
            stack.append(child)
            child = found.next


# --- equality ---------------------------------------------------------------


def fields_equal(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `FieldSelection` `PartialEq`: name, alias, arguments.

    Args:
        store: The store.
        a: A field.
        b: Another field.

    Returns:
        Whether the two fields are equal.
    """
    var x = store.items[a]
    var y = store.items[b]
    return x.name == y.name and x.alias == y.alias and x.args == y.args


def items_equal(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `SelectionItem` `PartialEq`.

    A field compares its name, alias, arguments, conditions and nested
    selections. An inline fragment compares its type condition, conditions
    and nested selections. A spread compares its name.

    Args:
        store: The store.
        a: An item.
        b: Another item.

    Returns:
        Whether the two items are equal.
    """
    var x = store.items[a]
    var y = store.items[b]
    if (
        x.kind != y.kind
        or x.name != y.name
        or x.alias != y.alias
        or x.args != y.args
        or x.skip != y.skip
        or x.include != y.include
    ):
        return False
    return sets_equal(store, a, b)


def sets_equal(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `SelectionSet` `PartialEq`: items equal in order.

    Args:
        store: The store.
        a: A set.
        b: Another set.

    Returns:
        Whether the two sets are equal.
    """
    var x = store.items[a].first
    var y = store.items[b].first
    while x != NONE and y != NONE:
        if not items_equal(store, x, y):
            return False
        x = store.items[x].next
        y = store.items[y].next
    return x == NONE and y == NONE


def semantic_eq(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `SemanticEq` of two sets: equal in any order.

    Args:
        store: The store.
        a: A set.
        b: Another set.

    Returns:
        Whether each item of one set matches its own item of the other.
    """
    var left = store.children(a)
    var right = store.children(b)
    if len(left) != len(right):
        return False
    var matched = List[Bool](length=len(right), fill=False)
    for item in left:
        var found = False
        var index = 0
        while index < len(right):
            if not matched[index] and _item_semantic_eq(
                store, item, right[index]
            ):
                matched[index] = True
                found = True
                break
            index += 1
        if not found:
            return False
    return True


def _item_semantic_eq(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `SemanticEq` of two items."""
    var x = store.items[a]
    var y = store.items[b]
    if x.kind != y.kind or x.name != y.name:
        return False
    if x.kind == ItemKind.SPREAD:
        return True
    if x.skip != y.skip or x.include != y.include:
        return False
    if x.kind == ItemKind.FIELD and (
        x.alias != y.alias or x.args != y.args or x.omit != y.omit
    ):
        return False
    return semantic_eq(store, a, b)


def items_are_subset_of(store: Store, source: Int, target: Int) -> Bool:
    """Return upstream `selection_items_are_subset_of`.

    Every item of `target` must have an item of `source` that gives the
    same value: the same field, arguments and conditions, and the same
    nested selections or more.

    Args:
        store: The store.
        source: The set that has the values.
        target: The set that asks for them.

    Returns:
        Whether `source` covers `target`.
    """
    var wanted = store.items[target].first
    while wanted != NONE:
        var covered = False
        var have = store.items[source].first
        while have != NONE:
            if _item_is_subset_of(store, have, wanted):
                covered = True
                break
            have = store.items[have].next
        if not covered:
            return False
        wanted = store.items[wanted].next
    return True


def _item_is_subset_of(store: Store, source: Int, target: Int) -> Bool:
    """Return upstream `selection_item_is_subset_of`."""
    var x = store.items[source]
    var y = store.items[target]
    if x.kind != y.kind or x.kind == ItemKind.SPREAD:
        return False
    if x.skip != y.skip or x.include != y.include:
        return False
    if x.kind == ItemKind.FIELD:
        if not fields_equal(store, source, target):
            return False
        if (x.first == NONE) != (y.first == NONE):
            return False
    elif x.name != y.name:
        return False
    return items_are_subset_of(store, source, target)


# --- merging and paths ------------------------------------------------------


def merge_selection_set(
    mut store: Store, target: Int, source: Int, as_first: Bool
) raises:
    """Merge a copy of `source` into `target`, as upstream
    `merge_selection_set`.

    Args:
        store: The store.
        target: The set that receives the items.
        source: The set to merge.
        as_first: Put the new items before the existing ones.

    Raises:
        Error: When a field of `source` would share a response key with a
            different field or other arguments in `target`: upstream
            `ResponseKeyConflict`.
    """
    # The new items, linked, and not yet in `target`: a later item of `source`
    # must not match an earlier one.
    var new_first = NONE
    var new_last = NONE
    var item = store.items[source].first
    while item != NONE:
        var found = False
        var source_item = store.items[item]
        var existing = store.items[target].first
        while existing != NONE:
            var target_item = store.items[existing]
            if (
                source_item.kind == ItemKind.FIELD
                and target_item.kind == ItemKind.FIELD
            ):
                if store.response_key(item) == store.response_key(
                    existing
                ) and (
                    source_item.name != target_item.name
                    or source_item.args != target_item.args
                ):
                    raise Error(
                        "Response key '"
                        + store.name(store.response_key(item))
                        + "' would hold two different fields"
                    )
                if (
                    fields_equal(store, item, existing)
                    and source_item.skip == target_item.skip
                    and source_item.include == target_item.include
                ):
                    found = True
                    if target_item.name == store.find_sym("__typename"):
                        store.items[existing].omit = (
                            target_item.omit and source_item.omit
                        )
                    merge_selection_set(store, existing, item, as_first)
                    break
            elif (
                source_item.kind == ItemKind.FRAGMENT
                and target_item.kind == ItemKind.FRAGMENT
                and source_item.name == target_item.name
                and source_item.skip == target_item.skip
                and source_item.include == target_item.include
            ):
                found = True
                merge_selection_set(store, existing, item, as_first)
                break
            existing = store.items[existing].next
        if not found:
            var copy = store.copy_item(item)
            if new_first == NONE:
                new_first = copy
            else:
                store.items[new_last].next = copy
            new_last = copy
        item = store.items[item].next
    if new_first == NONE:
        return
    if as_first:
        store.items[new_last].next = store.items[target].first
        store.items[target].first = new_first
        if store.items[target].last == NONE:
            store.items[target].last = new_last
    else:
        store.append(target, new_first)
        store.items[target].last = new_last


def segment_selects(store: Store, segment: Segment, item: Int) -> Bool:
    """Return True if a path step points at an item, as upstream
    `segment_selects`.

    Args:
        store: The store.
        segment: The step.
        item: The item.

    Returns:
        Whether the step selects the item.
    """
    var found = store.items[item]
    if segment.kind == SegmentKind.TYPE_CONDITION:
        if found.kind != ItemKind.FRAGMENT:
            return False
        ref names = store.type_sets[segment.types]
        var index = 0
        while index < len(names) and names[index] != found.name:
            index += 1
        return index < len(names) and segment.cond == Cond(
            found.skip, found.include
        )
    if segment.kind == SegmentKind.FIELD and found.kind == ItemKind.FIELD:
        return (
            store.response_key(item) == segment.response_key()
            and found.args == segment.args
            and segment.cond == Cond(found.skip, found.include)
        )
    return False


def find_by_path(store: Store, root: Int, path: MergePath) -> Int:
    """Return the set at a path, as upstream `find_selection_set_by_path`.

    List steps are skipped.

    Args:
        store: The store.
        root: The set to start from.
        path: The path.

    Returns:
        The field or fragment the path ends at, `root` for an empty path,
        or `NONE` when a step selects nothing.
    """
    return find_by_segments(store, root, path.segments, 0)


def find_by_segments(
    store: Store, set: Int, segments: List[Segment], start: Int
) -> Int:
    """Return the set at the end of a path, as upstream
    `find_selection_set_by_segments`.

    A step can select more than one item: two equal fragments stay apart when
    the fields between them must keep their order. The first item that has the
    rest of the path wins.

    Args:
        store: The store.
        set: The set to start from.
        segments: The steps of the path.
        start: The first step to take.

    Returns:
        The field or fragment the path ends at, `set` when no step is left,
        or `NONE`.
    """
    var at = start
    while at < len(segments) and segments[at].kind == SegmentKind.LIST:
        at += 1
    if at == len(segments):
        return set
    var child = store.items[set].first
    while child != NONE:
        if segment_selects(store, segments[at], child):
            var found = find_by_segments(store, child, segments, at + 1)
            if found != NONE:
                return found
        child = store.items[child].next
    return NONE


def find_each_by_segments(
    store: Store,
    set: Int,
    segments: List[Segment],
    start: Int,
    mut found: List[Int],
) -> Bool:
    """Find a set for each type of the type conditions on a path, as upstream
    `find_selection_sets_by_path_mut`.

    Args:
        store: The store.
        set: The set to start from.
        segments: The steps of the path.
        start: The first step to take.
        found: Receives the sets.

    Returns:
        False when one of the sets is not there.
    """
    var at = start
    while at < len(segments) and segments[at].kind == SegmentKind.LIST:
        at += 1
    if at == len(segments):
        found.append(set)
        return True
    var several = (
        segments[at].kind == SegmentKind.TYPE_CONDITION
        and len(store.type_sets[segments[at].types]) > 1
    )
    var before = len(found)
    var taken = List[Int]()
    var child = store.items[set].first
    while child != NONE:
        var item = child
        child = store.items[child].next
        if not segment_selects(store, segments[at], item):
            continue
        if several and store.items[item].name in taken:
            continue
        var is_found = find_each_by_segments(
            store, item, segments, at + 1, found
        )
        if several:
            if not is_found:
                return False
            taken.append(store.items[item].name)
        elif is_found:
            return True
        else:
            found.shrink(before)
    return several and len(taken) == len(store.type_sets[segments[at].types])


def path_through_condition(
    mut store: Store,
    set: Int,
    segments: List[Segment],
    start: Int,
    cond: Cond,
) -> Optional[List[Segment]]:
    """Return a path as the lookup finds it, through a fragment with a
    condition that the path does not say, as upstream
    `path_through_condition`.

    A step that runs only under `@include(if: $a)` can merge into a step that
    has the object in `... on Customer @include(if: $a)`. The object is there
    each time the first step runs.

    Args:
        store: The store; it receives the type sets of the new steps.
        set: The set to start from.
        segments: The steps of the path.
        start: The first step to take.
        cond: The condition.

    Returns:
        The rest of the path from `start` on, or none when it is not there.
    """
    if start == len(segments):
        return List[Segment]()
    var segment = segments[start]
    if segment.kind == SegmentKind.LIST:
        return _with_prefix(
            segment,
            path_through_condition(store, set, segments, start + 1, cond),
        )
    var children = store.children(set)
    for child in children:
        if segment_selects(store, segment, child):
            var found = path_through_condition(
                store, child, segments, start + 1, cond
            )
            if found:
                return _with_prefix(segment, found^)
    if segment.kind != SegmentKind.FIELD:
        return None
    for child in children:
        var item = store.items[child]
        if item.kind != ItemKind.FRAGMENT or Cond(item.skip, item.include) != (
            cond
        ):
            continue
        var found = path_through_condition(store, child, segments, start, cond)
        if found:
            return _with_prefix(
                Segment.type_condition(store.single_type_set(item.name), cond),
                found^,
            )
    return None


def _with_prefix(
    segment: Segment, var rest: Optional[List[Segment]]
) -> Optional[List[Segment]]:
    """Put a step before a path, when there is a path."""
    if rest:
        rest.value().insert(0, segment)
    return rest^


def merge_mutation_root(mut store: Store, target: Int, source: Int) raises:
    """Merge a copy of `source` into the root of a mutation, as upstream
    `merge_mutation_root`.

    The fields of a mutation run in order. So a fragment merges only into the
    item right before it, and the rest goes after. The same field with the same
    condition runs once, at its first place.

    Args:
        store: The store.
        target: The set that receives the items.
        source: The set to merge.

    Raises:
        Error: When two fields would share a response key, as in
            `merge_selection_set`.
    """
    for item in store.children(source):
        var source_item = store.items[item]
        if source_item.kind == ItemKind.FIELD:
            var single = store.new_set()
            store.append(single, store.copy_item(item))
            merge_selection_set(store, target, single, False)
            continue
        var last = store.items[target].last
        if (
            last != NONE
            and store.items[last].kind == ItemKind.FRAGMENT
            and store.items[last].name == source_item.name
            and store.items[last].skip == source_item.skip
            and store.items[last].include == source_item.include
        ):
            merge_mutation_root(store, last, item)
        else:
            store.append(target, store.copy_item(item))


def fields_through_fragments(store: Store, set: Int, mut out: List[Int]):
    """Add the fields of a set and of its inline fragments, at any depth.

    Args:
        store: The store.
        set: The set.
        out: The fields found so far.
    """
    var child = store.items[set].first
    while child != NONE:
        var kind = store.items[child].kind
        if kind == ItemKind.FIELD:
            out.append(child)
        elif kind == ItemKind.FRAGMENT:
            fields_through_fragments(store, child, out)
        child = store.items[child].next


def response_keys_conflict(store: Store, a: Int, b: Int) -> Bool:
    """Return upstream `response_keys_conflict`.

    Args:
        store: The store.
        a: A set.
        b: Another set.

    Returns:
        Whether a response key would hold two values when both sets are in
        one selection set.
    """
    var left = List[Int]()
    var right = List[Int]()
    fields_through_fragments(store, a, left)
    fields_through_fragments(store, b, right)
    for x in left:
        for y in right:
            if store.response_key(x) != store.response_key(y):
                continue
            if (
                store.items[x].name != store.items[y].name
                or store.items[x].args != store.items[y].args
                or response_keys_conflict(store, x, y)
            ):
                return True
    return False


def strip_for_plan_input(mut store: Store, set: Int) -> Int:
    """Return a copy without field arguments and field conditions, as
    upstream `strip_for_plan_input`.

    Args:
        store: The store.
        set: The set.

    Returns:
        A new `ROOT` set.
    """
    var out = store.copy_set(set)
    _strip(store, out)
    return out


def _strip(mut store: Store, set: Int):
    """Strip arguments and conditions of the fields below a set."""
    var stack: List[Int] = [set]
    while len(stack) > 0:
        var child = store.items[stack.pop()].first
        while child != NONE:
            if store.items[child].kind == ItemKind.FIELD:
                store.items[child].args = NONE
                store.items[child].skip = NONE
                store.items[child].include = NONE
            stack.append(child)
            child = store.items[child].next


def entities_field(store: Store, set: Int) -> Int:
    """Return the `_entities` field of a set, as upstream `entities_field`.

    Args:
        store: The store.
        set: The set.

    Returns:
        The first field named `_entities`, or `NONE`.
    """
    var name = store.find_sym("_entities")
    var child = store.items[set].first
    while child != NONE:
        if is_field(store, child) and store.items[child].name == name:
            return child
        child = store.items[child].next
    return NONE


def fields_of_same_type(store: Store, set: Int, type_name: Int) -> List[Int]:
    """Return upstream `iter_fields_and_fragments_of_same_type`.

    The fields of the set, and of its inline fragments on `type_name`, at
    any depth, in order.

    Args:
        store: The store.
        set: The set.
        type_name: The type, as a symbol.

    Returns:
        The fields.
    """
    var out = List[Int]()
    _fields_of_same_type(store, set, type_name, out)
    return out^


def _fields_of_same_type(
    store: Store, set: Int, type_name: Int, mut out: List[Int]
):
    """Collect upstream `iter_fields_and_fragments_of_same_type`."""
    var child = store.items[set].first
    while child != NONE:
        var found = store.items[child]
        if found.kind == ItemKind.FIELD:
            out.append(child)
        elif found.kind == ItemKind.FRAGMENT and found.name == type_name:
            _fields_of_same_type(store, child, type_name, out)
        child = found.next
