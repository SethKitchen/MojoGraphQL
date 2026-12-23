# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of the tables that `gql_http3.huffman` and `gql_http3.qpack_static`
build at compile time. There is no upstream suite. Each builder runs again
here at run time, and gives the same table."""

from gql_http3.huffman import (
    _COUNT,
    _FAST,
    _FIRST,
    _OFFSET,
    _SORTED,
    _build_count,
    _build_fast,
    _build_first,
    _build_offset,
    _build_sorted,
)
from gql_http3.qpack_static import _NEXT, _SLOTS, _build_next, _build_slots
from std.testing import TestSuite, assert_equal


def test_the_huffman_tables() raises:
    var fast = _build_fast()
    var fast_table = materialize[_FAST]()
    for index in range(512):
        assert_equal(fast[index], fast_table[index])
    var symbols = _build_sorted()
    var symbol_table = materialize[_SORTED]()
    for index in range(257):
        assert_equal(symbols[index], symbol_table[index])
    var count = _build_count()
    var first = _build_first()
    var offset = _build_offset()
    var count_table = materialize[_COUNT]()
    var first_table = materialize[_FIRST]()
    var offset_table = materialize[_OFFSET]()
    for index in range(32):
        assert_equal(count[index], count_table[index])
        assert_equal(first[index], first_table[index])
        assert_equal(offset[index], offset_table[index])
    # RFC 7541 appendix B: 10 codes of 5 bits, and `0` has the first one.
    assert_equal(count[5], 10)
    assert_equal(symbols[0], UInt16(ord("0")))


def test_the_static_table_index() raises:
    var slots = _build_slots()
    var slot_table = materialize[_SLOTS]()
    for index in range(256):
        assert_equal(slots[index], slot_table[index])
    var next = _build_next()
    var next_table = materialize[_NEXT]()
    for index in range(99):
        assert_equal(next[index], next_table[index])
    # RFC 9204 appendix A: `:authority` is entry 0 alone, and `:path` is
    # entry 1 alone.
    assert_equal(next[0], -1)
    assert_equal(next[1], -1)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
