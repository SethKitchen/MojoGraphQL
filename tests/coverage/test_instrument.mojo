# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of the coverage scanner and instrumenter."""

from std.testing import TestSuite, assert_equal, assert_raises, assert_true

from coverage.instrument import Plan, instrument, open_records
from coverage.scanner import is_executable, statements

comptime HEADER = (
    "from coverage.runtime import (\n    _CovVector,\n    _cov_branch,\n"
    "    _cov_empty,\n    _cov_hit,\n)\n"
)


def check(source: String, expected: String, manifest: String) raises:
    """Compare the copy and the manifest of a module."""
    var plan = Plan()
    assert_equal(instrument("m.mojo", source, plan), HEADER + expected)
    assert_equal(plan.manifest, "M m.mojo\n" + manifest)


def test_statements_join_brackets_strings_and_continuations() raises:
    var source = String(
        '"""A\ndocstring."""\n\n# note\nx = f(\n    "a)#",  # (\n    r"\\"",\n'
        ")\ny = 1 + \\\n    2\n"
    )
    var items = statements(source)
    assert_equal(len(items), 3)
    assert_equal((items[0].line, items[0].last_line), (1, 2))
    assert_equal((items[1].line, items[1].last_line), (5, 8))
    assert_equal((items[2].line, items[2].last_line), (9, 10))


def test_statements_refuse_open_source() raises:
    with assert_raises(contains="string does not end"):
        _ = statements('x = "a')
    with assert_raises(contains="line 2: a bracket is open"):
        _ = statements("\nx = (1\n")


def test_executable_statements() raises:
    for line in [
        "return 1",
        "var x: Int = f(a=1)",
        "var x = 1",
        "pass",
        "with f() as g:",
        "x[a] = 1",
    ]:
        assert_true(is_executable(line, statements(line)[0]), line)
    for line in [
        "def f():",
        "struct A:",
        "trait A:",
        "from a import b",
        "import a",
        "comptime a = 1",
        "elif a:",
        "else:",
        "try:",
        "except e:",
        "finally:",
        "@inline",
        "...",
        '"""Doc."""',
        "'text'",
        "var x: Optional[Int]",
        "var x: F[a=1]",
    ]:
        assert_true(not is_executable(line, statements(line)[0]), line)


def test_lines_and_simple_decisions() raises:
    var plan = Plan()
    var copy = instrument(
        "m.mojo",
        (
            '"""Doc."""\nfrom a import b\n\ndef f(x: Int) -> Int:\n'
            '    """Doc."""\n    if x:\n        return 1\n    elif not x:\n'
            "        return 2\n    while True:\n        pass\n"
        ),
        plan,
    )
    assert_equal(
        copy,
        (
            '"""Doc."""\n'
            + HEADER
            + "from a import b\n\ndef f(x: Int) -> Int:\n"
            '    """Doc."""\n    _cov_hit(0)\n'
            "    if _cov_branch(1, Bool(x)):\n        _cov_hit(3)\n"
            "        return 1\n    elif _cov_branch(4, Bool(not x)):\n"
            "        _cov_hit(6)\n        return 2\n    _cov_hit(7)\n"
            "    while True:\n        _cov_hit(8)\n        pass\n"
        ),
    )
    assert_equal(
        plan.manifest,
        "M m.mojo\nL 0 6\nB 1 6\nL 3 7\nB 4 8\nL 6 9\nL 7 10\nL 8 11\n",
    )


def test_compound_decision_keeps_its_structure() raises:
    check(
        (
            "def f(a: Bool, b: Bool):\n    if (\n        a  # and\n"
            "        and not (b or (a, b)[0])\n    ):\n        pass\n"
        ),
        (
            "def f(a: Bool, b: Bool):\n    _cov_hit(0)\n"
            "    var _cov_vector = _CovVector()\n"
            "    if _cov_vector.start() and _cov_vector.end(1, 4194304, 8, (\n"
            "        _cov_vector.operand(3, 0, Bool(a))  # and\n"
            "        and not (_cov_vector.operand(5, 1, Bool(b)) or"
            " _cov_vector.operand(7, 2, Bool((a, b)[0])))\n    )):\n"
            "        _cov_hit(9)\n        pass\n"
        ),
        "L 0 2\nD 1 2 4194304 8 3\nC 3 2 a\nC 5 2 b\nC 7 2 (a, b)[0]\nL 9 6\n",
    )


