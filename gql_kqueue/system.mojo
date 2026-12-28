# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""`epoll`, `signalfd`, `eventfd` and `PR_SET_PDEATHSIG` through `kqueue`.

Each function has the arguments and the results of the Linux call that it
stands for. A failure is the negated error number of macOS. macOS only: a
program for another system that calls one of them does not compile.

An epoll descriptor survives `fork`, and a `kqueue` does not: the child has
no descriptor at its number. So this module keeps a table of the open
queues and of what each one watches. `fork` opens the queues of the child
again at the same numbers. Use `fork` and `close` of this module for that,
and not the C functions.

`fcntl` has variable arguments, which macOS on Apple Silicon passes on the
stack. A call without `num_fixed_args` compiles, and gives the kernel a
random value.

This module ports no code.

Differences from upstream: none; there is no upstream.
"""

from std.ffi import _Global, external_call
from std.memory import stack_allocation
from std.sys import CompilationTarget
from std.sys._libc_errno import get_errno

comptime EAGAIN = 35
"""Resource temporarily unavailable: the call would block."""
comptime EPOLLIN: UInt32 = 0x001
"""For epoll: the descriptor can be read."""
comptime EPOLLOUT: UInt32 = 0x004
"""For epoll: the descriptor can be written."""
comptime EPOLL_CTL_ADD = 1
"""For `epoll_ctl`: add a descriptor."""
comptime EPOLL_CTL_DEL = 2
"""For `epoll_ctl`: remove a descriptor."""
comptime EPOLL_CTL_MOD = 3
"""For `epoll_ctl`: change the events of a descriptor."""
comptime EVENT_SIZE = 16
"""The size of an event of `epoll_wait`: the events, and the descriptor at
byte 8, as `struct epoll_event` on AArch64."""

comptime _EVFILT_READ = -1
comptime _EVFILT_WRITE = -2
comptime _EVFILT_PROC = -5
comptime _EVFILT_SIGNAL = -6
comptime _EV_ADD = 0x0001
comptime _EV_DELETE = 0x0002
comptime _EV_ENABLE = 0x0004
comptime _EV_DISABLE = 0x0008
comptime _EV_RECEIPT = 0x0040
comptime _NOTE_EXIT = 0x80000000
comptime _F_SETFD: Int32 = 2
comptime _F_SETFL: Int32 = 4
comptime _FD_CLOEXEC = 1
comptime _O_NONBLOCK = 4
comptime _SIG_BLOCK: Int32 = 1
comptime _SIG_SETMASK: Int32 = 3
comptime _SIGINT = 2
comptime _SIGTERM = 15
comptime _WATCHED: UInt32 = 1 << 31
"""Marks a watched descriptor in the table, also with no events."""
comptime _POLLIN = 1
comptime _FORK_WAIT_MS = 1000
"""The longest wait of `fork` for its child."""
comptime _BATCH = 256
"""The most events of one `epoll_wait`."""
comptime _KEVENT_WORDS = 4
"""The size of `struct kevent`, in words of 8 bytes."""


struct _Queue(Copyable, Movable):
    """An open queue, and what it watches."""

    var fd: Int
    """Its descriptor."""
    var signals: Bool
    """Whether it is a `signal_fd`."""
    var interest: List[UInt32]
    """For each descriptor, `_WATCHED` and its events, or 0."""

    def __init__(out self, fd: Int, signals: Bool):
        """Make the entry of a new queue."""
        comptime assert CompilationTarget.is_macos()
        self.fd = fd
        self.signals = signals
        self.interest = List[UInt32]()


struct _Table(Defaultable, Movable):
    """The open queues of this process."""

    var lock: UInt32
    """An `os_unfair_lock`: two threads can each run a loop."""
    var queues: List[_Queue]
    """The queues, in the order they were opened."""

    def __init__(out self):
        """Make an empty table."""
        comptime assert CompilationTarget.is_macos()
        self.lock = 0
        self.queues = List[_Queue]()


def _new_table() -> _Table:
    """Return the first value of the table."""
    comptime assert CompilationTarget.is_macos()
    return _Table()


comptime _TABLE = _Global["MOJOGRAPHQL_KQUEUE_TABLE", _new_table]


def _table() -> Pointer[_Table, MutUntrackedOrigin]:
    """Return the table of this process."""
    comptime assert CompilationTarget.is_macos()
    while True:
        try:
            return _TABLE.get_or_create_ptr().unsafe_origin_cast[
                MutUntrackedOrigin
            ]()
        except:
            # `_new_table` cannot raise.
            ...


def _lock() -> Pointer[_Table, MutUntrackedOrigin]:
    """Lock the table, and return it."""
    comptime assert CompilationTarget.is_macos()
    var table = _table()
    external_call["os_unfair_lock_lock", NoneType](Int(table))
    return table


def _unlock(table: Pointer[_Table, MutUntrackedOrigin]):
    """Unlock the table."""
    comptime assert CompilationTarget.is_macos()
    external_call["os_unfair_lock_unlock", NoneType](Int(table))


@always_inline
def _result(rc: Int) -> Int:
    """Return a call's result, or its negated error number when it is -1."""
    comptime assert CompilationTarget.is_macos()
    return rc if rc >= 0 else -Int(get_errno().value)


