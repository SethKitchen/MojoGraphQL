# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of the coverage MC/DC analysis and report."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from coverage.mcdc import is_independent
from coverage.report import Report
from coverage.runtime import ENTRY, MAX_OPERANDS, OUTCOME


def vector(seen: UInt64, values: UInt64, outcome: Bool) -> UInt64:
    """Return the slot of a vector."""
    var out = ENTRY | seen | (values << MAX_OPERANDS)
    return out | OUTCOME if outcome else out


def test_a_pair_shows_independence() raises:
    # a and b
    var both = vector(0b11, 0b11, True)
    var only_a = vector(0b11, 0b01, False)
    var not_a = vector(0b01, 0b00, False)
    assert_true(is_independent([both, not_a], 0))
    assert_false(is_independent([both, not_a], 1))
    assert_true(is_independent([both, only_a], 1))
    assert_false(is_independent([both, only_a], 0))
    assert_false(is_independent([only_a, not_a], 0))
    assert_false(is_independent([both], 0))


def test_two_changes_are_not_independence() raises:
    # (a and b) or c, with a and c changed together.
    var first = vector(0b011, 0b011, True)
    var second = vector(0b111, 0b001, False)
    var third = vector(0b101, 0b100, True)
    var fourth = vector(0b111, 0b000, False)
    assert_true(is_independent([first, second], 1))
    assert_false(is_independent([first, fourth], 0))
    assert_false(is_independent([second, third], 0))


def records(set: List[Int], slots: List[UInt64]) -> List[UInt8]:
    """Return record bytes: 64 outcomes and then the slots."""
    var out = List[UInt8](length=64 + len(slots) * 8, fill=0)
    for place in set:
        out[place] = 1
    for index in range(len(slots)):
        for byte in range(8):
            out[64 + index * 8 + byte] = UInt8(
                (slots[index] >> UInt64(byte * 8)) & 255
            )
    return out^


comptime MANIFEST = (
    "M a.mojo\nL 0 1\nB 1 2\nF 3 3 2\nF 5 4 1\nD 7 5 64 4 2\nC 9 5 a\n"
    "C 11 5 b == 1\nM b.mojo\n"
)


def test_a_complete_run() raises:
    var slots: List[UInt64] = [
        vector(0b11, 0b11, True),
        UInt64(0),
        vector(0b11, 0b01, False),
        vector(0b01, 0b00, False),
    ]
    var report = Report(
        MANIFEST, records([0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12], slots)
    )
    assert_true(report.total.is_complete())
    assert_equal(
        report.text,
        (
            "a.mojo  lines 1/1 (100.0%)  branches 11/11 (100.0%)  MC/DC 2/2"
            " (100.0%)\nb.mojo  lines 0/0 (100.0%)  branches 0/0 (100.0%) "
            " MC/DC 0/0 (100.0%)\nTOTAL  lines 1/1 (100.0%)  branches 11/11"
            " (100.0%)  MC/DC 2/2 (100.0%)\n"
        ),
    )


def test_an_empty_run() raises:
    var report = Report(MANIFEST, records([], [0, 0, 0, 0]))
    assert_false(report.total.is_complete())
    assert_equal(
        report.text,
        (
            "a.mojo  lines 0/1 (0.0%)  branches 0/11 (0.0%)  MC/DC 0/2 (0.0%)\n"
            "  a.mojo:1 never executed\n"
            "  a.mojo:2 decision never evaluated True\n"
            "  a.mojo:2 decision never evaluated False\n"
            "  a.mojo:3 loop body never ran\n"
            "  a.mojo:3 loop sequence was never empty\n"
            "  a.mojo:4 loop body never ran\n"
            "  a.mojo:5 decision never evaluated True\n"
            "  a.mojo:5 decision never evaluated False\n"
            "  a.mojo:5 `a` never evaluated True\n"
            "  a.mojo:5 `a` never evaluated False\n"
            "  a.mojo:5 `a` has no MC-DC independence pair\n"
            "  a.mojo:5 `b == 1` never evaluated True\n"
            "  a.mojo:5 `b == 1` never evaluated False\n"
            "  a.mojo:5 `b == 1` has no MC-DC independence pair\n"
            "b.mojo  lines 0/0 (100.0%)  branches 0/0 (100.0%)  MC/DC 0/0"
            " (100.0%)\n"
            "TOTAL  lines 0/1 (0.0%)  branches 0/11 (0.0%)  MC/DC 0/2 (0.0%)\n"
        ),
    )


def main() raises:
    """Run every test in this module.

    Raises:
        Error: If any test fails.
    """
    TestSuite.discover_tests[__functions_in_module()]().run()
