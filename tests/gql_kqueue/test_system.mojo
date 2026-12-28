# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Tests of `gql_kqueue.system` with real sockets, signals and processes.

There is no upstream test file. The cases are the parts of epoll(7),
signalfd(2) and prctl(2) that the network packages use. The module is for
macOS, so on another system each test passes without a check. The error
paths use real failures: a closed descriptor, a low `RLIMIT_NOFILE` and a
process that does not exist.
"""

from std.ffi import external_call
from std.memory import stack_allocation
from std.sys import CompilationTarget
from std.testing import TestSuite, assert_equal, assert_false, assert_true

from gql_kqueue.system import (
    EAGAIN,
    EPOLLIN,
    EPOLLOUT,
    EPOLL_CTL_ADD,
    EPOLL_CTL_DEL,
    EPOLL_CTL_MOD,
    accept,
    close,
    die_with,
    epoll_create,
    epoll_ctl,
    event_pair,
    fork,
    pipe,
    read_signal,
    socket,
)
from _child import (
    child_of_queues,
    exit_child,
    no_descriptors,
    open_errors,
    signal_child,
    status,
    wait,
    write,
)

comptime _MACOS = CompilationTarget.is_macos()
comptime _BOTH = EPOLLIN | EPOLLOUT
comptime _EBADF = 9
comptime _ENOENT = 2
comptime _ESRCH = 3


def test_events() raises:
    comptime if _MACOS:
        var epoll = epoll_create()
        var a = event_pair()
        var b = event_pair()
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_ADD, a[0], EPOLLIN), 0)
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_ADD, b[0], EPOLLIN), 0)
        assert_equal(len(wait(epoll)), 0)
        assert_equal(len(wait(epoll, 10)), 0)
        write(a[1])
        write(b[1])
        assert_equal(len(wait(epoll, -1)), 2)
        # One descriptor that is ready both ways is one event.
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_MOD, a[0], _BOTH), 0)
        var found = wait(epoll, 1000)
        assert_equal(len(found), 2)
        for event in found:
            var both = event[0] == a[0]
            assert_true(both or event[0] == b[0])
            assert_equal(event[1], _BOTH if both else EPOLLIN)
        # Two descriptors that are ready both ways are two events.
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_MOD, b[0], _BOTH), 0)
        found = wait(epoll, 1000)
        assert_equal(len(found), 2)
        assert_true(found[0][0] != found[1][0])
        assert_equal(found[0][1], _BOTH)
        assert_equal(found[1][1], _BOTH)
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_DEL, b[0], 0), 0)
        # A watch for writes only, and one for nothing.
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_MOD, a[0], EPOLLOUT), 0)
        found = wait(epoll, 1000)
        assert_equal(len(found), 1)
        assert_equal(found[0][1], EPOLLOUT)
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_MOD, a[0], 0), 0)
        assert_equal(len(wait(epoll)), 0)
        # The end of a stream makes the reader ready.
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_ADD, b[0], EPOLLIN), 0)
        close(b[1])
        assert_equal(len(wait(epoll, 1000)), 1)
        for fd in [a[0], a[1], b[0], epoll]:
            close(fd)


def test_errors() raises:
    comptime if _MACOS:
        var epoll = epoll_create()
        var pair = event_pair()
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_ADD, -1, EPOLLIN), -_EBADF)
        assert_equal(epoll_ctl(-1, EPOLL_CTL_ADD, pair[0], EPOLLIN), -_EBADF)
        for op in [EPOLL_CTL_MOD, EPOLL_CTL_DEL]:
            assert_equal(epoll_ctl(epoll, op, pair[0], _BOTH), -_ENOENT)
        # A failed change leaves nothing behind.
        write(pair[1])
        assert_equal(len(wait(epoll)), 0)
        # A queue can be read and not written.
        var inner = epoll_create()
        assert_true(epoll_ctl(epoll, EPOLL_CTL_ADD, inner, _BOTH) < 0)
        assert_equal(epoll_ctl(epoll, EPOLL_CTL_ADD, inner, EPOLLIN), 0)
        assert_equal(epoll_ctl(inner, EPOLL_CTL_ADD, pair[0], EPOLLIN), 0)
        assert_equal(wait(epoll, 1000)[0][0], inner)
        close(-1)
        for fd in [pair[0], pair[1], inner, epoll]:
            close(fd)
        assert_equal(wait(epoll)[0][0], -_EBADF)
        assert_equal(read_signal(-1), -_EBADF)
        assert_equal(accept(-1), -_EBADF)
        assert_true(socket(Int32(-1), Int32(1)) < 0)


def test_open_errors() raises:
    comptime if _MACOS:
        var pid = fork()
        if pid == 0:
            exit_child(open_errors())
        assert_equal(status(pid), 0)


def test_queues_survive_fork() raises:
    comptime if _MACOS:
        # The numbers of the queues have a gap, which the child closes.
        var inner = epoll_create()
        var gap = epoll_create()
        var outer = epoll_create()
        close(gap)
        var pair = event_pair()
        var quiet = event_pair()
        assert_equal(epoll_ctl(inner, EPOLL_CTL_ADD, pair[0], EPOLLIN), 0)
        assert_equal(epoll_ctl(outer, EPOLL_CTL_ADD, inner, EPOLLIN), 0)
        assert_equal(epoll_ctl(outer, EPOLL_CTL_ADD, quiet[0], EPOLLIN), 0)
        assert_equal(epoll_ctl(outer, EPOLL_CTL_DEL, quiet[0], 0), 0)
        var pid = fork()
        if pid == 0:
            exit_child(child_of_queues(outer, inner, pair, quiet[0]))
        assert_equal(status(pid), 0)
        # The parent has its own queues.
        assert_equal(wait(outer, 1000)[0][0], inner)
        for fd in [pair[0], pair[1], quiet[0], quiet[1], inner, outer]:
            close(fd)


def test_fork_without_descriptors() raises:
    comptime if _MACOS:
        var pid = fork()
        if pid == 0:
            var epoll = epoll_create()
            no_descriptors()
            var child = fork()
            if child == 0:
                exit_child(0 if wait(epoll)[0][0] == -_EBADF else 1)
            exit_child(status(child))
        assert_equal(status(pid), 0)


def test_signals() raises:
    comptime if _MACOS:
        var pid = fork()
        if pid == 0:
            exit_child(signal_child())
        assert_equal(status(pid), 0)


def test_die_with() raises:
    comptime if _MACOS:
        assert_equal(die_with(0x7FFFFFF), -_ESRCH)
        # The child starts a process that lives until the child ends. Then
        # `SIGTERM` closes the write end of the pipe.
        var fds = pipe()
        var child = fork()
        if child == 0:
            var parent = Int(external_call["getpid", Int32]())
            if fork() == 0:
                var watched = die_with(parent)
                if watched == 0:
                    write(fds[1])
                _ = external_call["sleep", UInt32](UInt32(4))
                write(fds[1])
                exit_child(0)
            # Wait until the process watches its parent.
            var byte = stack_allocation[1, UInt8]()
            _ = external_call["read", Int](
                Int32(fds[0]), byte.unsafe_bitcast[NoneType](), 1
            )
            exit_child(0)
        close(fds[1])
        assert_equal(status(child), 0)
        var byte = stack_allocation[1, UInt8]()
        assert_equal(
            external_call["read", Int](
                Int32(fds[0]), byte.unsafe_bitcast[NoneType](), 1
            ),
            0,
        )
        close(fds[0])


def _flags(fd: Int, command: Int32) -> Int:
    """Return the flags of a descriptor: 1 is `F_GETFD`, and 3 `F_GETFL`."""
    return Int(
        external_call["fcntl", Int32, num_fixed_args=2](Int32(fd), command, 0)
    )


def test_sockets_do_not_wait() raises:
    comptime if _MACOS:
        var fd = socket(Int32(2), Int32(1))
        assert_equal(
            Int(external_call["listen", Int32](Int32(fd), Int32(1))), 0
        )
        # A socket that waits would hang here.
        assert_equal(accept(fd), -EAGAIN)
        assert_equal(_flags(fd, 1), 1)
        assert_equal(_flags(fd, 3) & 4, 4)
        close(fd)
        var fds = pipe()
        assert_equal(_flags(fds[0], 1), 1)
        assert_equal(_flags(fds[1], 1), 1)
        close(fds[0])
        close(fds[1])


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