@always_inline
def _kevent(
    queue: Int,
    changes: Int,
    change_count: Int,
    events: Int,
    room: Int,
    time: Int,
) -> Int:
    """Call `kevent` with addresses; return its result or negated error."""
    comptime assert CompilationTarget.is_macos()
    return _result(
        Int(
            external_call["kevent", Int32](
                Int32(queue),
                changes,
                Int32(change_count),
                events,
                Int32(room),
                time,
            )
        )
    )


@always_inline
def _set_event(
    at: Pointer[Int, MutUntrackedOrigin],
    ident: Int,
    filter: Int,
    flags: Int,
    notes: Int,
):
    """Write a `struct kevent`."""
    comptime assert CompilationTarget.is_macos()
    at[unsafe_offset=0] = ident
    at[unsafe_offset=1] = (filter & 0xFFFF) | (flags << 16) | (notes << 32)
    at[unsafe_offset=2] = 0
    at[unsafe_offset=3] = 0


def _change(queue: Int, fd: Int, read_flags: Int, write_flags: Int) -> Int:
    """Change the two filters of a descriptor with one call.

    Args:
        queue: The queue.
        fd: The descriptor.
        read_flags: The `EV_*` flags for `EVFILT_READ`.
        write_flags: The `EV_*` flags for `EVFILT_WRITE`. A filter that
            `EV_DELETE` does not find is not an error.

    Returns:
        0, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var events = stack_allocation[2 * _KEVENT_WORDS, Int]()
    _set_event(events, fd, _EVFILT_READ, read_flags | _EV_RECEIPT, 0)
    _set_event(
        events.unsafe_offset(_KEVENT_WORDS),
        fd,
        _EVFILT_WRITE,
        write_flags | _EV_RECEIPT,
        0,
    )
    var rc = _kevent(queue, Int(events), 2, Int(events), 2, 0)
    if rc < 0:
        return rc
    # `EV_RECEIPT` puts the error number of each change in `data`.
    var error = events[unsafe_offset=2]
    if error == 0 and write_flags != _EV_DELETE:
        error = events[unsafe_offset=_KEVENT_WORDS + 2]
    return -error


def _write_flags(events: UInt32) -> Int:
    """Return the change of `EVFILT_WRITE` for some epoll events."""
    comptime assert CompilationTarget.is_macos()
    return _EV_ADD | _EV_ENABLE if events & EPOLLOUT != 0 else _EV_DELETE


def _read_flags(events: UInt32) -> Int:
    """Return the change of `EVFILT_READ` for some epoll events.

    A watched descriptor always has this filter, so that a change of a
    descriptor that is not watched fails with `ENOENT`, as with epoll.
    """
    comptime assert CompilationTarget.is_macos()
    return _EV_ENABLE if events & EPOLLIN != 0 else _EV_DISABLE


def _open_queue(signals: Bool) -> Int:
    """Open a queue and put it in the table.

    macOS closes a queue on `exec`, as `EPOLL_CLOEXEC` does.
    """
    comptime assert CompilationTarget.is_macos()
    var fd = _result(Int(external_call["kqueue", Int32]()))
    if fd >= 0:
        var table = _lock()
        table[].queues.append(_Queue(fd, signals))
        _unlock(table)
    return fd


def epoll_create() -> Int:
    """Open a queue that stands for an epoll instance, closed on exec.

    Returns:
        The descriptor, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    return _open_queue(False)


