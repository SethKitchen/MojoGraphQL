<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# Kqueue

`gql_kqueue` gives the network packages the Linux calls that macOS does not have. Each function has the arguments and the results of the Linux call. The package is for macOS only: a program for another system that calls it does not compile.

You do not call this package yourself. `gql_http`, `gql_stream`, `gql_quic` and `gql_http3` call it on macOS. It needs only the Mojo standard library.

## Functions

`gql_kqueue.system` has these functions. A failure is the negated error number of macOS.

| Function | Linux call | macOS call |
| --- | --- | --- |
| `epoll_create()`, `epoll_ctl(...)`, `epoll_wait(...)` | `epoll` | `kqueue` and `kevent` |
| `signal_fd()`, `read_signal(fd)` | `signalfd` | `EVFILT_SIGNAL` |
| `die_with(pid)` | `prctl(PR_SET_PDEATHSIG)` | `EVFILT_PROC`, in a thread |
| `event_pair()` | `eventfd` | `socketpair` |
| `socket(domain, kind)`, `accept(fd)`, `pipe()` | `SOCK_NONBLOCK`, `SOCK_CLOEXEC`, `accept4`, `pipe2` | The plain call, then `fcntl` |
| `fork()`, `close(fd)` | The same calls | The same calls, and the table of queues |

## Queues and fork

An epoll descriptor survives `fork`. A `kqueue` does not: the child has no descriptor at its number.

So the package keeps a table of the open queues and of what each one watches. `fork()` opens the queues of the child again, at the same numbers. Use `fork()` and `close()` of this package with a queue, and not the C functions.

## Differences from epoll

- **Events:** there is only `EPOLLIN` and `EPOLLOUT`. The end of a stream and an error make a descriptor ready. The next `recv` or `send` tells which one it is.
- **Second add:** a second `EPOLL_CTL_ADD` of a descriptor changes its events. It does not fail with `EEXIST`.
- **Nested queues:** when the inner queue becomes quiet, the outer queue can report it one more time.

## License

This package ports no code. It is under the license of the project.
