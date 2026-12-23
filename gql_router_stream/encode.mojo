# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The bytes of a streamed response to a client.

Port of hive-router 0.6.2 `pipeline/sse.rs` (`create_stream`) and
`pipeline/multipart_subscribe.rs`
(`create_incremental_delivery_stream`,
`create_apollo_multipart_http_stream`), and the content types of
`shared_state.rs`.

- **SSE:** each result is `event: next`, `data:` and the JSON. The end is
  `event: complete`. A heartbeat is the comment `:`.
- **Incremental delivery:** each result is one part of
  `multipart/mixed;boundary="-"` with `Content-Type: application/json`.
  The end is the close delimiter `-----`.
- **Apollo multipart HTTP:** each result is one part of
  `multipart/mixed;boundary="graphql";subscriptionSpec=1.0`, in the
  form `{"payload":...}`. A heartbeat is the part `{}`. The end is
  `--graphql--`.

A multipart stream starts with its open delimiter. The delimiter that
closes a part goes out with the part, and not before the next one, because
a client gives a part to the application only when it reads that delimiter.

Upstream sends a heartbeat after 10 seconds without a result, for SSE and
for Apollo multipart HTTP. `HEARTBEAT_MS` is that time.
"""

from gql_router_stream.negotiate import StreamContentType


comptime HEARTBEAT_MS = 10000
"""The quiet time before a heartbeat, as upstream: 10 seconds."""
comptime SSE_CONTENT_TYPE = "text/event-stream"
"""The content type of an SSE stream, as upstream `SSE_HEADER`."""
comptime INCREMENTAL_DELIVERY_CONTENT_TYPE = 'multipart/mixed;boundary="-"'
"""The content type of an incremental delivery stream."""
comptime INCREMENTAL_DELIVERY_DEFER_CONTENT_TYPE = (
    'multipart/mixed;boundary="-";incrementalSpec=v0.2'
)
"""The content type of a `@defer` response."""
comptime INCREMENTAL_DELIVERY_LEGACY_DEFER_CONTENT_TYPE = (
    'multipart/mixed;boundary="-";deferSpec=20220824'
)
"""The content type of a `@defer` response in the older format."""
comptime APOLLO_MULTIPART_HTTP_CONTENT_TYPE = (
    'multipart/mixed;boundary="graphql";subscriptionSpec=1.0'
)
"""The content type of an Apollo multipart HTTP stream."""
comptime _PART_HEADERS = "\r\nContent-Type: application/json\r\n\r\n"
"""The headers of a part. The first line break ends the delimiter."""


def _append(mut out: List[UInt8], text: StringSpan):
    """Append the bytes of a text."""
    out.extend(text.as_bytes())


@fieldwise_init
struct StreamFormat(ImplicitlyCopyable, Movable):
    """The framing of one stream content type."""

    var type: StreamContentType
    """The content type."""

    def content_type(self) -> StaticString:
        """Return the `Content-Type` of the stream.

        Returns:
            The content type, as upstream sends it.
        """
        if self.type == StreamContentType.SSE:
            return SSE_CONTENT_TYPE
        if self.type == StreamContentType.APOLLO_MULTIPART_HTTP:
            return APOLLO_MULTIPART_HTTP_CONTENT_TYPE
        return INCREMENTAL_DELIVERY_CONTENT_TYPE

    def defer_content_type(self, deferred: Bool) -> StaticString:
        """Return the `Content-Type` of a response to a query or a mutation,
        as upstream `defer_content_type`.

        Args:
            deferred: Whether parts follow the first one. Without them, a
                client that named no format gets plain `multipart/mixed`.

        Returns:
            The content type, with the `@defer` format of its parts.
        """
        if self.type == StreamContentType.INCREMENTAL_DELIVERY_LEGACY:
            return INCREMENTAL_DELIVERY_LEGACY_DEFER_CONTENT_TYPE
        if self.type == StreamContentType.INCREMENTAL_DELIVERY_SPEC or (
            self.type == StreamContentType.INCREMENTAL_DELIVERY and deferred
        ):
            return INCREMENTAL_DELIVERY_DEFER_CONTENT_TYPE
        return self.content_type()

    def has_heartbeat(self) -> Bool:
        """Tell if the stream sends heartbeats.

        Returns:
            True for SSE and Apollo multipart HTTP.
        """
        return (
            self.type == StreamContentType.SSE
            or self.type == StreamContentType.APOLLO_MULTIPART_HTTP
        )

    def begin(self, mut out: List[UInt8]):
        """Append the start of the stream: the open delimiter of a multipart
        stream.

        Args:
            out: The destination.
        """
        if self.type == StreamContentType.APOLLO_MULTIPART_HTTP:
            _append(out, "--graphql")
        elif self.type != StreamContentType.SSE:
            _append(out, "---")

    def result(self, mut out: List[UInt8], json: Span[UInt8, _]):
        """Append one result.

        Args:
            out: The destination.
            json: The JSON of the result.
        """
        if self.type == StreamContentType.SSE:
            _append(out, "event: next\ndata: ")
            out.extend(json)
            _append(out, "\n\n")
            return
        _append(out, _PART_HEADERS)
        if self.type == StreamContentType.APOLLO_MULTIPART_HTTP:
            _append(out, '{"payload":')
            out.extend(json)
            _append(out, "}\r\n--graphql")
        else:
            out.extend(json)
            _append(out, "\r\n---")

    def heartbeat(self, mut out: List[UInt8]):
        """Append one heartbeat; nothing for incremental delivery.

        Args:
            out: The destination.
        """
        if self.type == StreamContentType.SSE:
            _append(out, ":\n\n")
        elif self.type == StreamContentType.APOLLO_MULTIPART_HTTP:
            _append(out, _PART_HEADERS)
            _append(out, "{}\r\n--graphql")

    def end(self, mut out: List[UInt8]):
        """Append the end of the stream. The last delimiter of a multipart
        stream becomes its close delimiter.

        Args:
            out: The destination.
        """
        if self.type == StreamContentType.SSE:
            _append(out, "event: complete\n\n")
        else:
            _append(out, "--")