def epoll_ctl(epoll: Int, op: Int, fd: Int, events: UInt32) -> Int:
    """Add, change or remove a descriptor, as `epoll_ctl` does.

    A second `EPOLL_CTL_ADD` of a descriptor changes its events. It does
    not fail with `EEXIST`. After a failure the queue does not watch the
    descriptor.

    Args:
        epoll: The queue.
        op: `EPOLL_CTL_ADD`, `EPOLL_CTL_MOD` or `EPOLL_CTL_DEL`.
        fd: The descriptor.
        events: `EPOLLIN`, `EPOLLOUT`, both or neither.

    Returns:
        0, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var for_read = _read_flags(events)
    var for_write = _write_flags(events)
    var interest = events | _WATCHED
    if op == EPOLL_CTL_ADD:
        for_read |= _EV_ADD
    elif op == EPOLL_CTL_DEL:
        for_read = _EV_DELETE
        for_write = _EV_DELETE
        interest = 0
    var rc = _change(epoll, fd, for_read, for_write)
    if rc < 0:
        _ = _change(epoll, fd, _EV_DELETE, _EV_DELETE)
        interest = 0
    if fd < 0:
        return rc
    var table = _lock()
    for ref queue in table[].queues:
        if queue.fd == epoll:
            while len(queue.interest) <= fd:
                queue.interest.append(0)
            queue.interest[fd] = interest
    _unlock(table)
    return rc


def epoll_wait(
    epoll: Int,
    events: Pointer[mut=True, UInt8, _],
    capacity: Int,
    timeout_ms: Int,
) -> Int:
    """Wait for events, as `epoll_wait` does.

    A descriptor that can be read and written gives one event. The end of
    a stream, and an error, make a descriptor ready for what it is watched
    for: the next `recv` or `send` tells. There is no `EPOLLHUP` and no
    `EPOLLERR`.

    Args:
        epoll: The queue.
        events: Room for `capacity` events of `EVENT_SIZE` bytes.
        capacity: The most events to return; one call returns at most 256.
        timeout_ms: The longest wait in milliseconds; -1 waits forever.

    Returns:
        The count of events, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var ready = stack_allocation[_BATCH * _KEVENT_WORDS, Int]()
    var time = stack_allocation[2, Int]()
    time[unsafe_offset=0] = timeout_ms // 1000
    time[unsafe_offset=1] = timeout_ms % 1000 * 1_000_000
    var rc = _kevent(
        epoll,
        0,
        0,
        Int(ready),
        min(capacity, _BATCH),
        Int(time) if timeout_ms >= 0 else 0,
    )
    var out = events.unsafe_bitcast[Int]()
    var count = 0
    var reads = 0
    var index = 0
    while index < rc:
        var fd = ready[unsafe_offset=index * _KEVENT_WORDS]
        var filter = ready[unsafe_offset=index * _KEVENT_WORDS + 1] & 0xFFFF
        index += 1
        var flags = Int(EPOLLIN)
        if filter == _EVFILT_READ & 0xFFFF:
            reads += 1
        else:
            flags = Int(EPOLLOUT)
        # Only a turn with events of both kinds can have a descriptor twice.
        var at = 0 if reads > 0 and reads < index else count
        while at < count and out[unsafe_offset=2 * at + 1] != fd:
            at += 1
        if at == count:
            out[unsafe_offset=2 * at] = 0
            out[unsafe_offset=2 * at + 1] = fd
            count += 1
        out[unsafe_offset=2 * at] |= flags
    return count if rc >= 0 else rc


