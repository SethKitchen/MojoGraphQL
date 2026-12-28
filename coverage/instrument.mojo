# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Write the instrumented copy of a module, and list what it measures."""

from std.sys import CompilationTarget

from coverage.runtime import MAX_OPERANDS
from coverage.scanner import (
    Statement,
    Token,
    is_block,
    is_executable,
    statements,
    text_of,
)

comptime TABLES = 1 << 22
"""The byte where the vector tables start in the record file."""

comptime MAX_SLOTS = 256
"""The most slots in the vector table of one decision."""


struct Plan(Movable):
    """The places in the record file, and the manifest, of one run."""

    var next_outcome: Int
    """The next free outcome byte."""
    var next_table: Int
    """The next free byte of the vector tables."""
    var manifest: String
    """One line for each measured item."""

    def __init__(out self):
        """Start with nothing measured."""
        self.next_outcome = 0
        self.next_table = TABLES
        self.manifest = String()

    def outcomes(mut self, count: Int) raises -> Int:
        """Reserve outcome bytes.

        Args:
            count: How many.

        Returns:
            The first one.

        Raises:
            Error: If the outcome part of the file is full.
        """
        var first = self.next_outcome
        self.next_outcome += count
        if self.next_outcome > TABLES:
            raise Error("too many probes; make TABLES larger")
        return first


@fieldwise_init
struct _Insert(Copyable, Movable):
    """Text to put in the copy."""

    var at: Int
    """The byte of the original that it goes before."""
    var text: String
    """The text."""


struct _Copy(Movable):
    """The insertions of one module."""

    var inserts: List[_Insert]
    """Text to insert; two at one byte stay in the order they were added."""

    def __init__(out self):
        """Start with no insertions."""
        self.inserts = List[_Insert]()

    def add(mut self, at: Int, var text: String):
        """Insert text.

        Args:
            at: The byte of the original that it goes before.
            text: The text.
        """
        var index = len(self.inserts)
        while index > 0 and self.inserts[index - 1].at > at:
            index -= 1
        self.inserts.insert(index, _Insert(at, text^))

    def write(self, source: String) -> String:
        """Return the copy.

        Args:
            source: The original text.

        Returns:
            The text with the insertions.
        """
        var out = String(capacity_bytes=source.byte_length() * 2)
        var at = 0
        for insert in self.inserts:
            out += source[byte = at : insert.at]
            out += insert.text
            at = insert.at
        out += source[byte=at:]
        return out^


@fieldwise_init
struct Operand(Copyable, ImplicitlyCopyable, Movable):
    """One condition of a decision."""

    var start: Int
    """The first byte."""
    var end: Int
    """The byte after the last one."""


def _split(
    source: String, tokens: List[Token], first: Int, last: Int, word: String
) -> List[Int]:
    """Return the positions of an operator at the depth of an expression."""
    var out = List[Int]()
    var depth = tokens[first].depth
    for index in range(first, last):
        if (
            tokens[index].depth == depth
            and text_of(source, tokens[index]) == word
        ):
            out.append(index)
    return out^


def operands(
    source: String,
    tokens: List[Token],
    first: Int,
    last: Int,
    mut out: List[Operand],
):
    """Find the conditions of an expression: what `and`, `or`, `not` and
    their parentheses join.

    Args:
        source: The text of the module.
        tokens: The tokens of the statement.
        first: The first token of the expression.
        last: The token after the last one.
        out: Receives the conditions, in the order they are evaluated.
    """
    var conditional = _split(source, tokens, first, last, "if")
    for operator in ["or", "and"]:
        if conditional:
            break
        var found = _split(source, tokens, first, last, operator)
        if not found:
            continue
        found.append(last)
        var start = first
        for end in found:
            operands(source, tokens, start, end, out)
            start = end + 1
        return
    if not conditional:
        if text_of(source, tokens[first]) == "not":
            operands(source, tokens, first + 1, last, out)
            return
        # Parentheses around the whole expression; a comma makes a tuple.
        if text_of(source, tokens[first]) == "(" and last - first > 2:
            var close = first + 1
            while tokens[close].depth > tokens[first].depth:
                close += 1
            if close == last - 1 and not _split(
                source, tokens, first + 1, close, ","
            ):
                operands(source, tokens, first + 1, close, out)
                return
    out.append(Operand(tokens[first].start, tokens[last - 1].end))


def _one_line(source: String, start: Int, end: Int) -> String:
    """Return an expression on one line, for the report."""
    var out = String()
    for part in String(source[byte=start:end]).split():
        if out:
            out += " "
        out += part
    return out^


