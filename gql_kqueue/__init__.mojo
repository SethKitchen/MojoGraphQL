# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The Linux system calls of the network packages, on macOS.

`gql_http`, `gql_stream`, `gql_quic` and `gql_http3` are written for
`epoll`, `signalfd` and `eventfd`. The module `system` gives the same
calls through `kqueue`. The Linux builds do not use it.
"""
