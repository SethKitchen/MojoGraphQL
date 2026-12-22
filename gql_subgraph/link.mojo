# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Read the `@link` directives of a subgraph and apply their names.

Port of `@apollo/subgraph` 2.17.1 `src/link.ts` (MIT): find the `@link` to
the federation, link and connect specifications, read each `import` list,
and give the definitions of a specification the names of the schema.

**Differences from upstream.**

- `apply_link_naming` renames the text of the definitions, not their nodes.
  A name that is not a GraphQL name, such as the alias `"@a-b"`, is then a
  syntax error. Upstream raises the graphql-js error of the name, or none.
- `SpecLink` does not keep the URL or the node.
"""

from gql_language.ast import NO_NODE, Document, Kind, Role
from gql_subgraph.errors import (
    malformed_import_error,
    multiple_connect_links_error,
    multiple_federation_links_error,
    unknown_import_error,
    unsupported_connect_version_error,
    unsupported_federation_version_error,
)
from gql_subgraph.specs import (
    CONNECT_SPEC_IDENTITY,
    EARLIEST_CONNECT_VERSION,
    FEDERATION_SPEC_IDENTITY,
    LATEST_CONNECT_VERSION,
    LATEST_FEDERATION_VERSION,
    LINK_SPEC_IDENTITY,
    SpecDefinition,
    SpecVersion,
    connect_spec_definitions,
    federation_spec_definitions,
    link_spec_definitions,
)

comptime FEDERATION_NAMESPACE = "federation"
"""The default prefix of the federation names that are not imported."""

comptime LINK_NAMESPACE = "link"
"""The prefix of the link names that are not imported."""

comptime CONNECT_NAMESPACE = "connect"
"""The default prefix of the connect names that are not imported."""


struct LinkImports(Copyable, Movable):
    """The `import` list of a `@link`: a name for each imported element."""

    var names: List[String]
    """The names in the specification."""
    var aliases: List[String]
    """The names in the schema."""

    def __init__(out self):
        """Start with no imports."""
        self.names = List[String]()
        self.aliases = List[String]()

    def set(mut self, var name: String, var alias: String):
        """Import a name. A later import of the name replaces the first.

        Args:
            name: The name in the specification.
            alias: The name in the schema.
        """
        self.names.append(name^)
        self.aliases.append(alias^)

    def linked_name(self, namespace: String, canonical: String) -> String:
        """Return the name of an element in the schema, as upstream
        `linkedName`.

        Args:
            namespace: The prefix for a name that is not imported.
            canonical: The name in the specification; the name of a
                directive starts with `@`.

        Returns:
            The alias, or the name with the prefix. A directive with the
            name of its specification, such as `@connect`, has the prefix
            as its name.
        """
        var index = len(self.names) - 1
        while index >= 0:
            if self.names[index] == canonical:
                break
            index -= 1
        if index >= 0 and self.aliases[index] != "":
            return self.aliases[index]
        if canonical == "@" + String(CONNECT_NAMESPACE):
            return "@" + namespace
        if canonical.startswith("@"):
            return "@" + namespace + "__" + String(canonical[byte=1:])
        return namespace + "__" + canonical

    def linked_directive_name(self, namespace: String, name: String) -> String:
        """Return the name of a directive in the schema, as upstream
        `linkedDirectiveName`.

        Args:
            namespace: The prefix for a name that is not imported.
            name: The name in the specification, with no `@`.

        Returns:
            The name in the schema, without its first character, which is
            `@` in a correct alias.
        """
        var linked = self.linked_name(namespace, "@" + name)
        var bytes = linked.as_bytes()
        var index = 1
        while index < len(bytes) and bytes[index] & 0xC0 == 0x80:
            index += 1
        return String(linked[byte=index:])


@fieldwise_init
struct SpecLink(Copyable, Movable):
    """A `@link` to a specification that this package knows."""

    var version: SpecVersion
    """The linked version."""
    var namespace: String
    """The `as` argument, or the name of the specification."""
    var imports: LinkImports
    """The `import` list."""


def _schema_links(document: Document) -> List[Int]:
    """Return the `@link` directives of the schema definition and its
    extensions, in source order."""
    var links = List[Int]()
    var definition = document.first_child(document.root)
    while definition != NO_NODE:
        var kind = document.kind(definition)
        if kind == Kind.SCHEMA_DEFINITION or kind == Kind.SCHEMA_EXTENSION:
            var directive = document.child(definition, Role.DIRECTIVE)
            while directive != NO_NODE:
                if document.name(directive) == "link":
                    links.append(directive)
                directive = document.next_with_role(directive)
        definition = document.next_sibling(definition)
    return links^


def _argument(document: Document, directive: Int, name: StringSpan) -> Int:
    """Return the value node of an argument, or `NO_NODE`."""
    var argument = document.child(directive, Role.ARGUMENT)
    while argument != NO_NODE:
        if document.name(argument) == name:
            return document.child(argument, Role.VALUE)
        argument = document.next_with_role(argument)
    return NO_NODE


def _string_argument(
    document: Document, directive: Int, name: StringSpan
) -> Optional[String]:
    """Return the value of a string argument, or none."""
    var value = _argument(document, directive, name)
    if value == NO_NODE or document.kind(value) != Kind.STRING:
        return None
    return document.string_value(value)


def has_link_directive(document: Document) -> Bool:
    """Return whether the SDL has a `@link`, as upstream
    `hasLinkDirective`.

    Args:
        document: The SDL.

    Returns:
        True when the schema definition or an extension of it has a
        `@link`, to any specification.
    """
    return len(_schema_links(document)) > 0


def _links_to(document: Document, identity: String) -> List[Int]:
    """Return each `@link` whose URL is the identity, a slash and one last
    segment, as upstream `linksTo`."""
    var prefix = identity + "/"
    var links = _schema_links(document)
    var out = List[Int]()
    var index = 0
    while index < len(links):
        var url = _string_argument(document, links[index], "url").or_else(
            String("")
        )
        if url.startswith(prefix):
            var rest = String(url[byte = prefix.byte_length() :])
            if "/" not in rest.removesuffix("/"):
                out.append(links[index])
        index += 1
    return out^


def _parse_number(text: StringSpan) -> Int:
    """Return the value of decimal digits, or -1 for other text. A large
    number becomes a number above each known version."""
    var bytes = text.as_bytes()
    if len(bytes) == 0:
        return -1
    var number = 0
    var index = 0
    while index < len(bytes):
        var digit = Int(bytes[index]) - 48
        if digit < 0 or digit > 9:
            return -1
        number = min(number * 10 + digit, 1_000_000)
        index += 1
    return number


def _parse_version(url: String, identity: String) -> Optional[SpecVersion]:
    """Return the `vX.Y` version at the end of a URL, as upstream
    `parseVersion`."""
    var text = String(url[byte = identity.byte_length() + 1 :])
    var dot = text.find(".").or_else(-1)
    if dot < 0 or not text.startswith("v"):
        return None
    var major = _parse_number(text[byte=1:dot])
    var minor = _parse_number(text[byte = dot + 1 :])
    if major < 0 or minor < 0:
        return None
    return SpecVersion(major, minor)


def _import_field(
    document: Document, entry: Int, name: StringSpan
) raises -> Optional[String]:
    """Return a string field of an `import` object, or none when it has no
    such field."""
    var field = document.first_child(entry)
    while field != NO_NODE:
        if document.name(field) == name:
            var value = document.child(field, Role.VALUE)
            if document.kind(value) != Kind.STRING:
                raise malformed_import_error(document, entry)
            return document.string_value(value)
        field = document.next_sibling(field)
    return None


def _parse_imports(
    document: Document,
    directive: Int,
    definitions: List[SpecDefinition],
    specification: String,
) raises -> LinkImports:
    """Read the `import` list of a `@link`, as upstream `parseImports`."""
    var imports = LinkImports()
    var argument = _argument(document, directive, "import")
    if argument == NO_NODE:
        return imports^
    if document.kind(argument) != Kind.LIST:
        raise malformed_import_error(document, argument)
    var entry = document.first_child(argument)
    while entry != NO_NODE:
        var kind = document.kind(entry)
        var name: String
        var alias: String
        if kind == Kind.STRING:
            name = document.string_value(entry)
            alias = name
        elif kind == Kind.OBJECT:
            name = _import_field(document, entry, "name").or_else(String(""))
            if name == "":
                raise malformed_import_error(document, entry)
            alias = _import_field(document, entry, "as").or_else(name)
        else:
            raise malformed_import_error(document, entry)
        var index = 0
        while index < len(definitions):
            if definitions[index].name == name:
                break
            index += 1
        if index == len(definitions):
            raise unknown_import_error(name, specification)
        imports.set(name^, alias^)
        entry = document.next_sibling(entry)
    return imports^


def find_federation_link(document: Document) raises -> Optional[SpecLink]:
    """Find the `@link` to the federation specification, as upstream
    `findFederationLink`.

    Args:
        document: The SDL.

    Returns:
        The link, or none for a federation 1 subgraph.

    Raises:
        Error: There are two links, the version is not supported, or the
            `import` list is not valid.
    """
    var links = _links_to(document, FEDERATION_SPEC_IDENTITY)
    if len(links) == 0:
        return None
    if len(links) > 1:
        raise multiple_federation_links_error(document, links)
    var url = _string_argument(document, links[0], "url").value()
    var parsed = _parse_version(url, FEDERATION_SPEC_IDENTITY)
    var version = parsed.or_else(SpecVersion(0, 0))
    if (
        version.major != LATEST_FEDERATION_VERSION.major
        or version.minor > LATEST_FEDERATION_VERSION.minor
    ):
        raise unsupported_federation_version_error(url)
    return SpecLink(
        version,
        _string_argument(document, links[0], "as").or_else(
            String(FEDERATION_NAMESPACE)
        ),
        _parse_imports(
            document,
            links[0],
            federation_spec_definitions(version),
            "federation specification " + String(version),
        ),
    )


def find_connect_link(document: Document) raises -> Optional[SpecLink]:
    """Find the `@link` to the Apollo Connectors specification, as upstream
    `findConnectLink`.

    Only the definitions are added. Composition checks how the schema uses
    the connectors.

    Args:
        document: The SDL.

    Returns:
        The link, or none.

    Raises:
        Error: There are two links, the version is not supported, or the
            `import` list is not valid.
    """
    var links = _links_to(document, CONNECT_SPEC_IDENTITY)
    if len(links) == 0:
        return None
    if len(links) > 1:
        raise multiple_connect_links_error(document, links)
    var url = _string_argument(document, links[0], "url").value()
    var parsed = _parse_version(url, CONNECT_SPEC_IDENTITY)
    var version = parsed.or_else(SpecVersion(0, 0))
    if (
        version.code() < EARLIEST_CONNECT_VERSION.code()
        or version.code() > LATEST_CONNECT_VERSION.code()
    ):
        raise unsupported_connect_version_error(url)
    return SpecLink(
        version,
        _string_argument(document, links[0], "as").or_else(
            String(CONNECT_NAMESPACE)
        ),
        _parse_imports(
            document,
            links[0],
            connect_spec_definitions(),
            "connect specification " + String(version),
        ),
    )


def find_link_spec_imports(document: Document) raises -> LinkImports:
    """Return the names of the elements of the link specification, as
    upstream `findLinkSpecImports`.

    Args:
        document: The SDL.

    Returns:
        The imports of the first `@link` to the link specification. `@link`
        always keeps its name.

    Raises:
        Error: The `import` list is not valid.
    """
    var links = _links_to(document, LINK_SPEC_IDENTITY)
    var imports = LinkImports()
    if len(links) > 0:
        var url = _string_argument(document, links[0], "url").value()
        var version = _parse_version(url, LINK_SPEC_IDENTITY)
        var specification = String("link specification")
        if version:
            specification += " " + String(version.value())
        imports = _parse_imports(
            document, links[0], link_spec_definitions(), specification
        )
    imports.set("@link", "@link")
    return imports^


def apply_link_naming(
    sdl: StringSpan, imports: LinkImports, namespace: String
) -> String:
    """Give a definition of a specification the names of the schema, as
    upstream `applyLinkNaming`.

    Args:
        sdl: The definition, with `$` before each name that can change.
        imports: The imports of the `@link`.
        namespace: The prefix for a name that is not imported.

    Returns:
        The definition, with no `$`.
    """
    var bytes = sdl.as_bytes()
    var out = String(capacity_bytes=len(bytes) + 64)
    var start = 0
    var index = 0
    while index < len(bytes):
        if bytes[index] != 36:
            index += 1
            continue
        var end = index + 1
        while end < len(bytes) and _is_name_byte(bytes[end]):
            end += 1
        var name = String(sdl[byte = index + 1 : end])
        # A name is after the first word of the definition, so there is a
        # byte before the `$`. A directive has the `@` there.
        if bytes[index - 1] == 64:
            out += sdl[byte=start:index]
            out += imports.linked_directive_name(namespace, name)
        else:
            out += sdl[byte=start:index]
            out += imports.linked_name(namespace, name)
        start = end
        index = end
    out += sdl[byte=start:]
    return out^


def _is_name_byte(byte: UInt8) -> Bool:
    """Return True for a letter: the names of a specification that can
    change have only letters."""
    var lower = byte | 32
    return lower >= 97 and lower <= 122