def close(fd: Int):
    """Close a descriptor, and drop it from the table.

    Args:
        fd: The descriptor.
    """
    comptime assert CompilationTarget.is_macos()
    var table = _lock()
    var index = 0
    while index < len(table[].queues):
        ref queue = table[].queues[index]
        if queue.fd == fd:
            _ = table[].queues.pop(index)
            continue
        if fd >= 0 and fd < len(queue.interest):
            queue.interest[fd] = 0
        index += 1
    # The number is free after `close`, so do both under the lock.
    _ = external_call["close", Int32](Int32(fd))
    _unlock(table)


def fork() -> Int:
    """Start a child process that has the queues of this process.

    This returns in the parent when the child runs. macOS can lose a signal
    for a child that did not run yet: a queue of the child does not report
    it, and the signal waits, blocked.

    Returns:
        0 in the child, the child's process id in the parent, or the
        negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    # Without a pipe there is no wait, and the child starts all the same.
    var ends = pipe()
    var pid = _result(Int(external_call["fork", Int32]()))
    if pid == 0:
        _ = external_call["close", Int32](Int32(ends[0]))
        _ = external_call["close", Int32](Int32(ends[1]))
        _open_again()
        return pid
    _ = external_call["close", Int32](Int32(ends[1]))
    # The pipe ends when the child closes it. A child of another thread can
    # have a copy of the write end, so the wait has a limit.
    var entry = stack_allocation[1, Int]()
    entry[unsafe_offset=0] = (ends[0] & 0xFFFFFFFF) | (_POLLIN << 32)
    _ = (
        external_call["poll", Int32](
            entry.unsafe_bitcast[NoneType](), Int(1), Int32(_FORK_WAIT_MS)
        ) if pid
        > 0
        and ends[0] >= 0 else 0
    )
    _ = external_call["close", Int32](Int32(ends[0]))
    return pid


def _open_again():
    """In a new child, open each queue of the table at its number.

    The numbers are free, and `kqueue` returns the lowest free number. So
    this opens queues up to the highest number of the table, and closes
    those that are between.
    """
    comptime assert CompilationTarget.is_macos()
    var table = _table()
    # Another thread of the parent can have had the lock.
    table[].lock = 0
    var last = -1
    for ref queue in table[].queues:
        last = max(last, queue.fd)
    var spare = List[Int]()
    var fd = -1
    while fd < last:
        fd = Int(external_call["kqueue", Int32]())
        if fd < 0:
            break
        var wanted = False
        # `last` is the number of a queue, so there is one.
        for ref queue in table[].queues:  # pragma: no branch
            wanted = wanted or queue.fd == fd
        if not wanted:
            spare.append(fd)
    for other in spare:
        _ = external_call["close", Int32](Int32(other))
    for ref queue in table[].queues:
        if queue.signals:
            _ = _watch_signals(queue.fd)
        for index in range(len(queue.interest)):
            var events = queue.interest[index]
            if events != 0:
                _ = _change(
                    queue.fd,
                    index,
                    _read_flags(events) | _EV_ADD,
                    _write_flags(events),
                )


def _watch_signals(queue: Int) -> Int:
    """Add `SIGTERM` and `SIGINT` to a queue."""
    comptime assert CompilationTarget.is_macos()
    var changes = stack_allocation[2 * _KEVENT_WORDS, Int]()
    _set_event(changes, _SIGTERM, _EVFILT_SIGNAL, _EV_ADD, 0)
    _set_event(
        changes.unsafe_offset(_KEVENT_WORDS),
        _SIGINT,
        _EVFILT_SIGNAL,
        _EV_ADD,
        0,
    )
    return _kevent(queue, Int(changes), 2, 0, 0, 0)


def _set_mask(how: Int32, mask: UInt32) -> UInt32:
    """Change the blocked signals of this thread; return the earlier ones."""
    comptime assert CompilationTarget.is_macos()
    var sets = stack_allocation[2, UInt32]()
    sets[unsafe_offset=0] = mask
    sets[unsafe_offset=1] = 0
    _ = external_call["pthread_sigmask", Int32](
        how, Int(sets), Int(sets.unsafe_offset(1))
    )
    return sets[unsafe_offset=1]


def _send_waiting():
    """Send again each signal that this thread blocks and that waits in it."""
    comptime assert CompilationTarget.is_macos()
    var process = external_call["getpid", Int32]()
    var waiting = stack_allocation[1, UInt32]()
    waiting[unsafe_offset=0] = 0
    _ = external_call["sigpending", Int32](waiting)
    var signal = 1
    while signal < 32:
        # The signal 0 does nothing.
        var is_waiting = Int(waiting[unsafe_offset=0] >> UInt32(signal - 1)) & 1
        _ = external_call["kill", Int32](process, Int32(signal * is_waiting))
        signal += 1


def signal_fd() -> Int:
    """Block `SIGTERM` and `SIGINT` in this thread, and read them from a
    descriptor, as `signalfd` does.

    Returns:
        The descriptor, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var fd = _open_queue(True)
    if fd >= 0:
        _ = _watch_signals(fd)
        _ = _set_mask(_SIG_BLOCK, (1 << (_SIGTERM - 1)) | (1 << (_SIGINT - 1)))
        # A queue reports only the signals that come after it watches them.
        # One that came earlier can wait in this thread, blocked.
        _send_waiting()
    return fd


