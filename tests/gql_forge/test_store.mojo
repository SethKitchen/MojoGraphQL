# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests for `gql_forge.store`."""

from std.ffi import external_call
from std.os import listdir, makedirs

from _fixtures import fresh_directory
from gql_forge.store import (
    Store,
    parse_object,
    read_file,
    read_object_bool,
    read_object_int,
    read_object_string,
    read_object_string_or,
    unix_time,
    write_file_atomic,
)
from std.testing import (
    TestSuite,
    assert_equal,
    assert_false,
    assert_raises,
    assert_true,
)


def test_unix_time() raises:
    assert_true(unix_time() > 0)


def test_files_and_revision() raises:
    var store = Store(fresh_directory("store"))
    store.open()
    assert_equal(store.revision(), 0)
    assert_equal(store.advertise_ip(), "")
    assert_equal(store.bump_revision(), 1)
    assert_equal(store.revision(), 1)
    store.set_advertise_ip("203.0.113.10")
    assert_equal(store.advertise_ip(), "203.0.113.10")
    assert_true(store.org_path("acme").endswith("/orgs/acme.json"))
    assert_true("/graphs/acme/shop.json" in store.graph_path("acme", "shop"))
    assert_true(
        "/variants/acme/shop/prod.json"
        in store.variant_path("acme", "shop", "prod")
    )
    assert_true(
        "/schemas/acme/shop/prod/3.graphql"
        in store.schema_path("acme", "shop", "prod", 3)
    )
    assert_true(
        store.current_schema_path("acme", "shop", "prod").endswith("/current")
    )
    assert_true(
        store.telemetry_path("acme", "shop", "prod").endswith(
            "/telemetry/acme/shop/prod.json"
        )
    )
    assert_false(store.exists_file(store.org_path("missing")))
    store.write_json(store.org_path("acme"), '{"slug":"acme"}')
    assert_true(store.exists_file(store.org_path("acme")))
    assert_equal(read_file(store.org_path("acme")), '{"slug":"acme"}')


def test_json_helpers() raises:
    var document = parse_object('{"name":"x","n":12,"flag":true,"bad":"soon"}')
    var root = document.root
    assert_equal(read_object_string(document, root, "name"), "x")
    assert_equal(read_object_string_or(document, root, "name", "z"), "x")
    assert_equal(read_object_string_or(document, root, "nope", "z"), "z")
    assert_equal(read_object_int(document, root, "n", 0), 12)
    assert_equal(read_object_int(document, root, "nope", 7), 7)
    assert_equal(read_object_int(document, root, "bad", 7), 7)
    var float_doc = parse_object('{"n":1.5}')
    assert_equal(read_object_int(float_doc, float_doc.root, "n", 7), 7)
    assert_true(read_object_bool(document, root, "flag", False))
    assert_false(read_object_bool(document, root, "nope", False))
    with assert_raises(contains="no string missing"):
        _ = read_object_string(document, root, "missing")
    with assert_raises(contains="not an object"):
        _ = parse_object("[]")


def test_write_file_atomic_round_trip() raises:
    var path = fresh_directory("atomic") + "/file.txt"
    var store = Store(fresh_directory("atomic-parent"))
    store.open()
    write_file_atomic(store.directory + "/note.txt", "hello")
    assert_equal(read_file(store.directory + "/note.txt"), "hello")
    write_file_atomic(store.revision_path(), "nope\n")
    assert_equal(store.revision(), 0)
    var blocked = store.directory + "/blocked"
    makedirs(blocked, exist_ok=True)
    with assert_raises(contains="cannot rename"):
        write_file_atomic(blocked, "x")
    _ = path


def _try_lock(directory: String) raises -> Bool:
    """Try to take the lock on a new descriptor, without waiting."""
    var file = open(directory, "r")
    # LOCK_EX | LOCK_NB. Closing the file gives the lock back. The close
    # also keeps the file open until flock has run.
    var rc = external_call["flock", Int32](file._get_raw_fd()._raw(), Int32(6))
    file^.close()
    return rc == 0


def test_lock() raises:
    var store = Store(fresh_directory("lock"))
    store.open()
    with store.lock():
        # Another descriptor, as another worker has, cannot take it.
        assert_false(_try_lock(store.directory))
    assert_true(_try_lock(store.directory))
    # The lock is given back when the body raises.
    with assert_raises(contains="inside"):
        with store.lock():
            raise Error("inside")
    assert_true(_try_lock(store.directory))
    with assert_raises():
        with Store(store.directory + "/missing").lock():
            pass


def test_write_leaves_no_temporary() raises:
    var store = Store(fresh_directory("tmpname"))
    store.open()
    write_file_atomic(store.revision_path(), "7\n")
    for name in listdir(store.directory):
        assert_false(name.endswith(".tmp"))
    assert_equal(store.revision(), 7)


def test_paths_refuse_names_that_are_not_slugs() raises:
    var store = Store(fresh_directory("slugs"))
    with assert_raises(contains="Invalid organization name '..'"):
        _ = store.org_path("..")
    with assert_raises(contains="Invalid graph name"):
        _ = store.graph_path("acme", "../x")
    with assert_raises(contains="Invalid organization name"):
        _ = store.graphs_dir("a/b")
    with assert_raises(contains="Invalid graph name"):
        _ = store.variants_dir("acme", "")
    with assert_raises(contains="Invalid variant name"):
        _ = store.variant_path("acme", "shop", "../../../victim")
    with assert_raises(contains="Invalid variant name"):
        _ = store.schema_path("acme", "shop", ".", 1)
    with assert_raises(contains="Invalid organization name"):
        _ = store.current_schema_path("/etc", "shop", "prod")
    with assert_raises(contains="Invalid graph name"):
        _ = store.telemetry_path("acme", "s/..", "prod")


def test_members_of_another_kind() raises:
    var document = parse_object('{"n":12}')
    var root = document.root
    with assert_raises(contains="no string n"):
        _ = read_object_string(document, root, "n")
    assert_equal(read_object_string_or(document, root, "n", "z"), "z")
    assert_true(read_object_bool(document, root, "n", True))


def test_write_json_without_a_directory() raises:
    var store = Store(fresh_directory("nodir"))
    with assert_raises(contains="cannot rename"):
        store.write_json("", "{}")


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
