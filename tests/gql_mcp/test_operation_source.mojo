# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `gql_mcp.operation_source`.

`test_deduplication_of_overlapping_paths` is ported from Apollo MCP Server
2.4.0 (4f4e239) `crates/apollo-mcp-server/src/operations/operation_source.rs`.
Its manifest tests and the collection tests of `operations/raw_operation.rs`
are phase 2, with those sources.
"""

from std.os import makedirs, remove, rmdir, listdir
from std.ffi import external_call
from std.sys import CompilationTarget
from std.time import perf_counter_ns
from gql_mcp.operation_source import load_operations
from std.testing import TestSuite, assert_equal, assert_false, assert_true


comptime _RLIMIT_NOFILE = Int32(8 if CompilationTarget.is_macos() else 7)
"""The number of the limit of open files."""


def _directory(name: String) raises -> String:
    var path = "/tmp/gql_mcp_source_" + name + "_" + String(perf_counter_ns())
    makedirs(path)
    return path^


def _clean(directory: String) raises:
    for name in listdir(directory):
        remove(directory + "/" + name)
    rmdir(directory)


def _write(path: String, text: String) raises:
    with open(path, "w") as file:
        file.write(text)


def test_deduplication_of_overlapping_paths() raises:
    var directory = _directory("dedup")
    var file = directory + "/TestOperation.graphql"
    _write(file, "query TestOperation { __typename }\n")
    var paths = List[String]()
    paths.append(directory)
    paths.append(file)
    var operations = load_operations(paths)
    assert_equal(len(operations), 1)
    assert_true(
        operations[0].source_path.value().endswith("TestOperation.graphql")
    )
    _clean(directory)


def test_directory_and_files() raises:
    var directory = _directory("dir")
    _write(directory + "/b.graphql", "query B { b }")
    _write(directory + "/a.graphql", "query A { a }")
    _write(directory + "/empty.graphql", "  \n ")
    _write(directory + "/notes.txt", "query N { n }")
    var single = directory + "/notes.txt"
    var blank = directory + "/empty.graphql"
    var paths = List[String]()
    paths.append(directory)
    paths.append(single)
    paths.append(blank)
    var operations = load_operations(paths)
    assert_equal(len(operations), 3)
    assert_equal(operations[0].source_text, "query A { a }")
    assert_equal(operations[1].source_text, "query B { b }")
    assert_equal(operations[2].source_text, "query N { n }")
    assert_equal(len(load_operations(List[String]())), 0)
    _clean(directory)


def test_unreadable_paths() raises:
    var directory = _directory("bad")
    var paths = List[String]()
    paths.append(directory + "/missing.graphql")
    var failed = String("no error")
    try:
        _ = load_operations(paths)
    except e:
        failed = e.source_path.value()
    assert_equal(failed, directory + "/missing.graphql")
    # A directory that cannot be listed gives no operation. The process has
    # no free file descriptor here: a permission does not stop the root user.
    _write(directory + "/a.graphql", "query A { a }")
    var only = List[String]()
    only.append(directory)
    var limits = Array[UInt64, 2](fill=0)
    var get = external_call["getrlimit", Int32](
        _RLIMIT_NOFILE, limits.unsafe_ptr()
    )
    assert_equal(get, 0)
    var soft = limits[0]
    limits[0] = 0
    var set = external_call["setrlimit", Int32](
        _RLIMIT_NOFILE, limits.unsafe_ptr()
    )
    assert_equal(set, 0)
    var found = load_operations(only)
    limits[0] = soft
    _ = external_call["setrlimit", Int32](_RLIMIT_NOFILE, limits.unsafe_ptr())
    assert_equal(len(found), 0)
    assert_equal(len(load_operations(only)), 1)
    _clean(directory)


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