def read_signal(fd: Int) -> Int:
    """Read one signal from a `signal_fd` descriptor, without waiting.

    Args:
        fd: The descriptor.

    Returns:
        The signal number, `-EAGAIN` when none waits, or another negated
        error number.
    """
    comptime assert CompilationTarget.is_macos()
    var event = stack_allocation[_KEVENT_WORDS, Int]()
    var time = stack_allocation[2, Int]()
    time[unsafe_offset=0] = 0
    time[unsafe_offset=1] = 0
    event[unsafe_offset=0] = -EAGAIN
    var rc = _kevent(fd, 0, 0, Int(event), 1, Int(time))
    return event[unsafe_offset=0] if rc >= 0 else rc


def _await_exit(start: Pointer[Int, MutUntrackedOrigin]) abi("C") -> Int:
    """In a thread, wait until the process that a queue watches ends, and
    then send `SIGTERM` to this process.

    The thread starts with every signal blocked. While `die_with` blocks
    them too, macOS can give a signal to this thread, which never takes it.
    So the thread first sends each of those again.

    Args:
        start: The queue, a word that `die_with` sets when it takes signals
            again, and a word that the thread sets when it is ready.
    """
    comptime assert CompilationTarget.is_macos()
    var waiting = True
    while waiting:
        _ = external_call["usleep", Int32](UInt32(10))
        waiting = start[unsafe_offset=1] == 0
    _send_waiting()
    var queue = start[unsafe_offset=0]
    # The memory is on the stack of `die_with`, which returns after this.
    start[unsafe_offset=2] = 1
    var event = stack_allocation[_KEVENT_WORDS, Int]()
    _ = _kevent(queue, 0, 0, Int(event), 1, 0)
    _ = external_call["kill", Int32](
        external_call["getpid", Int32](), Int32(_SIGTERM)
    )
    return 0