def test_a_conditional_expression_is_one_condition() raises:
    var plan = Plan()
    var copy = instrument(
        "m.mojo", "def f():\n    if (a and b) if c else d:\n        g()\n", plan
    )
    assert_true("if _cov_branch(1, Bool((a and b) if c else d)):" in copy)
    copy = instrument("m.mojo", "def f():\n    if (a, b):\n        g()\n", plan)
    assert_true("Bool((a, b))" in copy)


def test_loops() raises:
    check(
        (
            "def f():\n    for a in x:\n        for b in a:\n"
            "            g()\n    for c in x:  # pragma: no branch\n"
            "        g()\n    h()\n"
        ),
        (
            "def f():\n    _cov_hit(0)\n    var _cov_ran_1 = False\n"
            "    for a in x:\n        _cov_ran_1 = True\n"
            "        _cov_hit(1)\n        _cov_hit(3)\n"
            "        var _cov_ran_4 = False\n        for b in a:\n"
            "            _cov_ran_4 = True\n            _cov_hit(4)\n"
            "            _cov_hit(6)\n            g()\n"
            "        _cov_empty(5, _cov_ran_4)\n"
            "    _cov_empty(2, _cov_ran_1)\n    _cov_hit(7)\n"
            "    var _cov_ran_8 = False\n"
            "    for c in x:  # pragma: no branch\n"
            "        _cov_ran_8 = True\n        _cov_hit(8)\n"
            "        _cov_hit(10)\n        g()\n    _cov_hit(11)\n    h()\n"
        ),
        (
            "L 0 2\nF 1 2 2\nL 3 3\nF 4 3 2\nL 6 4\nL 7 5\nF 8 5 1\nL 10 6\nL"
            " 11 7\n"
        ),
    )


def _lines(source: String, macos: Bool) raises -> String:
    """Return the measured lines of a module on one system."""
    var plan = Plan()
    _ = instrument("m.mojo", source, plan, macos)
    var out = String()
    for record in plan.manifest.split("\n"):
        if record.startswith("L ") or record.startswith("B "):
            var fields = record.split(" ")
            out += String(fields[2]) + " "
    return out


def test_code_for_another_system() raises:
    var branches = String(
        "def f():\n    comptime if _MACOS:\n        if a:\n"
        "            g()\n    else:\n        h()\n    i()\n"
    )
    assert_equal(_lines(branches, True), "3 3 4 7 ")
    assert_equal(_lines(branches, False), "6 7 ")
    var negated = branches.replace("_MACOS", "not CompilationTarget.is_macos()")
    assert_equal(_lines(negated, True), "6 7 ")
    assert_equal(_lines(negated, False), "3 3 4 7 ")
    var function = String(
        'def f():\n    """Doc."""\n    comptime assert _MACOS\n    g()\n\n'
        "def h():\n    i()\n"
    )
    assert_equal(_lines(function, True), "4 7 ")
    assert_equal(_lines(function, False), "7 ")
    # Another condition, and an `else` of a normal `if`, are measured.
    var other = String(
        "def f():\n    comptime if typed:\n        g()\n    else:\n"
        "        h()\n    if a:\n        g()\n    else:\n        h()\n"
    )
    assert_equal(_lines(other, True), "3 5 6 6 7 9 ")
    assert_equal(_lines(other, False), "3 5 6 6 7 9 ")


def test_forms_that_the_tool_refuses() raises:
    var plan = Plan()
    with assert_raises(contains="m.mojo:2: put the block on new lines"):
        _ = instrument("m.mojo", "def f():\n    if a: g()\n", plan)
    with assert_raises(contains="line 2: a loop has an `else`"):
        _ = instrument(
            "m.mojo",
            "def f():\n    for a in b:\n        g()\n    else:\n        g()\n",
            plan,
        )
    with assert_raises(contains="line 2: a decision has too many conditions"):
        _ = instrument(
            "m.mojo",
            "def f():\n    if a" + String(" or a") * 30 + ":\n        g()\n",
            plan,
        )
    with assert_raises(contains="has no `def main() raises:`"):
        _ = open_records("def f():\n    pass\n")


def test_open_records() raises:
    assert_equal(
        open_records("x\ndef main() raises:\n    f()\n"),
        (
            "x\ndef main() raises:\n    from coverage.runtime import _cov_open"
            "\n\n    _cov_open()\n    f()\n"
        ),
    )


def main() raises:
    """Run every test in this module.

    Raises:
        Error: If any test fails.
    """
    TestSuite.discover_tests[__functions_in_module()]().run()
