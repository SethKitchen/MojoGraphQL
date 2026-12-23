# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Operations that repeat fields and fragments many times, for the tests of
the selection limits and of `@private`. From the helpers of the upstream tests
in `src/operations/private_fields.rs` and `src/operations/operation.rs`.
"""


def fragment_chain(depth: Int, leaf: String) -> String:
    """Return `depth` fragments, each of which spreads the next one.

    Args:
        depth: The number of fragments before the last one.
        leaf: The selections of the last fragment.

    Returns:
        The operation `Q` and its fragments.
    """
    var out = String("query Q { ...F0 }")
    var index = 0
    while index < depth:
        out += " fragment F" + String(index) + " on Query { ...F"
        index += 1
        out += String(index) + " }"
    return out + " fragment F" + String(depth) + " on Query { " + leaf + " }"


def fragment_fan_out(
    depth: Int,
    leaf: String,
    left: String = "l { ",
    right: String = "r { ",
    close: String = " }",
) -> String:
    """Return `depth` fragments, each of which spreads the next one two
    times.

    Args:
        depth: The number of fragments before the last one.
        leaf: The selections of the last fragment.
        left: The text before the first spread.
        right: The text before the second spread.
        close: The text after each spread.

    Returns:
        The operation `Q` and its fragments.
    """
    var out = String("query Q { ...F0 }")
    var index = 0
    while index < depth:
        out += " fragment F" + String(index) + " on T { "
        index += 1
        var spread = "...F" + String(index) + close + " "
        out += left + spread + right + spread + "}"
    return out + " fragment F" + String(depth) + " on T { " + leaf + " }"


def nested(
    levels: Int, open: String, close: String, leaf: String = "secret"
) -> String:
    """Return an operation with selection sets in each other.

    Args:
        levels: The number of levels.
        open: The text that opens a level.
        close: The text that closes a level.
        leaf: The selections of the innermost level.

    Returns:
        The operation `Q`.
    """
    return "query Q { " + open * levels + leaf + " " + close * levels + "}"
