# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Split Mojo source into tokens and statements, and decide which statements
a test can execute.

The scanner reads formatted source: `make fmt-check` keeps one statement on a
line, and each block on the lines below its header.
"""


@fieldwise_init
struct Token(Copyable, ImplicitlyCopyable, Movable):
    """One token: a word, a number, a string or one punctuation byte."""

    var start: Int
    """The first byte."""
    var end: Int
    """The byte after the last one."""
    var depth: Int
    """How many brackets are open around the token."""


struct Statement(Copyable, Movable):
    """One logical line."""

    var tokens: List[Token]
    """Its tokens, without comments."""
    var line: Int
    """The line it starts on, from 1."""
    var last_line: Int
    """The line it ends on."""
    var indent: Int
    """The spaces before it."""
    var line_start: Int
    """The first byte of its first line."""
    var next_line: Int
    """The byte after its last line."""
    var no_branch: Bool
    """Whether its last line has `# pragma: no branch`."""

    def __init__(out self, line: Int, indent: Int, line_start: Int):
        """Start a statement with no tokens.

        Args:
            line: The line it starts on.
            indent: The spaces before it.
            line_start: The first byte of that line.
        """
        self.tokens = List[Token]()
        self.line = line
        self.last_line = line
        self.indent = indent
        self.line_start = line_start
        self.next_line = line_start
        self.no_branch = False


def _is_word(byte: UInt8) -> Bool:
    """Return True for a byte of a name or a number."""
    return (
        (byte >= 48 and byte <= 57)
        or (byte >= 65 and byte <= 90)
        or (byte >= 97 and byte <= 122)
        or byte == 95
        or byte >= 128
    )


def _string_end(bytes: Span[UInt8, _], start: Int) raises -> Int:
    """Return the byte after a string literal.

    Args:
        bytes: The source.
        start: Its opening quote.

    Returns:
        The byte after its closing quote.

    Raises:
        Error: If the string does not end.
    """
    var quote = bytes[start]
    var triple = (
        start + 2 < len(bytes)
        and bytes[start + 1] == quote
        and bytes[start + 2] == quote
    )
    var at = start + (3 if triple else 1)
    while at < len(bytes):
        if bytes[at] == 92:  # a backslash
            at += 2
            continue
        if bytes[at] == quote:
            if not triple:
                return at + 1
            if (
                at + 2 < len(bytes)
                and bytes[at + 1] == quote
                and bytes[at + 2] == quote
            ):
                return at + 3
        at += 1
    raise Error("a string does not end")


def statements(source: String) raises -> List[Statement]:
    """Split source into logical lines.

    Args:
        source: The text of a module.

    Returns:
        Its statements, in order. Blank lines and comments give none.

    Raises:
        Error: If a string or a bracket does not end.
    """
    var bytes = source.as_bytes()
    var size = len(bytes)
    var out = List[Statement]()
    var line = 1
    var at = 0
    while at < size:
        var line_start = at
        while at < size and bytes[at] == 32:
            at += 1
        if at < size and bytes[at] == 10:
            at += 1
            line += 1
            continue
        if at < size and bytes[at] == 35:  # a comment line
            while at < size and bytes[at] != 10:
                at += 1
            continue
        var item = Statement(line, at - line_start, line_start)
        var depth = 0
        while at < size:
            var byte = bytes[at]
            if byte == 10:
                line += 1
                at += 1
                if depth == 0:
                    line -= 1
                    break
            elif byte == 32 or byte == 9:
                at += 1
            elif byte == 92:  # a line continuation
                line += 1
                at += 2
            elif byte == 35:
                var start = at
                while at < size and bytes[at] != 10:
                    at += 1
                if "pragma: no branch" in String(source[byte=start:at]):
                    item.no_branch = True
            elif byte == 34 or byte == 39 or byte == 96:
                var end = _string_end(bytes, at)
                item.tokens.append(Token(at, end, depth))
                for index in range(at, end):
                    if bytes[index] == 10:
                        line += 1
                at = end
            elif _is_word(byte):
                var start = at
                while at < size and _is_word(bytes[at]):
                    at += 1
                # A prefix, as in r"...", belongs to its string.
                if (
                    at < size
                    and at - start <= 2
                    and (bytes[at] == 34 or bytes[at] == 39)
                ):
                    var end = _string_end(bytes, at)
                    for index in range(at, end):
                        if bytes[index] == 10:
                            line += 1
                    at = end
                item.tokens.append(Token(start, at, depth))
            else:
                if byte == 41 or byte == 93 or byte == 125:
                    depth -= 1
                item.tokens.append(Token(at, at + 1, depth))
                if byte == 40 or byte == 91 or byte == 123:
                    depth += 1
                at += 1
        if depth != 0:
            raise Error("line " + String(item.line) + ": a bracket is open")
        item.last_line = line
        item.next_line = at
        line += 1
        out.append(item^)
    return out^


def text_of(source: String, token: Token) -> String:
    """Return the text of a token.

    Args:
        source: The text of the module.
        token: The token.

    Returns:
        Its text.
    """
    return String(source[byte = token.start : token.end])


def is_block(source: String, item: Statement) -> Bool:
    """Return True for a header whose block is on the lines below it.

    Args:
        source: The text of the module.
        item: The statement.

    Returns:
        Whether its last token is a colon outside brackets.
    """
    ref last = item.tokens[len(item.tokens) - 1]
    return last.depth == 0 and text_of(source, last) == ":"


def is_executable(source: String, item: Statement) -> Bool:
    """Return True for a statement of a function that a test can execute.

    An `elif` header is not one: its decision records that it ran. A `try`
    header is not one: it only opens its block.

    Args:
        source: The text of the module.
        item: A statement inside a function.

    Returns:
        False for docstrings, decorators, imports, declarations, and the
        headers of functions, types and alternative blocks.
    """
    var word = text_of(source, item.tokens[0])
    if (
        word == "def"
        or word == "struct"
        or word == "trait"
        or word == "from"
        or word == "import"
        or word == "comptime"
        or word == "elif"
        or word == "else"
        or word == "try"
        or word == "except"
        or word == "finally"
        or word == "@"
        or word == "."
        or word.startswith('"')
        or word.startswith("'")
    ):
        return False
    if word == "var":
        for token in item.tokens:
            if token.depth == 0 and text_of(source, token) == "=":
                return True
        return False
    return True
