# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Masking MC/DC: which conditions changed a decision alone.

A condition needs two evaluations with different outcomes where its value
differs and no other condition differs. A condition that short-circuit
evaluation skipped in one of the two does not count as a difference.
"""

from coverage.runtime import MAX_OPERANDS, OUTCOME


def is_independent(vectors: List[UInt64], index: Int) -> Bool:
    """Return True when a condition has an independence pair.

    Args:
        vectors: The slots of the decision that hold a vector.
        index: The condition.

    Returns:
        Whether two of the vectors show that the condition alone changes the
        outcome.
    """
    var bit = UInt64(1) << UInt64(index)
    var operands = (UInt64(1) << MAX_OPERANDS) - 1
    for first in range(len(vectors)):
        for second in range(first + 1, len(vectors)):
            var changed = vectors[first] ^ vectors[second]
            if changed & OUTCOME == 0:
                continue
            var both = vectors[first] & vectors[second] & operands
            if (changed >> MAX_OPERANDS) & both == bit:
                return True
    return False
