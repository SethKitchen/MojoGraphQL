# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""What a fetch with `@fromContext` arguments needs when it runs.

Port of Hive Router `0.6.2`: `FetchContext` of
`src/query_planner/planner/plan_nodes/mod.rs`, and `ContextAliasTemplate` of
`src/query_planner/ast/operation.rs`.

Each group of context values needs its own copy of the `_entities` fields. A
`ContextAliasTemplate` cuts the operation text once, with the plan, and then
writes it for any number of groups. The names of each copy end with `_` and
the group number.

**Differences from upstream.** Upstream renames the parsed document to
placeholders, prints it and finds the placeholders again. This port scans
the tokens of the operation text once and records where a group number goes.
The text stays in the format of this port, with `, ` between variables.
"""

from gql_router.ast import NONE
from gql_router.fetch_step import FetchRewrite
from gql_router.store import Store


struct FetchContext(Copyable, Movable):
    """The `@fromContext` part of a fetch, as upstream `FetchContext`."""

    var variables: List[Int]
    """The `__context_{n}` variables, as symbols."""
    var rewrites: List[FetchRewrite]
    """Where the variables read their values."""

    def __init__(out self):
        """Make the part of a fetch with no contextual argument."""
        self.variables = List[Int]()
        self.rewrites = List[FetchRewrite]()

    def is_empty(self) -> Bool:
        """Return True for a fetch with no contextual argument.

        Returns:
            Whether there is no variable.
        """
        return len(self.variables) == 0

    def equals(self, other: Self) -> Bool:
        """Return True if two parts are the same.

        Args:
            other: The other part.

        Returns:
            Whether the variables and the rewrites are equal, in order.
        """
        return self.variables == other.variables and (
            len(self.rewrites) == len(other.rewrites)
            and _same_rewrites(self.rewrites, other.rewrites)
        )


def _same_rewrites(a: List[FetchRewrite], b: List[FetchRewrite]) -> Bool:
    """Return True if two lists of one length hold equal rewrites."""
    for index in range(len(a)):
        if a[index] != b[index]:
            return False
    return True


struct _Section(Copyable, Movable):
    """Text that every group gets a copy of, as upstream
    `TemplateSection`."""

    var text: String
    """The text."""
    var positions: List[Int]
    """The byte offsets where `_` and the group number go."""

    def __init__(out self):
        """Start an empty section."""
        self.text = String()
        self.positions = List[Int]()

    def mark(mut self):
        """Put a group number at the end of the text so far."""
        self.positions.append(self.text.byte_length())

    def write(self, mut out: String, suffix: String):
        """Write one copy.

        Args:
            out: The destination.
            suffix: `_` and the group number.
        """
        var start = 0
        for position in self.positions:
            out += self.text[byte=start:position]
            out += suffix
            start = position
        out += self.text[byte=start:]


@fieldwise_init
struct _Token(ImplicitlyCopyable, Movable):
    """One token of the operation text."""

    var start: Int
    """The offset of its first byte."""
    var end: Int
    """The offset after its last byte."""
    var is_name: Bool
    """Whether the token is a name; otherwise it is punctuation or a
    literal."""


def _is_name_byte(byte: UInt8) -> Bool:
    """Return True for a byte of a name or a number."""
    return (
        (byte >= UInt8(ord("a")) and byte <= UInt8(ord("z")))
        or (byte >= UInt8(ord("A")) and byte <= UInt8(ord("Z")))
        or (byte >= UInt8(ord("0")) and byte <= UInt8(ord("9")))
        or byte == UInt8(ord("_"))
    )


def _string_end(text: Span[UInt8, _], start: Int) -> Int:
    """Return the offset after the string literal that starts at an offset.
    The planner prints each string between single quotation marks."""
    var at = start + 1
    while text[at] != UInt8(ord('"')):
        if text[at] == UInt8(ord("\\")):
            at += 1
        at += 1
    return at + 1


def _tokens(document: String) -> List[_Token]:
    """Return the tokens of a printed operation."""
    var out = List[_Token]()
    var text = document.as_bytes()
    var at = 0
    while at < len(text):
        var start = at
        if _is_name_byte(text[at]):
            while _is_name_byte(text[at]):
                at += 1
            out.append(_Token(start, at, True))
        elif text[at] == UInt8(ord('"')):
            at = _string_end(text, at)
            out.append(_Token(start, at, False))
        else:
            at += 1
            if text[start] > UInt8(ord(" ")):
                out.append(_Token(start, at, False))
    return out^


struct ContextAliasTemplate(Copyable, Movable):
    """An entity operation cut into the parts that all groups share and the
    parts that each group gets, as upstream `ContextAliasTemplate`."""

    var max_groups: Int
    """The most groups one request carries, at least 1."""
    var head: String
    """`query(` and the variables that all groups share."""
    var variables: _Section
    """The definitions of the variables of each group."""
    var fields: _Section
    """The top-level fields."""
    var fragments: _Section
    """The fragment definitions."""
    var group_variables: List[Int]
    """The variables that each group has its own copy of, as symbols."""
    var response_keys: List[String]
    """The response key of each top-level field."""

    def __init__(out self):
        """Make the template of an operation that sends one group."""
        self.max_groups = 1
        self.head = String()
        self.variables = _Section()
        self.fields = _Section()
        self.fragments = _Section()
        self.group_variables = List[Int]()
        self.response_keys = List[String]()

    @staticmethod
    def compile(
        store: Store,
        document: String,
        max_groups: Int,
        var group_variables: List[Int],
    ) -> ContextAliasTemplate:
        """Cut an operation, as upstream `set_max_context_groups`.

        Args:
            store: The store with the names.
            document: The operation text, a query with variables.
            max_groups: The most groups one request can carry.
            group_variables: The variables that each group needs its own copy
                of.

        Returns:
            The template. `max_groups` is 1 when the operation cannot carry
            more groups: the limit is less than 2, or a shared variable has
            the name of a copy.
        """
        var out = ContextAliasTemplate()
        if max_groups < 2:
            return out^
        var names = List[String]()
        for variable in group_variables:  # pragma: no branch
            # The representations are one of them.
            names.append(store.name(variable))
        var tokens = _tokens(document)
        var at = _cut_variables(out, document, tokens, names)
        if at == NONE:
            return ContextAliasTemplate()
        at = _cut_fields(out, document, tokens, at, names)
        _cut_fragments(out, document, tokens, at, names)
        out.group_variables = group_variables^
        out.max_groups = max_groups
        return out^

    def operation(self, groups: Int) -> String:
        """Write the operation for a number of groups.

        Args:
            groups: The number of groups.

        Returns:
            The operation text.
        """
        var out = self.head.copy()
        for group in range(groups):  # pragma: no branch
            # A request has at least one group.
            if group > 0:
                out += ", "
            self.variables.write(out, "_" + String(group))
        out += "){"
        for group in range(groups):  # pragma: no branch
            # A request has at least one group.
            if group > 0:
                out += " "
            self.fields.write(out, "_" + String(group))
        out += "}"
        for group in range(groups):  # pragma: no branch
            # A request has at least one group.
            self.fragments.write(out, "_" + String(group))
        return out^

    def variable(self, store: Store, name: Int, group: Int) -> String:
        """Return the name of a variable in a group.

        Args:
            store: The store with the names.
            name: The variable, as a symbol.
            group: The group number.

        Returns:
            The name with the group number, or the name of a shared variable.
        """
        var out = store.name(name)
        if name in self.group_variables:
            out += "_"
            out += String(group)
        return out^

    def response_key(self, alias: StringSpan) -> Tuple[Int, Int]:
        """Return the original field and the group of a response key.

        Args:
            alias: A response key such as `_entities_3`.

        Returns:
            The index in `response_keys` and the group, or `NONE` twice.
        """
        for index in range(len(self.response_keys)):
            ref key = self.response_keys[index]
            if not alias.startswith(key):
                continue
            var group = _group_number(alias, key.byte_length())
            if group != NONE:
                return (index, group)
        return (NONE, NONE)


def _group_number(name: StringSpan, start: Int) -> Int:
    """Return the number of `_12` at an offset, or `NONE` when the rest of
    the name is something else."""
    var bytes = name.as_bytes()
    if (
        len(bytes) < start + 2
        or len(bytes) > start + 10
        or bytes[start] != UInt8(ord("_"))
    ):
        return NONE
    var number = 0
    for at in range(start + 1, len(bytes)):  # pragma: no branch
        # There are at least two bytes.
        if bytes[at] < UInt8(ord("0")) or bytes[at] > UInt8(ord("9")):
            return NONE
        number = number * 10 + Int(bytes[at] - UInt8(ord("0")))
    return number


def _is(document: String, token: _Token, byte: String) -> Bool:
    """Return True if a token is one punctuation character."""
    return (
        not token.is_name and document[byte = token.start : token.end] == byte
    )


def _cut_variables(
    mut out: ContextAliasTemplate,
    document: String,
    tokens: List[_Token],
    names: List[String],
) -> Int:
    """Cut the variable definitions. Return the index of the token after
    the `)`, or `NONE` when a shared variable has the name of a copy."""
    # The operation is `query(...){...}`: tokens 0 and 1 are `query` and `(`.
    var at = 2
    out.head = String(document[byte = 0 : tokens[1].end])
    var depth = 0
    while not _is(document, tokens[at], ")"):
        # A definition starts at `$`, and its name is the next token.
        var start = tokens[at].start
        var name_end = tokens[at + 1].end
        var name = String(document[byte = tokens[at + 1].start : name_end])
        at += 2
        while depth > 0 or not (
            _is(document, tokens[at], "$") or _is(document, tokens[at], ")")
        ):
            if _is(document, tokens[at], "[") or _is(document, tokens[at], "{"):
                depth += 1
            elif _is(document, tokens[at], "]") or _is(
                document, tokens[at], "}"
            ):
                depth -= 1
            at += 1
        var end = tokens[at - 1].end
        if _is(document, tokens[at - 1], ","):
            end = tokens[at - 2].end
        if name in names:
            if out.variables.text.byte_length() > 0:
                out.variables.text += ", "
            out.variables.text += document[byte=start:name_end]
            out.variables.mark()
            out.variables.text += document[byte=name_end:end]
            continue
        for group_name in names:  # pragma: no branch
            # The representations are one of them.
            if (
                name.startswith(group_name)
                and _group_number(name, group_name.byte_length()) != NONE
            ):
                return NONE
        out.head += document[byte=start:end]
        out.head += ", "
    return at + 1


def _cut_fields(
    mut out: ContextAliasTemplate,
    document: String,
    tokens: List[_Token],
    start: Int,
    names: List[String],
) -> Int:
    """Cut the selection set that starts at a `{` token. Return the index of
    the token after it."""
    var at = start + 1
    var depth = 1
    var copied = tokens[start].end
    # True when the next name at the top level starts a field.
    var field_start = True
    while True:
        ref token = tokens[at]
        if token.is_name and depth == 1 and field_start:
            var key = String(document[byte = token.start : token.end])
            out.fields.text += document[byte = copied : token.end]
            out.fields.mark()
            copied = token.end
            if _is(document, tokens[at + 1], ":"):
                at += 2
            else:
                out.fields.text += ":"
                out.fields.text += key
            out.response_keys.append(key^)
            field_start = False
        elif _is(document, token, "{") or _is(document, token, "("):
            depth += 1
        elif _is(document, token, "}") or _is(document, token, ")"):
            depth -= 1
            if depth == 0:
                out.fields.text += document[byte = copied : token.start]
                return at + 1
            # Arguments, then a selection set, end an `_entities` field.
            field_start = _is(document, token, "}")
        else:
            copied = _mark_reference(
                out.fields, document, tokens, at, copied, names
            )
        at += 1


def _cut_fragments(
    mut out: ContextAliasTemplate,
    document: String,
    tokens: List[_Token],
    start: Int,
    names: List[String],
):
    """Cut the fragment definitions after the operation."""
    if start >= len(tokens):
        return
    var copied = tokens[start - 1].end
    var depth = 0
    for at in range(start, len(tokens)):  # pragma: no branch
        # There is a token after the operation.
        ref token = tokens[at]
        if _is(document, token, "{"):
            depth += 1
        elif _is(document, token, "}"):
            depth -= 1
        elif (
            depth == 0
            and document[byte = tokens[at - 1].start : tokens[at - 1].end]
            == "fragment"
        ):
            out.fragments.text += document[byte = copied : token.end]
            out.fragments.mark()
            copied = token.end
        else:
            copied = _mark_reference(
                out.fragments, document, tokens, at, copied, names
            )
    out.fragments.text += document[byte = copied : document.byte_length()]


def _mark_reference(
    mut section: _Section,
    document: String,
    tokens: List[_Token],
    at: Int,
    copied: Int,
    names: List[String],
) -> Int:
    """Mark a token that names a variable of the groups or a fragment.
    Return the offset up to which the text is copied."""
    ref token = tokens[at]
    if not token.is_name:
        return copied
    var name = document[byte = token.start : token.end]
    var is_reference = False
    if _is(document, tokens[at - 1], "$"):
        is_reference = String(name) in names
    elif _is(document, tokens[at - 1], "."):
        is_reference = name != "on"
    if not is_reference:
        return copied
    section.text += document[byte = copied : token.end]
    section.mark()
    return token.end
