# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Streamed `@defer` through the router.

This module is the router's own delivery of `@defer`. It writes the two
wire formats of hive-router 0.6.2 `executor/projection/defer.rs`:

- `incrementalSpec=v0.2`: `pending`, `incremental`, `completed` and
  `hasNext`, as graphql-js 17.0.2.
- `deferSpec=20220824`, for older Apollo clients: `incremental` with
  `data`, `path` and `label`, and `hasNext`.

`plan_defer` reads the operation and finds each deferred fragment: an
inline fragment or a fragment spread with `@defer`, whose `if` is not
`false`. It makes two documents:

- **The primary document** has `__typename` in place of each deferred
  fragment, so that no selection set is empty.
- **The full document** has each fragment with its `@defer` removed. The
  router runs the document of the request, because its normalizer ignores
  `@defer`.

`DeferredResponse.start` runs the primary document through the router and
writes the initial payload at once. Each object at the path of a deferred
fragment gets one `pending` entry, with the path and the label. The added
`__typename` is removed from the data. `DeferredResponse.next` then runs
the full document, and writes one subsequent payload: for each pending
entry, the fields of the fragment that the initial payload does not
have, and the errors below them; then `completed` for each entry.

**Differences from upstream.** Hive Router 0.6.2 plans the deferred
fragments with the operation, and sends each one when its own fetches are
done. This port does not have those plans. The deferred fragments of one
request are delivered together, in one payload, when the full document has
run, and a query sends the fetches of its primary part twice. A nested
`@defer` is delivered with its parent. A mutation runs once, and the
initial payload has the fields that the primary document selects. The
comparison with the initial payload is by response key, so a field of
another deferred fragment below the same object can come twice. A fragment that has no field of its
own in the response is completed without an `incremental` entry. A
deferred fragment under a type condition gets a pending entry for each
object at its path whose `__typename` is the condition, or that has a field
of the fragment.
"""

from gql_language.ast import NO_NODE, Document, Kind, Role
from gql_language.parser import parse
from gql_http.body import BodyPoll
from gql_json.parser import parse_bytes
from gql_json.value import NO_NODE as NO_JSON, JsonDocument, JsonKind
from gql_json.writer import write_string
from gql_router.exec_http import SubgraphTransport
from gql_router.exec_value import write_value
from gql_router.exec_variables import CoerceVariablesPayload
from gql_router.federation_spec import OperationKind
from gql_router.pipeline import (
    PipelineError,
    PreparedRequest,
    Router,
    client_error,
    internal_error,
)
from gql_router.schema_metadata import PossibleTypes


struct DeferSite(Copyable, Movable):
    """One deferred fragment of the operation."""

    var path: List[String]
    """The response keys of the fields from the root to the fragment."""
    var label: String
    """The `label` argument, or empty."""
    var has_label: Bool
    """Whether there is a `label`."""
    var keys: List[String]
    """The response keys of the fields of the fragment."""
    var condition: String
    """The type condition of an inline fragment, or the fragment
    definition, or empty."""
    var keep_typename: Bool
    """Whether the parent selects `__typename` itself."""

    def __init__(out self, var path: List[String]):
        """Start a site at a path.

        Args:
            path: The response keys from the root.
        """
        self.path = path^
        self.label = String()
        self.has_label = False
        self.keys = List[String]()
        self.condition = String()
        self.keep_typename = False


struct DeferPlan(Movable):
    """The documents and the deferred fragments of an operation."""

    var primary: String
    """The document without the deferred fragments."""
    var full: String
    """The document without `@defer`."""
    var sites: List[DeferSite]
    """The deferred fragments, in document order."""

    def __init__(out self):
        """Make an empty plan."""
        self.primary = String()
        self.full = String()
        self.sites = List[DeferSite]()


@fieldwise_init
struct _Edit(Copyable, Movable):
    """A replacement of a byte range of the source."""

    var start: Int
    var end: Int
    var text: String


def has_defer(query: StringSpan) -> Bool:
    """Tell if a document can have `@defer`, without a parse.

    Args:
        query: The document.

    Returns:
        True when the text has `@defer`.
    """
    return "@defer" in query


def _key(doc: Document, field: Int) -> String:
    """Return the response key of a field: its alias, or its name."""
    var alias = doc.child(field, Role.ALIAS)
    if alias != NO_NODE:
        return String(doc.text(alias))
    return String(doc.name(field))


def _defer_directive(doc: Document, node: Int) -> Int:
    """Return the `@defer` directive of a fragment, or `NO_NODE`."""
    for directive in doc.children(node, Role.DIRECTIVE):
        if doc.name(directive) == "defer":
            return directive
    return NO_NODE


def _argument(doc: Document, directive: Int, name: StringSpan) -> Int:
    """Return the value of a directive argument, or `NO_NODE`."""
    for argument in doc.children(directive, Role.ARGUMENT):
        if doc.name(argument) == name:
            return doc.child(argument, Role.VALUE)
    return NO_NODE


def _is_active(
    doc: Document, directive: Int, variables: CoerceVariablesPayload
) -> Bool:
    """Tell if `@defer(if:)` defers: a literal `false`, or a variable that
    is `false`, does not."""
    var value = _argument(doc, directive, "if")
    if value == NO_NODE:
        return True
    if doc.kind(value) == Kind.BOOLEAN:
        return doc.boolean_value(value)
    # Validation refuses every other kind. A variable with no value is
    # `true`, the default of the argument.
    return variables.bool_value(doc.name(value)) != 0


def _fragment(doc: Document, name: StringSpan) -> Int:
    """Return the fragment definition of a name, or `NO_NODE`."""
    # A document has a definition, so the loops are `while` loops.
    var definitions = doc.definitions()
    var index = 0
    while index < len(definitions):
        var definition = definitions[index]
        index += 1
        if (
            doc.kind(definition) == Kind.FRAGMENT_DEFINITION
            and doc.name(definition) == name
        ):
            return definition
    return NO_NODE


def _operation(doc: Document, name: Optional[String]) -> Int:
    """Return the operation of a name, or the first one."""
    var definitions = doc.definitions()
    var index = 0
    while index < len(definitions):
        var definition = definitions[index]
        index += 1
        if doc.kind(definition) != Kind.OPERATION_DEFINITION:
            continue
        if not name or doc.name(definition) == name.value():
            return definition
    return NO_NODE


def _collect_keys(
    doc: Document, set: Int, mut keys: List[String], depth: Int = 0
):
    """Add the response keys of the fields of a selection set, through its
    fragments, deferred or not."""
    if depth > 64:
        return
    # A selection set has a selection.
    var selections = doc.children(set, Role.SELECTION)
    var at = 0
    while at < len(selections):
        var selection = selections[at]
        at += 1
        var kind = doc.kind(selection)
        if kind == Kind.FIELD:
            var key = _key(doc, selection)
            if key not in keys:
                keys.append(key^)
        elif kind == Kind.INLINE_FRAGMENT:
            _collect_keys(
                doc, doc.child(selection, Role.SELECTION_SET), keys, depth + 1
            )
        else:
            var definition = _fragment(doc, doc.name(selection))
            if definition != NO_NODE:
                _collect_keys(
                    doc,
                    doc.child(definition, Role.SELECTION_SET),
                    keys,
                    depth + 1,
                )


def _select(
    doc: Document, set: Int, key: String, mut subs: List[Int], depth: Int = 0
) -> Bool:
    """Tell if a selection set has a response key, through its fragments,
    and add the selection sets of the fields with that key."""
    if depth > 64:
        return False
    var found = False
    # A selection set has a selection.
    var selections = doc.children(set, Role.SELECTION)
    var at = 0
    while at < len(selections):
        var selection = selections[at]
        at += 1
        var kind = doc.kind(selection)
        if kind == Kind.FIELD:
            if _key(doc, selection) == key:
                found = True
                var sub = doc.child(selection, Role.SELECTION_SET)
                if sub != NO_NODE:
                    subs.append(sub)
            continue
        var body = doc.child(selection, Role.SELECTION_SET)
        if kind == Kind.FRAGMENT_SPREAD:
            # The document is valid, so the fragment is there.
            body = doc.child(
                _fragment(doc, doc.name(selection)), Role.SELECTION_SET
            )
        if _select(doc, body, key, subs, depth + 1):
            found = True
    return found


def _write_selected(
    doc: Document,
    sets: List[Int],
    data: JsonDocument,
    node: Int,
    mut out: List[UInt8],
):
    """Write a value with only the fields that the selection sets select.
    Without a selection set, write all of the value."""
    var kind = data.kind(node)
    if len(sets) == 0 or (kind != JsonKind.OBJECT and kind != JsonKind.ARRAY):
        write_value(data, node, out)
        return
    var is_object = kind == JsonKind.OBJECT
    _append(out, "{" if is_object else "[")
    var first = True
    for member in data.children(node):
        var subs = List[Int]()
        if is_object:
            var key = String(data.key(member))
            var found = False
            # There is a selection set.
            var at = 0
            while at < len(sets):
                if _select(doc, sets[at], key, subs):
                    found = True
                at += 1
            if not found:
                continue
        if not first:
            out.append(UInt8(ord(",")))
        first = False
        if is_object:
            _append(out, _key_text(data.key(member)) + ":")
            _write_selected(doc, subs, data, member, out)
        else:
            _write_selected(doc, sets, data, member, out)
    _append(out, "}" if is_object else "]")


def _select_body(
    query: String, operation_name: Optional[String], body: List[UInt8]
) raises -> List[UInt8]:
    """Return a response with only the fields that a document selects."""
    var doc = parse(query)
    var sets: List[Int] = [
        doc.child(_operation(doc, operation_name), Role.SELECTION_SET)
    ]
    var data = _parse_body(body)
    var out = List[UInt8]()
    var separator = String("{")
    # The response of the router has a member.
    var members = data.children(data.root)
    var at = 0
    while at < len(members):
        var member = members[at]
        at += 1
        var key = data.key(member)
        _append(out, separator + _key_text(key) + ":")
        separator = ","
        if key == "data":
            _write_selected(doc, sets, data, member, out)
        else:
            write_value(data, member, out)
    out.append(UInt8(ord("}")))
    return out^


def _write_new(
    doc: JsonDocument,
    node: Int,
    base: JsonDocument,
    before: Int,
    mut out: List[UInt8],
) -> Bool:
    """Write the parts of a value that the same value of the initial payload
    does not have, and tell if there are any. As upstream `without_sent`, a
    field with a selection set keeps what is new in it."""
    var kind = doc.kind(node)
    if kind != base.kind(before):
        return False
    var separator = String()
    var found = False
    if kind == JsonKind.OBJECT:
        out.append(UInt8(ord("{")))
        for member in doc.children(node):
            var key = String(doc.key(member))
            var sent = base.find(before, key)
            var value = List[UInt8]()
            if sent == NO_JSON:
                write_value(doc, member, value)
            elif not _write_new(doc, member, base, sent, value):
                continue
            found = True
            _append(out, separator + _key_text(key) + ":")
            out.extend(Span(value))
            separator = ","
        out.append(UInt8(ord("}")))
    elif kind == JsonKind.ARRAY:
        var items = doc.children(node)
        var sent = base.children(before)
        if len(items) != len(sent):
            return False
        out.append(UInt8(ord("[")))
        for index in range(len(items)):
            _append(out, separator)
            separator = ","
            if _write_new(doc, items[index], base, sent[index], out):
                found = True
        out.append(UInt8(ord("]")))
    else:
        write_value(doc, node, out)
    return found


def _selects_typename(doc: Document, set: Int) -> Bool:
    """Tell if a selection set has the field `__typename` itself."""
    var selections = doc.children(set, Role.SELECTION)
    var at = 0
    while at < len(selections):
        var selection = selections[at]
        at += 1
        if (
            doc.kind(selection) == Kind.FIELD
            and _key(doc, selection) == "__typename"
        ):
            return True
    return False


def _condition(doc: Document, node: Int) -> String:
    """Return the type condition of a fragment, or empty."""
    var condition = doc.child(node, Role.TYPE_CONDITION)
    if condition == NO_NODE:
        return String()
    return String(doc.name(condition))


def _walk(
    doc: Document,
    set: Int,
    path: List[String],
    variables: CoerceVariablesPayload,
    mut edits: List[_Edit],
    mut sites: List[DeferSite],
    depth: Int = 0,
):
    """Find the deferred fragments of a selection set."""
    if depth > 64:
        return
    var selections = doc.children(set, Role.SELECTION)
    var at = 0
    while at < len(selections):
        var selection = selections[at]
        at += 1
        var kind = doc.kind(selection)
        if kind == Kind.FIELD:
            var sub = doc.child(selection, Role.SELECTION_SET)
            if sub != NO_NODE:
                var inner = path.copy()
                inner.append(_key(doc, selection))
                _walk(doc, sub, inner, variables, edits, sites, depth + 1)
            continue
        var body = doc.child(selection, Role.SELECTION_SET)
        var condition = _condition(doc, selection)
        if kind == Kind.FRAGMENT_SPREAD:
            var definition = _fragment(doc, doc.name(selection))
            if definition == NO_NODE:
                continue
            body = doc.child(definition, Role.SELECTION_SET)
            condition = _condition(doc, definition)
        var directive = _defer_directive(doc, selection)
        if directive == NO_NODE or not _is_active(doc, directive, variables):
            _walk(doc, body, path, variables, edits, sites, depth + 1)
            continue
        var site = DeferSite(path.copy())
        var label = _argument(doc, directive, "label")
        if label != NO_NODE and doc.kind(label) == Kind.STRING:
            site.label = doc.string_value(label)
            site.has_label = True
        _collect_keys(doc, body, site.keys)
        site.condition = condition^
        site.keep_typename = _selects_typename(doc, set)
        sites.append(site^)
        var start = doc.start(selection)
        var known = False
        for edit in edits:
            if edit.start == start:
                known = True
        if not known:
            edits.append(_Edit(start, doc.end(selection), "__typename"))


def _apply(source: StringSpan, var edits: List[_Edit]) -> String:
    """Replace byte ranges of a text; the ranges do not overlap."""
    # An insertion sort by start; the lists are short.
    for position in range(1, len(edits)):
        var moving = position
        while moving > 0 and edits[moving].start < edits[moving - 1].start:
            edits.swap_elements(moving, moving - 1)
            moving -= 1
    var out = String()
    var at = 0
    for edit in edits:
        out += source[byte = at : edit.start]
        out += edit.text
        at = edit.end
    out += source[byte=at:]
    return out^


def plan_defer(
    query: String,
    operation_name: Optional[String],
    variables: CoerceVariablesPayload,
) raises -> DeferPlan:
    """Find the deferred fragments of an operation and make its two
    documents.

    Args:
        query: The document.
        operation_name: The operation to run, or None for the first.
        variables: The coerced variables, for `@defer(if: $variable)`.

    Returns:
        The plan. Without an active deferred fragment, `sites` is empty and
        both documents are the full one.

    Raises:
        Error: When the document does not parse.
    """
    var doc = parse(query)
    var plan = DeferPlan()
    var full_edits = List[_Edit]()
    # A parsed document has nodes.
    var index = 0
    while index < len(doc.nodes):
        if doc.kind(index) == Kind.DIRECTIVE and doc.name(index) == "defer":
            full_edits.append(_Edit(doc.start(index), doc.end(index), ""))
        index += 1
    plan.full = _apply(query, full_edits^)
    var operation = _operation(doc, operation_name)
    var edits = List[_Edit]()
    if operation != NO_NODE:
        _walk(
            doc,
            doc.child(operation, Role.SELECTION_SET),
            List[String](),
            variables,
            edits,
            plan.sites,
        )
    if len(plan.sites) == 0:
        plan.primary = plan.full
    else:
        plan.primary = _apply(query, edits^)
    return plan^


struct _Pending(Copyable, Movable):
    """One pending entry: a deferred fragment at one object."""

    var site: Int
    var path: List[String]
    var omit: List[String]

    def __init__(out self, site: Int, var path: List[String]):
        self.site = site
        self.path = path^
        self.omit = List[String]()


def _append(mut out: List[UInt8], text: StringSpan):
    """Append the bytes of a text."""
    out.extend(text.as_bytes())


def _key_text(key: StringSpan) -> String:
    """Return the JSON string of a key."""
    var out = List[UInt8]()
    write_string(out, key.as_bytes())
    return String(unsafe_from_utf8=Span(out))


def _targets(
    doc: JsonDocument,
    node: Int,
    site: DeferSite,
    site_index: Int,
    depth: Int,
    prefix: List[String],
    possible: PossibleTypes,
    mut out: List[_Pending],
    mut nodes: List[Int],
):
    """Find the objects at the path of a site, through lists."""
    var kind = doc.kind(node)
    if kind == JsonKind.ARRAY:
        var index = 0
        for item in doc.children(node):
            var inner = prefix.copy()
            inner.append(String(index))
            _targets(
                doc, item, site, site_index, depth, inner, possible, out, nodes
            )
            index += 1
        return
    if kind != JsonKind.OBJECT:
        return
    if depth < len(site.path):
        var child = doc.find(node, site.path[depth])
        if child != NO_JSON:
            var inner = prefix.copy()
            inner.append(_key_text(site.path[depth]))
            _targets(
                doc,
                child,
                site,
                site_index,
                depth + 1,
                inner,
                possible,
                out,
                nodes,
            )
        return
    var typename = doc.find(node, "__typename")
    if (
        site.condition.byte_length() > 0
        and typename != NO_JSON
        and doc.kind(typename) == JsonKind.STRING
        and not possible.entity_satisfies_type_condition(
            doc.string_value(typename), site.condition
        )
    ):
        return
    var pending = _Pending(site_index, prefix.copy())
    if not site.keep_typename:
        pending.omit.append("__typename")
    out.append(pending^)
    nodes.append(node)


def _write_omitting(
    doc: JsonDocument,
    node: Int,
    objects: List[Int],
    omits: List[List[String]],
    mut out: List[UInt8],
):
    """Write a value; the listed objects leave out the listed keys."""
    var kind = doc.kind(node)
    if kind == JsonKind.ARRAY:
        out.append(UInt8(ord("[")))
        var first = True
        for item in doc.children(node):
            if not first:
                out.append(UInt8(ord(",")))
            first = False
            _write_omitting(doc, item, objects, omits, out)
        out.append(UInt8(ord("]")))
        return
    if kind != JsonKind.OBJECT:
        write_value(doc, node, out)
        return
    var skip = List[String]()
    for index in range(len(objects)):
        if objects[index] == node:
            skip.extend(omits[index].copy())
    out.append(UInt8(ord("{")))
    var first = True
    for member in doc.children(node):
        var key = doc.key(member)
        if String(key) in skip:
            continue
        if not first:
            out.append(UInt8(ord(",")))
        first = False
        _append(out, _key_text(key))
        out.append(UInt8(ord(":")))
        _write_omitting(doc, member, objects, omits, out)
    out.append(UInt8(ord("}")))


def _parse_body(body: List[UInt8]) raises -> JsonDocument:
    """Parse a response body of the router."""
    return parse_bytes(body.copy())


struct DeferredResponse(Movable):
    """The payloads of an operation with `@defer`."""

    var initial: List[UInt8]
    """The JSON of the initial payload."""
    var done: Bool
    """Whether no payload follows."""
    var sites: List[DeferSite]
    """The deferred fragments."""
    var pending: List[_Pending]
    """The pending entries; the id of each is its index."""
    var primary: JsonDocument
    """The response of the primary document."""
    var primary_objects: List[Int]
    """The object of each pending entry in `primary`."""
    var full: Optional[PreparedRequest]
    """The full document; its slot is pinned until `next` runs it."""
    var legacy: Bool
    """Whether the payloads are in the older format `deferSpec=20220824`."""
    var first: List[UInt8]
    """The response of the primary document, before `write_initial`."""
    var primary_query: String
    """The primary document of a mutation, or empty."""
    var operation_name: Optional[String]
    """The operation of `primary_query`."""
    var full_body: List[UInt8]
    """The response of the full document, when it ran first: for a
    mutation, which must run once."""

    def __init__(out self):
        """Make an empty response."""
        self.initial = List[UInt8]()
        self.done = True
        self.sites = List[DeferSite]()
        self.pending = List[_Pending]()
        self.primary = JsonDocument()
        self.primary_objects = List[Int]()
        self.full = None
        self.primary_query = String()
        self.operation_name = None
        self.full_body = List[UInt8]()
        self.first = List[UInt8]()
        self.legacy = False

    @staticmethod
    def start[
        T: SubgraphTransport
    ](
        mut router: Router[T],
        query: String,
        operation_name: Optional[String],
        var variables: JsonDocument,
        root: Int,
        is_get: Bool,
        stream: Bool = True,
    ) raises PipelineError -> DeferredResponse:
        """Prepare the full document, then call `of_prepared`.

        Args:
            router: The router.
            query: The document, with `@defer`.
            operation_name: The operation to run.
            variables: The request variables.
            root: The variables object, or `NO_NODE` of `gql_json`.
            is_get: Whether the request is a `GET`.
            stream: False when the client takes one response: the full
                document runs, and `initial` is its response.

        Returns:
            The response. Without an active deferred fragment, `initial` is
            the whole response and `done` is True.

        Raises:
            PipelineError: The errors of the pipeline.

        Parameters:
            T: The transport of the router.
        """
        var full = router.prepare_request(
            query, operation_name, variables^, root, is_get, False
        )
        if not stream:
            var response = DeferredResponse()
            response.initial = router.run_prepared(full).take_body()
            return response^
        return DeferredResponse.of_prepared(
            router, query, operation_name, full^, True
        )

    @staticmethod
    def of_prepared[
        T: SubgraphTransport
    ](
        mut router: Router[T],
        query: String,
        operation_name: Optional[String],
        var full: PreparedRequest,
        can_stream: Bool,
    ) raises PipelineError -> DeferredResponse:
        """Run the primary document and make the initial payload.

        The normalizer of `gql_router` ignores `@defer`, so the prepared
        document with `@defer` is the full document.

        Args:
            router: The router.
            query: The document, with `@defer`.
            operation_name: The operation to run.
            full: The document, prepared: a query or a mutation.
            can_stream: Whether the client accepts a stream that carries
                `@defer`.

        Returns:
            The response. Without an active deferred fragment, `initial` is
            the whole response and `done` is True.

        Raises:
            PipelineError: The errors of the pipeline, and
                `DEFER_TRANSPORT_NOT_SUPPORTED` (406) when a fragment is
                deferred and the client accepts no stream for it. Nothing
                runs then.

        Parameters:
            T: The transport of the router.
        """
        var plan: DeferPlan
        try:
            plan = plan_defer(query, operation_name, full.variables)
        except error:
            raise internal_error(String(error), "QUERY_PLAN_BUILD_FAILED")
        var response = DeferredResponse()
        if len(plan.sites) == 0:
            response.initial = router.run_prepared(full).take_body()
            return response^
        if not can_stream:
            raise client_error(
                (
                    "The operation uses @defer, but the client doesn't accept"
                    " an incremental response. Accept multipart/mixed or"
                    " text/event-stream."
                ),
                "DEFER_TRANSPORT_NOT_SUPPORTED",
                406,
            )
        var first: List[UInt8]
        if full.kind == OperationKind.MUTATION:
            response.full_body = router.run_prepared(full).take_body()
            response.primary_query = plan.primary
            response.operation_name = operation_name
            first = response.full_body.copy()
        else:
            # Pin the full document first: without a cache, the primary
            # document would take its slot, and the later payloads would run
            # the primary document.
            router.pin(full.slot)
            var primary = router.prepare_coerced(
                plan.primary, operation_name, full.variables, False
            )
            first = router.run_prepared(primary).take_body()
            response.full = full^
        response.first = first^
        response.sites = plan.sites.copy()
        response.done = False
        return response^

    def write_initial(mut self, possible: PossibleTypes) raises:
        """Find the pending entries and write the initial payload.

        Without a deferred fragment, `initial` is the response as it is.

        Args:
            possible: The possible types, for the type conditions.

        Raises:
            Error: When the primary response is not JSON.
        """
        if self.done:
            return
        if self.primary_query:
            # A mutation ran once; its deferred fields wait.
            self.first = _select_body(
                self.primary_query, self.operation_name, self.first
            )
        self.primary = _parse_body(self.first)
        var doc = self.primary.copy()
        var root = doc.root
        var data = doc.find(root, "data")
        if data != NO_JSON:
            # A response that is not done has a site.
            var index = 0
            while index < len(self.sites):
                _targets(
                    doc,
                    data,
                    self.sites[index],
                    index,
                    0,
                    List[String](),
                    possible,
                    self.pending,
                    self.primary_objects,
                )
                index += 1
        var omits = List[List[String]]()
        for entry in self.pending:
            omits.append(entry.omit.copy())
        var out = List[UInt8]()
        out.append(UInt8(ord("{")))
        var first = True
        for member in doc.children(root):
            if not first:
                out.append(UInt8(ord(",")))
            first = False
            _append(out, _key_text(doc.key(member)))
            out.append(UInt8(ord(":")))
            _write_omitting(doc, member, self.primary_objects, omits, out)
        self.done = len(self.pending) == 0
        if not self.legacy and self.done:
            # The whole response after all: the format says that it has no
            # `hasNext`.
            out.append(UInt8(ord("}")))
            self.initial = out^
            return
        # The response of the router always has a member.
        out.append(UInt8(ord(",")))
        if self.legacy:
            _append(
                out,
                '"hasNext":' + ("false" if self.done else "true") + "}",
            )
            self.initial = out^
            return
        _append(out, '"pending":[')
        var index = 0
        # There is a pending entry.
        while index < len(self.pending):
            if index > 0:
                out.append(UInt8(ord(",")))
            _append(out, '{"id":"' + String(index) + '","path":[')
            _append(out, String(",").join(self.pending[index].path))
            out.append(UInt8(ord("]")))
            ref site = self.sites[self.pending[index].site]
            if site.has_label:
                _append(out, ',"label":' + _key_text(site.label))
            out.append(UInt8(ord("}")))
            index += 1
        _append(out, '],"hasNext":true}')
        self.initial = out^

    def release[T: SubgraphTransport](mut self, mut router: Router[T]):
        """Unpin the full document of a response that will not finish,
        such as one whose client went away.

        Args:
            router: The router that pinned the slot.

        Parameters:
            T: The transport of the router.
        """
        if self.full:
            router.unpin(self.full.take().slot)

    def next[
        T: SubgraphTransport
    ](mut self, mut router: Router[T], mut out: List[UInt8]) raises -> BodyPoll:
        """Run the full document and write the subsequent payload.

        Args:
            router: The router.
            out: Where the JSON of the payload goes.

        Returns:
            `READY` with the payload, or `DONE` when none follows.

        Raises:
            Error: When the response of the router is not JSON.

        Parameters:
            T: The transport of the router.
        """
        if self.done:
            return BodyPoll.DONE
        self.done = True
        var body = self.full_body.copy()
        var failed = False
        if self.full:
            var full = self.full.take()
            try:
                body = router.run_prepared(full).take_body()
            except error:
                body = List[UInt8](error.body().as_bytes())
                failed = True
            router.unpin(full.slot)
        var doc = _parse_body(body)
        var data = doc.find(doc.root, "data")
        var errors = doc.find(doc.root, "errors")
        _append(out, '{"hasNext":false')
        var entries = List[UInt8]()
        var completed = List[UInt8]()
        # A response that is not done has a pending entry.
        var index = 0
        while index < len(self.pending):
            if index > 0:
                completed.append(UInt8(ord(",")))
            _append(completed, '{"id":"' + String(index) + '"')
            ref entry = self.pending[index]
            var target = NO_JSON
            if not failed:
                target = self._target(doc, data, entry)
            if target == NO_JSON:
                var mine = List[UInt8]()
                if failed:
                    write_value(doc, errors, mine)
                else:
                    self._null_errors(doc, errors, entry, mine)
                if self.legacy:
                    self._open_legacy(index, entries)
                    _append(entries, '"data":null,"errors":')
                    entries.extend(Span(mine))
                    entries.append(UInt8(ord("}")))
                else:
                    _append(completed, ',"errors":')
                    completed.extend(Span(mine))
            else:
                self._entry(doc, target, errors, index, entries)
            completed.append(UInt8(ord("}")))
            index += 1
        if len(entries) > 0:
            _append(out, ',"incremental":[')
            out.extend(Span(entries))
            out.append(UInt8(ord("]")))
        if not self.legacy:
            _append(out, ',"completed":[')
            out.extend(Span(completed))
            out.append(UInt8(ord("]")))
        out.append(UInt8(ord("}")))
        return BodyPoll.READY

    def _target(self, doc: JsonDocument, data: Int, entry: _Pending) -> Int:
        """Return the object of a pending entry, or `NO_NODE`."""
        ref site = self.sites[entry.site]
        var target = data
        var depth = 0
        for segment in entry.path:
            if target == NO_JSON:
                break
            if segment.startswith('"'):
                target = doc.find(target, site.path[depth])
                depth += 1
            else:
                target = doc.at(target, _digits(segment))
        if target == NO_JSON or doc.kind(target) != JsonKind.OBJECT:
            return NO_JSON
        return target

    def _null_errors(
        self,
        doc: JsonDocument,
        errors: Int,
        entry: _Pending,
        mut out: List[UInt8],
    ):
        """Write the errors of a fragment whose object is gone: the errors
        below it, or a general one, as upstream `write_null_errors`."""
        var mine = _errors_below(doc, errors, entry.path, None)
        if len(mine) == 0:
            _append(
                mine,
                '{"message":"Cannot return null for non-nullable field.",'
                + '"path":['
                + String(",").join(entry.path)
                + "]}",
            )
        out.append(UInt8(ord("[")))
        out.extend(Span(mine))
        out.append(UInt8(ord("]")))

    def _open_legacy(self, index: Int, mut out: List[UInt8]):
        """Start an `incremental` entry of the older format: its path and
        its label."""
        ref entry = self.pending[index]
        ref site = self.sites[entry.site]
        if len(out) > 0:
            out.append(UInt8(ord(",")))
        _append(out, '{"path":[' + String(",").join(entry.path) + "],")
        if site.has_label:
            _append(out, '"label":' + _key_text(site.label) + ",")

    def _entry(
        self,
        doc: JsonDocument,
        target: Int,
        errors: Int,
        index: Int,
        mut out: List[UInt8],
    ):
        """Write the `incremental` entry of one pending entry. Without a
        field of its own, only the older format has an entry."""
        ref entry = self.pending[index]
        ref site = self.sites[entry.site]
        var before = self.primary_objects[index]
        var fields = List[UInt8]()
        var own = List[String]()
        for member in doc.children(target):
            var key = String(doc.key(member))
            if key not in site.keys:
                continue
            var value = List[UInt8]()
            var sent = self.primary.find(before, key)
            if sent == NO_JSON or key in entry.omit:
                write_value(doc, member, value)
            elif not _write_new(doc, member, self.primary, sent, value):
                continue
            if len(fields) > 0:
                fields.append(UInt8(ord(",")))
            _append(fields, _key_text(key))
            fields.append(UInt8(ord(":")))
            fields.extend(Span(value))
            own.append(_key_text(key))
        if self.legacy:
            self._open_legacy(index, out)
        elif len(own) == 0:
            return
        else:
            if len(out) > 0:
                out.append(UInt8(ord(",")))
            _append(out, '{"id":"' + String(index) + '",')
        _append(out, '"data":{')
        out.extend(Span(fields))
        out.append(UInt8(ord("}")))
        var mine = _errors_below(doc, errors, entry.path, own^)
        if len(mine) > 0:
            _append(out, ',"errors":[')
            out.extend(Span(mine))
            out.append(UInt8(ord("]")))
        out.append(UInt8(ord("}")))


def _errors_below(
    doc: JsonDocument,
    errors: Int,
    path: List[String],
    own: Optional[List[String]],
) -> List[UInt8]:
    """Write the errors under one of the fields of an entry, or under any
    field when `own` is None."""
    var mine = List[UInt8]()
    if errors != NO_JSON:
        for error in doc.children(errors):
            if _below(doc, error, path, own):
                if len(mine) > 0:
                    mine.append(UInt8(ord(",")))
                write_value(doc, error, mine)
    return mine^


def _digits(text: String) -> Int:
    """Read a list index of a path."""
    var bytes = text.as_bytes()
    var value = 0
    var index = 0
    while index < len(bytes):
        value = value * 10 + Int(bytes[index] - 48)
        index += 1
    return value


def _below(
    doc: JsonDocument,
    error: Int,
    path: List[String],
    own: Optional[List[String]],
) -> Bool:
    """Tell if an error is under one of the fields of an entry."""
    var found = doc.find(error, "path")
    if found == NO_JSON or doc.kind(found) != JsonKind.ARRAY:
        return False
    var items = doc.children(found)
    if len(items) <= len(path):
        return False
    for index in range(len(path)):
        var text = List[UInt8]()
        write_value(doc, items[index], text)
        if String(unsafe_from_utf8=Span(text)) != path[index]:
            return False
    var next = List[UInt8]()
    write_value(doc, items[len(path)], next)
    if not own:
        return True
    return String(unsafe_from_utf8=Span(next)) in own.value()
