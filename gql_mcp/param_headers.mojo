# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The `x-mcp-header` annotations of operation variables (SEP-2243).

An annotated tool parameter tells a Streamable HTTP client to send its
value also in an `Mcp-Param-<name>` header field. Then a proxy can route a
call, or count it, and does not read the body.

Port of Apollo MCP Server 2.4.0 (4f4e239)
`crates/apollo-mcp-server/src/operations/param_headers.rs`, `ParamHeaders`.

Differences from upstream:

- The upstream server compares the header fields with the arguments when a
  client uses protocol version 2026-07-28. This server speaks the versions
  to 2025-11-25, for which upstream does not compare them either.
- The upstream logs a warning for a configured operation that is not
  loaded. This module logs nothing.
- An error is an `Error` with the upstream text.
"""

comptime X_MCP_HEADER = "x-mcp-header"
"""The JSON Schema keyword that marks a parameter."""


def _is_tchar(byte: UInt8) -> Bool:
    """Whether a byte is a `tchar` of RFC 9110 section 5.6.2."""
    var character = chr(Int(byte))
    return character in (
        "!#$%&'*+-.^_`|~0123456789"
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    )


def _is_token(name: StringSpan) -> Bool:
    """Whether every byte of a name is a `tchar`."""
    var bytes = name.as_bytes()
    var index = 0
    while index < len(bytes):
        if not _is_tchar(bytes[index]):
            return False
        index += 1
    return True


struct ParamHeaders(Copyable, Movable):
    """The header names of the variables of one operation."""

    var _names: Dict[String, String]
    """The header name of each variable, by the name without `$`."""

    def __init__(out self, names: Dict[String, String]) raises:
        """Make the annotations of an operation.

        Args:
            names: The header name of each variable. The key is the
                variable's name without `$`. The value is the `<name>` of
                `Mcp-Param-<name>`.

        Raises:
            Error: When a header name is empty or is not an HTTP token, or
                when two variables have the same header name. The case of
                the letters makes no difference.
        """
        self._names = Dict[String, String]()
        var seen = List[String]()
        for item in names.items():
            if item.value.byte_length() == 0:
                raise Error(
                    "header name for variable `"
                    + item.key
                    + "` must not be empty"
                )
            if not _is_token(item.value):
                raise Error(
                    "header name `"
                    + item.value
                    + "` for variable `"
                    + item.key
                    + "` is not a valid HTTP token"
                )
            var lower = item.value.lower()
            if lower in seen:
                raise Error(
                    "header name `"
                    + item.value
                    + "` is used by more than one variable (names are"
                    " case-insensitive)"
                )
            seen.append(lower^)
            self._names[item.key] = item.value.copy()

    def get(self, variable: String) -> Optional[String]:
        """Return the header name of a variable.

        Args:
            variable: The variable's name without `$`.

        Returns:
            The name, or `None` when the variable has no annotation.
        """
        return self._names.get(variable)

    def variables(self) -> List[String]:
        """Return the variables that have an annotation.

        Returns:
            The names without `$`.
        """
        var out = List[String]()
        for item in self._names.items():
            out.append(item.key.copy())
        return out^
