# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The helpers of the `gql_kqueue` suite, and what its child processes do.

They are not in the suite, because `TestSuite` compiles each function of the
module of the suite. Here, a function for macOS compiles only where a test
calls it.
"""

from std.ffi import external_call
from std.memory import stack_allocation
from std.sys import CompilationTarget

from gql_kqueue.system import (
    EAGAIN,
    EPOLLIN,
    EPOLL_CTL_MOD,
    EVENT_SIZE,
    die_with,
    epoll_create,
    epoll_ctl,
    epoll_wait,
    event_pair,
    fork,
    pipe,
    read_signal,
    signal_fd,
)

comptime _MACOS = CompilationTarget.is_macos()
comptime _ENOENT = 2
comptime _EMFILE = 24
comptime _SIGTERM = 15


def write(fd: Int):
    """Write one byte."""
    var byte = stack_allocation[1, UInt8]()
    byte[unsafe_offset=0] = 1
    _ = external_call["write", Int](
        Int32(fd), byte.unsafe_bitcast[NoneType](), 1
    )


def wait(epoll: Int, timeout_ms: Int = 0) -> List[Tuple[Int, UInt32]]:
    """Return the descriptor and the events of each event of one wait. A
    failure gives one event with the negated error number."""
    comptime assert _MACOS
    var out = List[Tuple[Int, UInt32]]()
    var events = List[UInt8](length=8 * EVENT_SIZE, fill=0)
    var count = epoll_wait(epoll, events.unsafe_ptr(), 8, timeout_ms)
    if count < 0:
        out.append((count, UInt32(0)))
    var words = events.unsafe_ptr().unsafe_bitcast[Int]()
    var index = 0
    while index < count:
        out.append(
            (
                words[unsafe_offset=2 * index + 1],
                UInt32(words[unsafe_offset=2 * index]),
            )
        )
        index += 1
    _ = events
    return out^


def exit_child(code: Int):
    """End a child."""
    external_call["_exit", NoneType](Int32(code))


def status(pid: Int) -> Int:
    """Wait for a child; return its exit code, or 128 plus its signal."""
    var status = stack_allocation[1, Int32]()
    _ = external_call["waitpid", Int32](
        Int32(pid), status.unsafe_bitcast[NoneType](), Int32(0)
    )
    var raw = Int(status[unsafe_offset=0])
    return 128 + (raw & 0x7F) if raw & 0x7F != 0 else (raw >> 8) & 0xFF


def no_descriptors():
    """Let this process open no more descriptors."""
    var limit = stack_allocation[2, UInt64]()
    limit[unsafe_offset=0] = 0
    limit[unsafe_offset=1] = 0
    _ = external_call["setrlimit", Int32](
        Int32(8), limit.unsafe_bitcast[NoneType]()
    )


def open_errors() -> Int:
    """In a child: return the first call that opens a descriptor, or 0."""
    comptime assert _MACOS
    no_descriptors()
    if epoll_create() != -_EMFILE:
        return 1
    if signal_fd() != -_EMFILE:
        return 2
    if die_with(1) != -_EMFILE:
        return 3
    if pipe()[1] != -_EMFILE:
        return 4
    if event_pair()[1] != -_EMFILE:
        return 5
    return 0


def child_of_queues(
    outer: Int, inner: Int, pair: Tuple[Int, Int], quiet: Int
) -> Int:
    """In a child: return the first check that fails, or 0."""
    comptime assert _MACOS
    if len(wait(outer)) != 0:
        return 1
    write(pair[1])
    var found = wait(outer, 1000)
    if len(found) != 1 or found[0][0] != inner:
        return 2
    found = wait(inner, 1000)
    if len(found) != 1 or found[0][0] != pair[0]:
        return 3
    # The watch of a descriptor that was removed does not come back.
    if epoll_ctl(outer, EPOLL_CTL_MOD, quiet, EPOLLIN) != -_ENOENT:
        return 4
    return 0


def signal_child() -> Int:
    """In a child: return the first check that fails, or 0."""
    comptime assert _MACOS
    var fd = signal_fd()
    if read_signal(fd) != -EAGAIN:
        return 1
    _ = external_call["kill", Int32](
        external_call["getpid", Int32](), Int32(_SIGTERM)
    )
    if read_signal(fd) != _SIGTERM or read_signal(fd) != -EAGAIN:
        return 2
    # The descriptor of a child reads the signals of the child.
    var pid = fork()
    if pid == 0:
        _ = external_call["kill", Int32](
            external_call["getpid", Int32](), Int32(2)
        )
        exit_child(read_signal(fd))
    if status(pid) != 2:
        return 3
    return 0
