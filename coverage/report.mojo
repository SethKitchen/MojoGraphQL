# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Read the manifest and the record file, and report what was not covered."""

from coverage.mcdc import is_independent
from coverage.runtime import ENTRY


struct Counts(Copyable, Movable):
    """The covered and the measured items of a module, or of the run."""

    var lines: Int
    """Lines that ran."""
    var all_lines: Int
    """Executable lines."""
    var branches: Int
    """Outcomes of decisions and conditions that were seen."""
    var all_branches: Int
    """Outcomes of decisions and conditions."""
    var pairs: Int
    """Conditions with an independence pair."""
    var all_pairs: Int
    """Conditions of compound decisions."""

    def __init__(out self):
        """Start at zero."""
        self.lines = 0
        self.all_lines = 0
        self.branches = 0
        self.all_branches = 0
        self.pairs = 0
        self.all_pairs = 0

    def add(mut self, other: Self):
        """Add the counts of a module.

        Args:
            other: The counts.
        """
        self.lines += other.lines
        self.all_lines += other.all_lines
        self.branches += other.branches
        self.all_branches += other.all_branches
        self.pairs += other.pairs
        self.all_pairs += other.all_pairs

    def is_complete(self) -> Bool:
        """Return True when every item is covered.

        Returns:
            Whether nothing is missing.
        """
        return (
            self.lines == self.all_lines
            and self.branches == self.all_branches
            and self.pairs == self.all_pairs
        )

    def text(self) -> String:
        """Return the counts for one line of the report.

        Returns:
            Lines, branches and MC/DC.
        """
        return (
            "lines "
            + _share(self.lines, self.all_lines)
            + "  branches "
            + _share(self.branches, self.all_branches)
            + "  MC/DC "
            + _share(self.pairs, self.all_pairs)
        )


def _share(part: Int, whole: Int) -> String:
    """Return `part/whole (percent)`. Only a complete share shows 100%."""
    var tenths = 1000 if part == whole else min(999, part * 1000 // whole)
    return (
        String(part)
        + "/"
        + String(whole)
        + " ("
        + String(tenths // 10)
        + "."
        + String(tenths % 10)
        + "%)"
    )


def _slot(records: List[UInt8], at: Int) -> UInt64:
    """Read one little-endian slot of a vector table."""
    var out = UInt64(0)
    for index in range(7, -1, -1):
        out = (out << 8) | UInt64(records[at + index])
    return out


struct Report(Movable):
    """The report of a run."""

    var text: String
    """The lines to print."""
    var total: Counts
    """The counts of every module."""

    def __init__(out self, manifest: String, records: List[UInt8]) raises:
        """Measure a run.

        Args:
            manifest: The manifest that the instrumenter wrote.
            records: The bytes of the record file.

        Raises:
            Error: If the manifest is not valid.
        """
        self.text = String()
        self.total = Counts()
        var module = String()
        var counts = Counts()
        var gaps = String()
        var vectors = List[UInt64]()
        var condition = 0
        for line in manifest.splitlines():
            var parts = line.split(" ", 3)
            if parts[0] == "M":
                self._module(module, counts, gaps)
                module = String(parts[1])
                counts = Counts()
                gaps = String()
                continue
            var place = Int(parts[1])
            var at = "  " + module + ":" + String(parts[2]) + " "
            if parts[0] == "L":
                counts.all_lines += 1
                if records[place]:
                    counts.lines += 1
                else:
                    gaps += at + "never executed\n"
                continue
            if parts[0] == "F":
                var outcomes = Int(parts[3])
                counts.all_branches += outcomes
                if records[place]:
                    counts.branches += 1
                else:
                    gaps += at + "loop body never ran\n"
                if outcomes == 2:
                    if records[place + 1]:
                        counts.branches += 1
                    else:
                        gaps += at + "loop sequence was never empty\n"
                continue
            var what = String("decision")
            if parts[0] == "D":
                vectors.clear()
                condition = 0
                var rest = parts[3].split(" ")
                for index in range(Int(rest[1])):
                    var slot = _slot(records, Int(rest[0]) + index * 8)
                    if slot & ENTRY != 0:
                        vectors.append(slot)
            elif parts[0] == "C":
                what = "`" + String(parts[3]) + "`"
            counts.all_branches += 2
            if records[place]:
                counts.branches += 1
            else:
                gaps += at + what + " never evaluated True\n"
            if records[place + 1]:
                counts.branches += 1
            else:
                gaps += at + what + " never evaluated False\n"
            if parts[0] == "C":
                counts.all_pairs += 1
                if is_independent(vectors, condition):
                    counts.pairs += 1
                else:
                    gaps += at + what + " has no MC-DC independence pair\n"
                condition += 1
        self._module(module, counts, gaps)
        self.text += "TOTAL  " + self.total.text() + "\n"

    def _module(mut self, module: String, counts: Counts, gaps: String):
        """Add a module to the text and to the total."""
        if not module:
            return
        self.total.add(counts)
        self.text += module + "  " + counts.text() + "\n" + gaps