def die_with(pid: Int) -> Int:
    """Send `SIGTERM` to this process when another process ends.

    With the parent process, this is `prctl(PR_SET_PDEATHSIG, SIGTERM)`.
    A thread with every signal blocked waits for the end of the process.
    A child of `fork` does not have the thread, and `exec` ends it.

    Args:
        pid: The process to watch.

    Returns:
        0, or the negated error number: `-ESRCH` when there is no process.
    """
    comptime assert CompilationTarget.is_macos()
    var queue = _result(Int(external_call["kqueue", Int32]()))
    if queue < 0:
        return queue
    var change = stack_allocation[_KEVENT_WORDS, Int]()
    _set_event(change, pid, _EVFILT_PROC, _EV_ADD, _NOTE_EXIT)
    var rc = _kevent(queue, Int(change), 1, 0, 0, 0)
    if rc < 0:
        _ = external_call["close", Int32](Int32(queue))
        return rc
    var thread = stack_allocation[1, Int]()
    var start = stack_allocation[3, Int]()
    start[unsafe_offset=0] = queue
    start[unsafe_offset=1] = 0
    start[unsafe_offset=2] = 0
    var mask = _set_mask(_SIG_SETMASK, UInt32.max)
    rc = Int(
        external_call["pthread_create", Int32](
            Int(thread), Int(0), _await_exit, start
        )
    )
    _ = _set_mask(_SIG_SETMASK, mask)
    start[unsafe_offset=1] = 1
    while rc + start[unsafe_offset=2] == 0:
        _ = external_call["usleep", Int32](UInt32(10))
    return -rc


def _set_flags(fd: Int, nonblocking: Bool):
    """Close a descriptor on exec, and make it non-blocking if asked."""
    comptime assert CompilationTarget.is_macos()
    _ = external_call["fcntl", Int32, num_fixed_args=2](
        Int32(fd), _F_SETFD, _FD_CLOEXEC
    )
    if nonblocking:
        _ = external_call["fcntl", Int32, num_fixed_args=2](
            Int32(fd), _F_SETFL, _O_NONBLOCK
        )


def socket(domain: Int32, kind: Int32) -> Int:
    """Open a non-blocking socket, closed on exec: `SOCK_NONBLOCK` and
    `SOCK_CLOEXEC`.

    Args:
        domain: The address family, such as `AF_INET`.
        kind: The type, such as `SOCK_STREAM`.

    Returns:
        The descriptor, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var fd = _result(
        Int(external_call["socket", Int32](domain, kind, Int32(0)))
    )
    if fd >= 0:
        _set_flags(fd, True)
    return fd


def accept(fd: Int) -> Int:
    """Accept a connection as a non-blocking socket, closed on exec, as
    `accept4` does.

    Args:
        fd: The listening socket.

    Returns:
        The new descriptor, or the negated error number.
    """
    comptime assert CompilationTarget.is_macos()
    var client = _result(
        Int(external_call["accept", Int32](Int32(fd), Int(0), Int(0)))
    )
    if client >= 0:
        _set_flags(client, True)
    return client


def pipe() -> Tuple[Int, Int]:
    """Open a pipe, closed on exec, as `pipe2` does.

    Returns:
        The read end and the write end, or two negated error numbers.
    """
    comptime assert CompilationTarget.is_macos()
    var fds = stack_allocation[2, Int32]()
    var rc = _result(Int(external_call["pipe", Int32](Int(fds))))
    if rc < 0:
        return (rc, rc)
    _set_flags(Int(fds[unsafe_offset=0]), False)
    _set_flags(Int(fds[unsafe_offset=1]), False)
    return (Int(fds[unsafe_offset=0]), Int(fds[unsafe_offset=1]))


def event_pair() -> Tuple[Int, Int]:
    """Open two connected descriptors that stand for an `eventfd`.

    The first one can be read after a write to the second one. It can be
    written at any time, as an `eventfd`. Both are non-blocking, and closed
    on exec.

    Returns:
        The descriptor to watch and the one to write, or two negated error
        numbers.
    """
    comptime assert CompilationTarget.is_macos()
    comptime AF_UNIX: Int32 = 1
    comptime SOCK_STREAM: Int32 = 1
    var fds = stack_allocation[2, Int32]()
    var rc = _result(
        Int(
            external_call["socketpair", Int32](
                AF_UNIX, SOCK_STREAM, Int32(0), fds.unsafe_bitcast[NoneType]()
            )
        )
    )
    if rc < 0:
        return (rc, rc)
    _set_flags(Int(fds[unsafe_offset=0]), True)
    _set_flags(Int(fds[unsafe_offset=1]), True)
    return (Int(fds[unsafe_offset=0]), Int(fds[unsafe_offset=1]))
