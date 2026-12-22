# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The response mode of a request, from its `Accept` header.

Port of `SingleContentType`, `StreamContentType`, `ResponseMode` and
`RequestAccepts::negotiate` of hive-router 0.6.2 `pipeline/header.rs`, with
the `Accept` parser of headers-accept 0.3.0 (MIT) that upstream calls.

The media ranges are sorted by specificity, then by `q`, and the sort is
stable. For each type that the router can send, the most specific range
that matches gives its quality, as RFC 9110 section 12.5.1. A range matches
when its type and its subtype match, and when the type has each of its
parameters. The names are not case-sensitive, and `q`, `boundary` and
`charset` do not count. A `q` of 0 refuses a type, whatever `*/*` says. The
type with the best quality wins, then the one whose range comes first, then
the one the router lists first. When nothing is left, the status is 406.

`multipart/mixed` has two formats for `@defer`: `incrementalSpec=v0.2` and
the older `deferSpec=20220824`. The client can name one of them. A plain
`multipart/mixed` accepts both, and gets the first one.

**Differences from upstream.** There is no Laboratory, so a browser
`Accept` header negotiates as when upstream turns the Laboratory off. The
media type parser is a small one: a type, a subtype with an optional
`+suffix`, and parameters with token or quoted values.
"""

from gql_router.pipeline import PipelineError, client_error


@fieldwise_init
struct SingleContentType(Equatable, ImplicitlyCopyable, Writable):
    """A content type for one response, as upstream `SingleContentType`."""

    var value: UInt8
    """The index; see `is_valid`."""

    comptime JSON = SingleContentType(0)
    """`application/json`."""
    comptime GRAPHQL_RESPONSE_JSON = SingleContentType(1)
    """`application/graphql-response+json`."""

    def is_valid(self) -> Bool:
        """Tell if the index names a content type.

        Returns:
            True for the two types.
        """
        return self.value <= 1

    def write_to(self, mut writer: Some[Writer]):
        """Write the media type.

        Args:
            writer: The destination.
        """
        if self == SingleContentType.JSON:
            writer.write("application/json")
        else:
            writer.write("application/graphql-response+json")


@fieldwise_init
struct StreamContentType(Equatable, ImplicitlyCopyable, Writable):
    """A content type for a stream, as upstream `StreamContentType`."""

    var value: UInt8
    """The index; see `is_valid`."""

    comptime INCREMENTAL_DELIVERY = StreamContentType(0)
    """`multipart/mixed`: GraphQL incremental delivery."""
    comptime SSE = StreamContentType(1)
    """`text/event-stream`: GraphQL over SSE, distinct connections."""
    comptime APOLLO_MULTIPART_HTTP = StreamContentType(2)
    """`multipart/mixed;subscriptionSpec="1.0"`: Apollo multipart HTTP."""
    comptime INCREMENTAL_DELIVERY_SPEC = StreamContentType(3)
    """`multipart/mixed`, and the client named `incrementalSpec=v0.2`."""
    comptime INCREMENTAL_DELIVERY_LEGACY = StreamContentType(4)
    """`multipart/mixed`, in the older format `deferSpec=20220824`."""

    def is_valid(self) -> Bool:
        """Tell if the index names a content type.

        Returns:
            True for the five types.
        """
        return self.value <= 4

    def carries_defer(self) -> Bool:
        """Tell if the parts of a `@defer` response can go out in this type,
        as upstream `defer_format`.

        Returns:
            False for Apollo multipart HTTP, which is for subscriptions.
        """
        return self != StreamContentType.APOLLO_MULTIPART_HTTP

    def write_to(self, mut writer: Some[Writer]):
        """Write the media type, as upstream `strum` names it.

        Args:
            writer: The destination.
        """
        if self == StreamContentType.INCREMENTAL_DELIVERY:
            writer.write("multipart/mixed")
        elif self == StreamContentType.SSE:
            writer.write("text/event-stream")
        elif self == StreamContentType.APOLLO_MULTIPART_HTTP:
            writer.write('multipart/mixed;subscriptionSpec="1.0"')
        elif self == StreamContentType.INCREMENTAL_DELIVERY_SPEC:
            writer.write("multipart/mixed;incrementalSpec=v0.2")
        else:
            writer.write("multipart/mixed;deferSpec=20220824")


@fieldwise_init
struct ResponseMode(Equatable, ImplicitlyCopyable, Writable):
    """What a client accepts, as upstream `ResponseMode`."""

    var has_single: Bool
    """Whether the client accepts one response."""
    var single: SingleContentType
    """The type of one response, when `has_single`."""
    var has_stream: Bool
    """Whether the client accepts a stream."""
    var stream: StreamContentType
    """The type of a stream, when `has_stream`."""

    def __eq__(self, other: Self) -> Bool:
        """Compare two modes; a type that is not accepted is ignored.

        Args:
            other: The other mode.

        Returns:
            True when both accept the same types.
        """
        if self.has_single != other.has_single:
            return False
        if self.has_stream != other.has_stream:
            return False
        if self.has_single and self.single != other.single:
            return False
        return not self.has_stream or self.stream == other.stream

    @staticmethod
    def json() -> ResponseMode:
        """Return the mode of an error before the negotiation.

        Returns:
            `SingleOnly(application/json)`.
        """
        return ResponseMode(
            True,
            SingleContentType.JSON,
            False,
            StreamContentType.INCREMENTAL_DELIVERY,
        )

    def can_single(self) -> Bool:
        """Tell if one response is accepted.

        Returns:
            True for `SingleOnly` and `Dual`.
        """
        return self.has_single

    def can_stream(self) -> Bool:
        """Tell if a stream is accepted.

        Returns:
            True for `StreamOnly` and `Dual`.
        """
        return self.has_stream

    def stream_only(self) -> Bool:
        """Tell if only a stream is accepted.

        Returns:
            True for `StreamOnly`.
        """
        return self.has_stream and not self.has_single

    def prefer_status_ok_for_errors(self) -> Bool:
        """Tell if an error answers 200, as upstream.

        Returns:
            True when the single type is `application/json`.
        """
        return self.has_single and self.single == SingleContentType.JSON

    def write_to(self, mut writer: Some[Writer]):
        """Write the mode as upstream `Debug` names it.

        Args:
            writer: The destination.
        """
        if self.has_single and self.has_stream:
            writer.write("Dual(", self.single, ", ", self.stream, ")")
        elif self.has_single:
            writer.write("SingleOnly(", self.single, ")")
        else:
            writer.write("StreamOnly(", self.stream, ")")


struct MediaRange(Copyable, Movable):
    """One media range of an `Accept` header, or one type the router
    sends."""

    var type: String
    """The type, in lower case; `*` for any."""
    var subtype: String
    """The subtype without its suffix, in lower case; `*` for any."""
    var suffix: String
    """The suffix after `+`, in lower case, or empty."""
    var names: List[String]
    """The parameter names except `q`, in lower case."""
    var values: List[String]
    """The parameter values without quotes, parallel to `names`."""
    var quality: Int
    """The `q` parameter in thousandths; 1000 when it is missing or bad."""

    def __init__(out self):
        """Make an empty range."""
        self.type = String()
        self.subtype = String()
        self.suffix = String()
        self.names = List[String]()
        self.values = List[String]()
        self.quality = 1000

    def specificity(self) -> Int:
        """Return the specificity, as headers-accept `parse_specificity`.

        Returns:
            One for a type that is not `*`, one for a subtype that is not
            `*`, and one for each parameter except `q`.
        """
        var count = len(self.names)
        if self.type != "*":
            count += 1
        if self.subtype != "*":
            count += 1
        return count

    def compared(self, available: MediaRange) -> Int:
        """Match this range with a type, as upstream `entry_quality`.

        Args:
            available: The type that the router can send.

        Returns:
            How many parameters of the range the type has, or -1 when the
            range does not match. `boundary` and `charset` do not count.
        """
        if self.type != "*" and self.type != available.type:
            return -1
        if self.subtype != "*" and (
            self.subtype != available.subtype or self.suffix != available.suffix
        ):
            return -1
        var count = 0
        for index in range(len(self.names)):
            ref name = self.names[index]
            if name == "boundary" or name == "charset":
                continue
            var found = False
            for other in range(len(available.names)):
                if available.names[other] == name:
                    found = available.values[other] == _lower(
                        self.values[index]
                    )
            if not found:
                return -1
            count += 1
        return count


def _lower(text: StringSpan) -> String:
    """Return the text with ASCII letters in lower case."""
    return String(text).lower()


def _is_token(text: StringSpan) -> Bool:
    """Tell if the text is a non-empty RFC 9110 token."""
    var bytes = text.as_bytes()
    if len(bytes) == 0:
        return False
    var index = 0
    while index < len(bytes):
        var byte = bytes[index]
        index += 1
        var ok = (
            (byte >= 48 and byte <= 57)
            or (byte >= 65 and byte <= 90)
            or (byte >= 97 and byte <= 122)
            or chr(Int(byte)) in StringSpan("!#$%&'*+-.^_`|~")
        )
        if not ok:
            return False
    return True


def _quality(text: String) -> Int:
    """Read a `q` value in thousandths, as headers-accept `QValue`; -1 for
    a bad value."""
    if text == "0":
        return 0
    if text == "1":
        return 1000
    var bytes = text.as_bytes()
    if len(bytes) < 2 or len(bytes) > 5 or bytes[1] != UInt8(ord(".")):
        return -1
    var number = 0
    for index in range(2, len(bytes)):
        if bytes[index] < 48 or bytes[index] > 57:
            return -1
        number = number * 10 + Int(bytes[index] - 48)
    for _ in range(len(bytes), 5):
        number *= 10
    if bytes[0] == UInt8(ord("1")) and number == 0:
        return 1000
    if bytes[0] == UInt8(ord("0")):
        return number
    return -1


def parse_media_range(text: StringSpan) raises -> MediaRange:
    """Parse one media type or range, as mediatype `MediaTypeBuf`.

    Args:
        text: Such as `multipart/mixed; boundary="-"; q=0.5`.

    Returns:
        The range. A bad `q` is 1000, as headers-accept reads it.

    Raises:
        Error: When the text is not a media type.
    """
    var parts = List[String]()
    var current = String()
    var quoted = False
    var escaped = False
    for byte in text.as_bytes():
        var c = chr(Int(byte))
        if escaped:
            escaped = False
        elif quoted and byte == UInt8(ord("\\")):
            escaped = True
            continue
        elif byte == UInt8(ord('"')):
            quoted = not quoted
        elif byte == UInt8(ord(";")) and not quoted:
            parts.append(current)
            current = String()
            continue
        current += c
    if quoted:
        raise Error("unterminated quoted string")
    parts.append(current)
    var media = MediaRange()
    var head = String(parts[0].strip())
    var slash = head.find("/").or_else(-1)
    if slash < 0:
        raise Error("missing subtype")
    media.type = _lower(head[byte=:slash])
    var subtype = _lower(head[byte = slash + 1 :])
    var plus = subtype.find("+").or_else(-1)
    if plus >= 0:
        media.suffix = String(subtype[byte = plus + 1 :])
        var base = String(subtype[byte=:plus])
        subtype = base^
        if not _is_token(media.suffix):
            raise Error("bad suffix")
    media.subtype = subtype
    if not _is_token(media.type) or not _is_token(media.subtype):
        raise Error("bad type")
    for index in range(1, len(parts)):
        var param = String(parts[index].strip())
        var equals = param.find("=").or_else(-1)
        if equals <= 0:
            raise Error("bad parameter")
        var name = _lower(param[byte=:equals].strip())
        var value = String(param[byte = equals + 1 :].strip())
        if (
            value.byte_length() >= 2
            and value.startswith('"')
            and value.endswith('"')
        ):
            var inner = String(value[byte = 1 : value.byte_length() - 1])
            value = inner^
        elif not _is_token(value):
            raise Error("bad parameter value")
        if not _is_token(name):
            raise Error("bad parameter name")
        if name == "q":
            var quality = _quality(value)
            media.quality = 1000 if quality < 0 else quality
        else:
            media.names.append(name^)
            media.values.append(value^)
    return media^


def parse_accept(header: StringSpan) raises -> List[MediaRange]:
    """Parse an `Accept` header and sort its ranges, as headers-accept
    `Accept::parse`.

    Args:
        header: The header value. Commas in quotes do not split.

    Returns:
        The ranges, the most specific first, then the highest `q`; equal
        ranges keep their order.

    Raises:
        Error: When a range is not a media type.
    """
    var out = List[MediaRange]()
    var start = 0
    var quoted = False
    var bytes = header.as_bytes()
    var index = 0
    while index <= len(bytes):
        var end = index == len(bytes)
        if not end and quoted and bytes[index] == UInt8(ord("\\")):
            index = min(index + 2, len(bytes))
            continue
        if not end and bytes[index] == UInt8(ord('"')):
            quoted = not quoted
        if end or (bytes[index] == UInt8(ord(",")) and not quoted):
            var segment = String(header[byte=start:index].strip())
            if segment.byte_length() > 0:
                out.append(parse_media_range(segment))
            start = index + 1
        index += 1
    # A stable insertion sort by (specificity, quality), descending.
    for position in range(1, len(out)):
        var moving = position
        while moving > 0 and _before(out[moving], out[moving - 1]):
            out.swap_elements(moving, moving - 1)
            moving -= 1
    return out^


def _before(a: MediaRange, b: MediaRange) -> Bool:
    """Tell if `a` sorts strictly before `b`."""
    if a.specificity() != b.specificity():
        return a.specificity() > b.specificity()
    return a.quality > b.quality


@fieldwise_init
struct Quality(ImplicitlyCopyable, Movable):
    """How much a client wants a type, as upstream `Quality`."""

    var q: Int
    """The `q` in thousandths; 0 when the client refuses the type."""
    var entry: Int
    """The range that decided it. On a tie the first range wins."""
    var named: Bool
    """Whether that range names a parameter of the type."""

    @staticmethod
    def none() -> Quality:
        """Return the quality of a type that the client does not accept.

        Returns:
            A quality with a `q` of 0.
        """
        return Quality(0, 0, False)

    def beats(self, other: Quality) -> Bool:
        """Tell if the client wants this type more than another one.

        Args:
            other: The other quality.

        Returns:
            True for a higher `q`, or for the same `q` from an earlier
            range.
        """
        return self.q > other.q or (
            self.q == other.q and self.entry < other.entry
        )


def quality(accept: List[MediaRange], available: MediaRange) -> Quality:
    """Return the quality of a type, as upstream `quality`: the most
    specific range that matches decides.

    Args:
        accept: The sorted ranges of the client.
        available: The type that the router can send.

    Returns:
        The quality; its `q` is 0 when no range matches, or when the range
        that decides refuses the type.
    """
    var best = Quality.none()
    var most = -1
    for entry in range(len(accept)):
        ref media = accept[entry]
        var compared = media.compared(available)
        if compared < 0:
            continue
        # A type, then a subtype, then each parameter.
        var specificity = compared
        if media.type != "*":
            specificity += 1 << 20
        if media.subtype != "*":
            specificity += 1 << 19
        if specificity > most:
            most = specificity
            best = Quality(media.quality, entry, compared > 0)
    return best


def best_of(qualities: List[Quality]) -> Int:
    """Return the type that the client wants most, as upstream `best`.

    Args:
        qualities: The quality of each type, in the order of the router.

    Returns:
        Its index, or -1 when the client refuses every type.
    """
    var best = -1
    for index in range(len(qualities)):
        if qualities[index].q > 0 and (
            best < 0 or qualities[index].beats(qualities[best])
        ):
            best = index
    return best


def _type(
    type: String,
    subtype: String,
    suffix: String = "",
    name: String = "",
    value: String = "",
) -> MediaRange:
    """Make a type that the router sends."""
    var media = MediaRange()
    media.type = type
    media.subtype = subtype
    media.suffix = suffix
    if name:
        media.names.append(name)
        media.values.append(value)
    return media^


def negotiate(accept_header: StringSpan) raises PipelineError -> ResponseMode:
    """Agree on a response mode, as upstream `RequestAccepts::negotiate`.

    Args:
        accept_header: The `Accept` header; empty is `*/*`.

    Returns:
        The single type and the stream type that the client accepts.

    Raises:
        PipelineError: `INVALID_HEADER` (400) for a bad header, and
            `NOT_ACCEPTABLE` (406) when the client accepts no type of the
            router.
    """
    var header = String(accept_header)
    if header.byte_length() == 0:
        header = "*/*"
    var accept: List[MediaRange]
    try:
        accept = parse_accept(header)
    except:
        raise client_error(
            "Header 'accept' has invalid value", "INVALID_HEADER", 400
        )
    var single = best_of(
        [
            quality(accept, _type("application", "json")),
            quality(accept, _type("application", "graphql-response", "json")),
        ]
    )
    # `multipart/mixed` goes out in a format that the client accepts, as
    # upstream `incremental_delivery`.
    var spec = quality(
        accept, _type("multipart", "mixed", "", "incrementalspec", "v0.2")
    )
    var legacy = quality(
        accept, _type("multipart", "mixed", "", "deferspec", "20220824")
    )
    var incremental = StreamContentType.INCREMENTAL_DELIVERY
    var multipart = spec
    if best_of([spec, legacy]) == 1:
        incremental = StreamContentType.INCREMENTAL_DELIVERY_LEGACY
        multipart = legacy
    elif spec.named:
        incremental = StreamContentType.INCREMENTAL_DELIVERY_SPEC
    var stream = best_of(
        [
            multipart,
            quality(accept, _type("text", "event-stream")),
            quality(
                accept,
                _type("multipart", "mixed", "", "subscriptionspec", "1.0"),
            ),
        ]
    )
    if single < 0 and stream < 0:
        raise not_acceptable()
    var stream_type = incremental
    if stream > 0:
        stream_type = StreamContentType(UInt8(stream))
    return ResponseMode(
        single >= 0,
        SingleContentType(UInt8(max(single, 0))),
        stream >= 0,
        stream_type,
    )


def not_acceptable() -> PipelineError:
    """Make the error of a client that accepts no response type, as
    upstream `ClientPipelineError::NotAcceptable`.

    Returns:
        The error, with status 406.
    """
    return client_error(
        "None of the response types in the Accept header can be sent",
        "NOT_ACCEPTABLE",
        406,
    )