def _measure_decision(
    source: String, item: Statement, mut copy: _Copy, mut plan: Plan
) raises -> Bool:
    """Wrap the decision of an `if`, `elif` or `while` header.

    Returns:
        Whether the decision is compound, so its function needs a vector.
    """
    var last = len(item.tokens) - 1
    var start = item.tokens[1].start
    var end = item.tokens[last - 1].end
    if last == 2 and text_of(source, item.tokens[1]) == "True":
        return False
    var found = List[Operand]()
    operands(source, item.tokens, 1, last, found)
    var outcome = plan.outcomes(2)
    if len(found) == 1:
        copy.add(start, "_cov_branch(" + String(outcome) + ", Bool(")
        copy.add(end, "))")
        plan.manifest += "B " + String(outcome) + " " + String(item.line) + "\n"
        return False
    if len(found) > MAX_OPERANDS:
        raise Error(
            "line " + String(item.line) + ": a decision has too many conditions"
        )
    var slots = min(MAX_SLOTS, 1 << len(found))
    var table = plan.next_table
    plan.next_table += slots * 8
    copy.add(
        start,
        "_cov_vector.start() and _cov_vector.end("
        + String(outcome)
        + ", "
        + String(table)
        + ", "
        + String(slots)
        + ", ",
    )
    plan.manifest += (
        "D "
        + String(outcome)
        + " "
        + String(item.line)
        + " "
        + String(table)
        + " "
        + String(slots)
        + " "
        + String(len(found))
        + "\n"
    )
    for index in range(len(found)):
        var place = plan.outcomes(2)
        copy.add(
            found[index].start,
            "_cov_vector.operand("
            + String(place)
            + ", "
            + String(index)
            + ", Bool(",
        )
        copy.add(found[index].end, "))")
        plan.manifest += (
            "C "
            + String(place)
            + " "
            + String(item.line)
            + " "
            + _one_line(source, found[index].start, found[index].end)
            + "\n"
        )
    copy.add(end, ")")
    return True


def _owner(
    source: String, items: List[Statement], parents: List[Int], index: Int
) -> Int:
    """Return the function that a statement is directly in, or -1."""
    var parent = parents[index]
    while parent >= 0:
        var word = text_of(source, items[parent].tokens[0])
        if word == "def":
            return parent
        if word == "struct" or word == "trait":
            return -1
        parent = parents[parent]
    return -1


@fieldwise_init
struct _Loop(Copyable, ImplicitlyCopyable, Movable):
    """A `for` loop whose block is not at its end."""

    var header: Int
    """Its statement."""
    var place: Int
    """The byte of its first outcome."""


def _close_loops(
    source: String,
    items: List[Statement],
    index: Int,
    mut loops: List[_Loop],
    mut copy: _Copy,
) raises:
    """Add the "sequence was empty" probe after each loop that ends before a
    statement, the inner loop first."""
    while loops:
        var loop = loops[len(loops) - 1]
        ref header = items[loop.header]
        if index < len(items):
            if items[index].indent > header.indent:
                return
            if (
                items[index].indent == header.indent
                and text_of(source, items[index].tokens[0]) == "else"
            ):
                raise Error(
                    "line " + String(header.line) + ": a loop has an `else`"
                )
        copy.add(
            items[index - 1].next_line,
            String(" ") * header.indent
            + "_cov_empty("
            + String(loop.place + 1)
            + ", _cov_ran_"
            + String(loop.place)
            + ")\n",
        )
        _ = loops.pop()


def _after_docstring(source: String, items: List[Statement], at: Int) -> Int:
    """Return the first statement of a block that is not its docstring."""
    if text_of(source, items[at].tokens[0]).startswith('"'):
        return at + 1
    return at


def _system(source: String, item: Statement, word: String) -> Int:
    """Return the system that a `comptime if` or `comptime assert` selects.

    Args:
        source: The text of the module.
        item: The statement.
        word: `if` or `assert`.

    Returns:
        1 for macOS, 0 for the other systems, and -1 for another statement.
    """
    var text = String()
    for token in item.tokens:
        var part = text_of(source, token)
        if part != ":":
            text += part + " "
    var start = "comptime " + word + " "
    for name in ["_MACOS ", "CompilationTarget . is_macos ( ) "]:
        if text == start + name:
            return 1
        if text == start + "not " + name:
            return 0
    return -1


