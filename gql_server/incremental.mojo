# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Incremental delivery: the results of `@defer` and `@stream`, and their
`multipart/mixed` body.

Port of the incremental parts of Apollo Server 6.0.1: `formatSubsequentResult`
of `requestPipeline.ts`, `utils/completePendingOnAbort.ts`, and
`writeMultipartBody` and the 406 errors of `runHttpQuery.ts`.

The execution is `gql_execution.incremental`, a port of graphql-js 17. The
format of the payloads is `multipart/mixed; incrementalSpec=v0.2`.

**Differences from upstream.**
- Upstream runs every operation with
  `experimentalExecuteRootSelectionSet`. Here an operation runs
  incrementally only when its document has a `@defer` or a `@stream`
  directive. Another document gives the same single result either way.
- A `SubsequentPayload` is the JSON text of the payload. A plugin can read
  or replace the text. Upstream gives the payload object.
"""

from gql_execution.incremental import SubsequentResultStream
from gql_execution.incremental_results import (
    IncrementalResult,
    SubsequentIncrementalExecutionResult,
    write_path,
)
from gql_json.writer import stringify
from gql_language.ast import Document, Kind
from gql_language.error import quote_json_string

comptime MULTIPART_MIXED_NO_INCREMENTAL_SPEC = "multipart/mixed"
"""`MEDIA_TYPES.MULTIPART_MIXED_NO_INCREMENTAL_SPEC`."""
comptime MULTIPART_MIXED_INCREMENTAL = "multipart/mixed; incrementalSpec=v0.2"
"""`MEDIA_TYPES.MULTIPART_MIXED_INCREMENTAL`: the format that the server
writes."""
comptime MULTIPART_MIXED_LEGACY_DEFER_SPEC = (
    "multipart/mixed; deferSpec=20220824"
)
"""`MEDIA_TYPES.MULTIPART_MIXED_LEGACY_DEFER_SPEC`: the format of Apollo
Server 4 and 5. It is here only to tell a client that it is gone."""

comptime _NOT_ACCEPTED_PREFIX = (
    "Apollo Server received an operation that uses incremental delivery"
    " (@defer or @stream), but "
)
comptime _NOT_ACCEPTED_SUFFIX = (
    " To enable incremental delivery support, add the HTTP header 'Accept: "
    + MULTIPART_MIXED_INCREMENTAL
    + "'."
)
comptime LEGACY_FORMAT_MESSAGE = (
    _NOT_ACCEPTED_PREFIX
    + "the client asked for the legacy incremental delivery format ('"
    + MULTIPART_MIXED_LEGACY_DEFER_SPEC
    + "'), which is no longer supported by Apollo Server."
    + _NOT_ACCEPTED_SUFFIX
)
"""The 406 error for a client that accepts only the legacy format."""
comptime OTHER_SPEC_MESSAGE = (
    _NOT_ACCEPTED_PREFIX
    + "the client accepts multipart/mixed HTTP responses only without the"
    " 'incrementalSpec=v0.2' parameter or with a different"
    " 'incrementalSpec' version, and Apollo Server only supports"
    " 'incrementalSpec=v0.2'."
    + _NOT_ACCEPTED_SUFFIX
)
"""The 406 error for a client that accepts another `multipart/mixed`."""
comptime NOT_ACCEPTED_MESSAGE = (
    _NOT_ACCEPTED_PREFIX
    + "the client does not accept multipart/mixed HTTP responses."
    + _NOT_ACCEPTED_SUFFIX
)
"""The 406 error for a client that takes no multipart."""

comptime BATCH_NOT_SUPPORTED_MESSAGE = (
    "Incremental delivery is not implemented for batch requests"
)
"""The error of `runHttpQuery` for an incremental response in a batch."""

comptime PART_HEAD = "content-type: application/json; charset=utf-8\r\n\r\n"
"""The field of each part, and the empty line after it."""


def uses_incremental_delivery(document: Document) -> Bool:
    """Tell if a document has a `@defer` or a `@stream` directive.

    Args:
        document: The document.

    Returns:
        True when a directive of the document is `defer` or `stream`.
    """
    var index = 0
    while index < len(document.nodes):
        if document.kind(index) == Kind.DIRECTIVE:
            var name = document.name(index)
            if name == "defer" or name == "stream":
                return True
        index += 1
    return False


struct SubsequentPayload(Movable):
    """One subsequent payload, formatted: graphql-js
    `FormattedSubsequentIncrementalExecutionResult`."""

    var json: String
    """The JSON text of the payload. A plugin can replace it."""
    var has_next: Bool
    """The `hasNext` of the payload: whether another payload follows."""

    def __init__(out self, var json: String, has_next: Bool):
        """Make a payload.

        Args:
            json: Its JSON text.
            has_next: Its `hasNext`.
        """
        self.json = json^
        self.has_next = has_next


struct IncrementalResults(Movable):
    """The subsequent results of a response."""

    var stream: SubsequentResultStream
    """The subsequent results of `experimental_execute_incrementally`."""
    var pending_ids: Optional[List[String]]
    """For a request with an abort signal: the ids of the deferred
    fragments and the streams that are not complete."""
    var finished: Bool
    """Whether the last payload is out, or the results are closed."""

    def __init__(
        out self,
        var stream: SubsequentResultStream,
        var pending_ids: Optional[List[String]] = None,
    ):
        """Hold the results of an execution.

        Args:
            stream: The stream of the subsequent results.
            pending_ids: The ids of the `pending` of the initial result,
                for a request with an abort signal.
        """
        self.stream = stream^
        self.pending_ids = pending_ids^
        self.finished = False

    def close(mut self):
        """Stop the results, as upstream `return()` of the generator."""
        self.stream.close()
        self.finished = True

    def track(mut self, result: SubsequentIncrementalExecutionResult):
        """Update `pending_ids` for a payload: upstream
        `completePendingOnAbort`. Without a signal, do nothing.

        Args:
            result: The payload.
        """
        if not self.pending_ids:
            return
        ref ids = self.pending_ids.value()
        for ref pending in result.pending:
            ids.append(pending.id)
        for ref completed in result.completed:
            var index = 0
            # Each id that completes is pending, so the search ends.
            while ids[index] != completed.id:
                index += 1
            _ = ids.pop(index)


def write_entry(
    mut out: String, entry: IncrementalResult, errors: Optional[String]
):
    """Write one entry of `incremental`, with its errors formatted.

    Args:
        out: The text to append to.
        entry: The entry.
        errors: The JSON array of its formatted errors, if it has errors.
    """
    out += '{"id":' + quote_json_string(entry.id)
    out += ',"items":' if entry.is_stream else ',"data":'
    out += stringify(entry.document, entry.root)
    if errors:
        out += ',"errors":' + errors.value()
    if entry.sub_path:
        out += ',"subPath":'
        write_path(out, entry.sub_path)
    out += "}"


def first_part(initial_json: StringSpan, has_next: Bool) -> String:
    """Write the first part of the body: upstream `writeMultipartBody`.

    Args:
        initial_json: The JSON text of the initial result.
        has_next: Its `hasNext`.

    Returns:
        The bytes of the first part and the delimiter after it.
    """
    var out = String("\r\n---\r\n")
    out += PART_HEAD
    out += initial_json
    out += "\r\n---\r\n" if has_next else "\r\n-----\r\n"
    return out^


def next_part(payload: SubsequentPayload) -> String:
    """Write the part of one subsequent payload: upstream
    `writeMultipartBody`.

    Args:
        payload: The payload.

    Returns:
        The bytes of the part and the delimiter after it.
    """
    var out = String(PART_HEAD)
    out += payload.json
    out += "\r\n---\r\n" if payload.has_next else "\r\n-----\r\n"
    return out^
