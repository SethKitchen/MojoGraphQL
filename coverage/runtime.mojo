# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The probes that the instrumented copies call.

All the suites of one run share one record file, `hits.bin`. `_cov_open` maps
it at a fixed address, so a probe is one store and needs no global state. The
kernel joins the writes of every thread, of every suite that runs at the same
time, and of a child process.

The file has two parts, and the manifest gives the place of each item:

- one byte for each outcome: 1 when it was seen;
- a table of 8-byte slots for each compound decision. A slot holds one
  vector: which operands were evaluated, their values, and the outcome.

A probe that runs before `_cov_open` stops the program with a segmentation
fault, so missing data cannot pass. A probe does nothing in the compile-time
interpreter: a function that only a `comptime` expression calls is not
covered.
"""

from std.atomic import Atomic
from std.ffi import external_call
from std.os import getenv

comptime BASE = 0x2000_0000_0000
"""The address of the record file in the memory of each suite."""

comptime MAX_OPERANDS = 30
"""The most operands that one decision can have: a slot has 64 bits."""

comptime ENTRY = UInt64(1) << 63
"""The bit of a slot that holds a vector."""

comptime OUTCOME = UInt64(1) << 62
"""The bit of a slot whose decision was True."""

comptime _Byte = Pointer[UInt8, MutUntrackedOrigin]
comptime _Slot = Pointer[UInt64, MutUntrackedOrigin]


def _cov_open() raises:
    """Map the record file that `COV_HITS` names.

    Raises:
        Error: If the variable is not set, or the file cannot be mapped.
    """
    var path = getenv("COV_HITS")
    var size = getenv("COV_SIZE")
    if not path or not size:
        raise Error("COV_HITS and COV_SIZE must be set; run `make coverage`")
    var mode = String("r+")
    var file = external_call["fopen", Int](
        path.as_c_string_span(), mode.as_c_string_span()
    )
    if file == 0:
        raise Error("cannot open " + path)
    # PROT_READ | PROT_WRITE; MAP_SHARED | MAP_FIXED.
    var address = external_call["mmap", Int](
        BASE,
        Int(size),
        Int32(3),
        Int32(0x11),
        external_call["fileno", Int32](file),
        0,
    )
    _ = external_call["fclose", Int32](file)
    if address != BASE:
        raise Error("cannot map " + path)


@always_inline
def _cov_hit(offset: Int):
    """Record one outcome.

    Args:
        offset: The byte of the outcome in the record file.
    """
    if __is_run_in_comptime_interpreter:
        return
    _Byte(unsafe_from_address=BASE + offset)[] = 1


@always_inline
def _cov_branch(offset: Int, value: Bool) -> Bool:
    """Record the outcome of a decision or a condition.

    Args:
        offset: The byte of the True outcome; the next byte is False.
        value: The outcome.

    Returns:
        The outcome, unchanged.
    """
    _cov_hit(offset + (0 if value else 1))
    return value


@always_inline
def _cov_empty(offset: Int, ran: Bool):
    """Record that a `for` loop ended and its body never ran.

    Args:
        offset: The byte of the "sequence was empty" outcome.
        ran: Whether the body ran.
    """
    if not ran:
        _cov_hit(offset)


struct _CovVector(Copyable, Movable):
    """The operand values of the compound decision that a function call is
    evaluating. Each call has its own, so recursion and threads do not mix
    their vectors."""

    var seen: UInt64
    """A bit for each operand that was evaluated."""
    var values: UInt64
    """The value of each operand that was evaluated."""

    @always_inline
    def __init__(out self):
        """Start with no operand."""
        self.seen = 0
        self.values = 0

    @always_inline
    def start(mut self) -> Bool:
        """Forget the operands of the previous evaluation.

        Returns:
            True, so that `and` can join it to the decision.
        """
        self.seen = 0
        self.values = 0
        return True

    @always_inline
    def operand(mut self, offset: Int, index: Int, value: Bool) -> Bool:
        """Record one operand.

        Args:
            offset: The byte of its True outcome.
            index: Its position in the decision.
            value: Its value.

        Returns:
            The value, unchanged.
        """
        self.seen |= UInt64(1) << UInt64(index)
        if value:
            self.values |= UInt64(1) << UInt64(index)
        return _cov_branch(offset, value)

    @no_inline
    def save(self, table: Int, slots: Int, outcome: Bool):
        """Put the vector in the table of its decision.

        A full table drops the vector. That can only hide coverage: the
        report never shows an independence pair that was not seen.

        Args:
            table: The byte where the table starts.
            slots: The slots in the table, a power of two.
            outcome: The outcome of the decision.
        """
        if __is_run_in_comptime_interpreter:
            return
        var entry = ENTRY | self.seen | (self.values << MAX_OPERANDS)
        if outcome:
            entry |= OUTCOME
        var at = Int((entry * 0x9E37_79B9_7F4A_7C15) >> 40)
        for step in range(slots):
            var slot = _Slot(
                unsafe_from_address=BASE
                + table
                + ((at + step) & (slots - 1)) * 8
            )
            var held = slot[]
            if held == 0:
                # Another thread or suite can take the slot first.
                if Atomic.compare_exchange(slot, held, entry):
                    return
            if held == entry:
                return

    @always_inline
    def end(self, offset: Int, table: Int, slots: Int, outcome: Bool) -> Bool:
        """Record the outcome and the vector of a compound decision.

        Args:
            offset: The byte of the True outcome.
            table: The byte where the vector table starts.
            slots: The slots in the table.
            outcome: The outcome.

        Returns:
            The outcome, unchanged.
        """
        self.save(table, slots, outcome)
        return _cov_branch(offset, outcome)