def _not_compiled(
    source: String, items: List[Statement], parents: List[Int], macos: Bool
) -> List[Bool]:
    """Find the statements that are for another system.

    They are the block of a `comptime if` for that system, the `else` block
    of one for this system, and a function that starts with a `comptime
    assert` for that system. The compiler leaves them out, so no test can
    run them here.

    Args:
        source: The text of the module.
        items: Its statements.
        parents: The header that each statement is under, or -1.
        macos: Whether this system is macOS.

    Returns:
        For each statement, whether the compiler leaves it out.
    """
    var out = List[Bool](length=len(items), fill=False)
    # For each header, whether its block is left out.
    var blocks = List[Bool](length=len(items), fill=False)
    for index in range(len(items)):
        var parent = parents[index]
        if parent >= 0 and blocks[parent]:
            out[index] = True
            blocks[index] = True
            continue
        var word = text_of(source, items[index].tokens[0])
        if word == "def" and is_block(source, items[index]):
            var first = _after_docstring(source, items, index + 1)
            if first < len(items) and parents[first] == index:
                var system = _system(source, items[first], "assert")
                blocks[index] = system >= 0 and system != Int(macos)
        elif word == "comptime":
            var system = _system(source, items[index], "if")
            blocks[index] = system >= 0 and system != Int(macos)
        elif word == "else":
            var header = index - 1
            while items[header].indent > items[index].indent:
                header -= 1
            blocks[index] = _system(source, items[header], "if") == Int(macos)
    return out^


def instrument(
    path: String,
    source: String,
    mut plan: Plan,
    macos: Bool = CompilationTarget.is_macos(),
) raises -> String:
    """Add the probes to a module, and its items to the manifest.

    Args:
        path: Its path, for the report.
        source: Its text.
        plan: The places and the manifest of the run.
        macos: Whether to measure the code for macOS, and not the code for
            the other systems.

    Returns:
        The instrumented text.

    Raises:
        Error: If the module has a form that the tool cannot measure.
    """
    var items = statements(source)
    var parents = List[Int]()
    var open = List[Int]()
    for index in range(len(items)):
        while open and items[open[len(open) - 1]].indent >= items[index].indent:
            _ = open.pop()
        parents.append(open[len(open) - 1] if open else -1)
        if is_block(source, items[index]):
            open.append(index)

    var left_out = _not_compiled(source, items, parents, macos)
    var copy = _Copy()
    var needs_vector = List[Bool](length=len(items), fill=False)
    var loops = List[_Loop]()
    plan.manifest += "M " + path + "\n"
    for index in range(len(items)):
        ref item = items[index]
        _close_loops(source, items, index, loops, copy)
        var owner = _owner(source, items, parents, index)
        if owner < 0 or left_out[index]:
            continue
        var pad = String(" ") * item.indent
        var word = text_of(source, item.tokens[0])
        if is_executable(source, item):
            var place = plan.outcomes(1)
            copy.add(item.line_start, pad + "_cov_hit(" + String(place) + ")\n")
            plan.manifest += (
                "L " + String(place) + " " + String(item.line) + "\n"
            )
        if (
            word != "if"
            and word != "elif"
            and word != "while"
            and word != "for"
        ):
            continue
        if not is_block(source, item):
            raise Error(
                path + ":" + String(item.line) + ": put the block on new lines"
            )
        if word != "for":
            if _measure_decision(source, item, copy, plan):
                needs_vector[owner] = True
            continue
        var place = plan.outcomes(2)
        plan.manifest += (
            "F "
            + String(place)
            + " "
            + String(item.line)
            + (" 1\n" if item.no_branch else " 2\n")
        )
        var ran = "_cov_ran_" + String(place)
        copy.add(item.line_start, pad + "var " + ran + " = False\n")
        ref body = items[index + 1]
        copy.add(
            body.line_start,
            String(" ") * body.indent
            + ran
            + " = True\n"
            + String(" ") * body.indent
            + "_cov_hit("
            + String(place)
            + ")\n",
        )
        if not item.no_branch:
            loops.append(_Loop(index, place))
    _close_loops(source, items, len(items), loops, copy)

    for index in range(len(items)):
        if needs_vector[index]:
            ref first = items[_after_docstring(source, items, index + 1)]
            copy.add(
                first.line_start,
                String(" ") * first.indent + "var _cov_vector = _CovVector()\n",
            )
    copy.add(
        items[_after_docstring(source, items, 0)].line_start,
        (
            "from coverage.runtime import (\n    _CovVector,\n   "
            " _cov_branch,\n    _cov_empty,\n    _cov_hit,\n)\n"
        ),
    )
    return copy.write(source)


def open_records(source: String) raises -> String:
    """Make a test suite open the record file first.

    Args:
        source: The text of the suite.

    Returns:
        The text with the call at the start of `main`.

    Raises:
        Error: If the suite has no `main`.
    """
    comptime MAIN = "\ndef main() raises:\n"
    if MAIN not in source:
        raise Error("a suite has no `def main() raises:`")
    return source.replace(
        MAIN,
        MAIN
        + "    from coverage.runtime import _cov_open\n\n    _cov_open()\n",
    )
