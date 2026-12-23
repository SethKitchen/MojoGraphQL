# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The definitions that the federation, link and connect specifications add.

Port of `@apollo/subgraph` 2.17.1 `src/specs.ts` (MIT). A definition holds
the versions that have it, so a `@link` to a version uses only the
definitions of that version.

**Differences from upstream.**

- Upstream parses each specification and renames the nodes. Here a `$` goes
  before each name that a `@link` can rename, and `apply_link_naming` of
  `gql_subgraph.link` replaces it in the text.
- `CONNECT_SPEC_SDL` and the other texts are lists of `SpecDefinition`, one
  for each definition.
"""

comptime FEDERATION_SPEC_IDENTITY = "https://specs.apollo.dev/federation"
"""The URL of the federation specification, without the version."""

comptime LINK_SPEC_IDENTITY = "https://specs.apollo.dev/link"
"""The URL of the link specification, without the version."""

comptime CONNECT_SPEC_IDENTITY = "https://specs.apollo.dev/connect"
"""The URL of the connect specification, without the version."""


@fieldwise_init
struct SpecVersion(Equatable, ImplicitlyCopyable, Movable, Writable):
    """A version of a specification, such as `v2.15`."""

    var major: Int
    """The major version."""
    var minor: Int
    """The minor version."""

    def code(self) -> Int:
        """Return the version as one number, as upstream `versionCode`.

        Returns:
            Such as 210 for `v2.10`.
        """
        return self.major * 100 + self.minor

    def write_to(self, mut writer: Some[Writer]):
        """Write the version as upstream `printVersion` does.

        Args:
            writer: Receives text such as `v2.15`.
        """
        writer.write("v", self.major, ".", self.minor)


comptime LATEST_FEDERATION_VERSION = SpecVersion(2, 15)
"""The latest federation version that a schema can link."""

comptime EARLIEST_CONNECT_VERSION = SpecVersion(0, 1)
"""The oldest connect version that a schema can link."""

comptime LATEST_CONNECT_VERSION = SpecVersion(0, 4)
"""The latest connect version that a schema can link."""

comptime _ALWAYS = 1 << 30
"""The last version of a definition that no version removes."""


@fieldwise_init
struct SpecDefinition(Copyable, Movable):
    """One type or directive definition of a specification."""

    var name: StaticString
    """The name in the specification; a directive's name starts with `@`."""
    var since: Int
    """The code of the first version that has the definition."""
    var until: Int
    """The code of the last version that has the definition."""
    var sdl: StaticString
    """The definition, with `$` before each name that can change."""


comptime _TAG_SDL = (
    "directive @$tag(name: String!) repeatable on FIELD_DEFINITION | INTERFACE"
    " | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM | ENUM_VALUE |"
    " INPUT_OBJECT | INPUT_FIELD_DEFINITION"
)


def federation_spec_definitions(version: SpecVersion) -> List[SpecDefinition]:
    """Return the definitions of a federation 2 version, as upstream
    `federationSpecDocument`.

    Args:
        version: The version.

    Returns:
        The definitions, in the order of upstream.
    """
    var all: List[SpecDefinition] = [
        SpecDefinition("FieldSet", 200, _ALWAYS, "scalar $FieldSet"),
        SpecDefinition(
            "@key",
            200,
            _ALWAYS,
            (
                "directive @$key(fields: $FieldSet!, resolvable: Boolean ="
                " true) repeatable on OBJECT | INTERFACE"
            ),
        ),
        SpecDefinition(
            "@requires",
            200,
            _ALWAYS,
            "directive @$requires(fields: $FieldSet!) on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@provides",
            200,
            _ALWAYS,
            "directive @$provides(fields: $FieldSet!) on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@external",
            200,
            _ALWAYS,
            "directive @$external on OBJECT | FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@extends",
            200,
            _ALWAYS,
            "directive @$extends on OBJECT | INTERFACE",
        ),
        SpecDefinition(
            "@inaccessible",
            200,
            _ALWAYS,
            (
                "directive @$inaccessible on FIELD_DEFINITION | OBJECT |"
                " INTERFACE | UNION | ARGUMENT_DEFINITION | SCALAR | ENUM |"
                " ENUM_VALUE | INPUT_OBJECT | INPUT_FIELD_DEFINITION"
            ),
        ),
        # `@shareable` is repeatable from v2.2.
        SpecDefinition(
            "@shareable",
            200,
            201,
            "directive @$shareable on OBJECT | FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@shareable",
            202,
            _ALWAYS,
            "directive @$shareable repeatable on OBJECT | FIELD_DEFINITION",
        ),
        # `@override` has `label` from v2.7.
        SpecDefinition(
            "@override",
            200,
            206,
            "directive @$override(from: String!) on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@override",
            207,
            _ALWAYS,
            (
                "directive @$override(from: String!, label: String) on"
                " FIELD_DEFINITION"
            ),
        ),
        # `@tag` has the SCHEMA location from v2.3.
        SpecDefinition("@tag", 200, 202, _TAG_SDL),
        SpecDefinition("@tag", 203, _ALWAYS, _TAG_SDL + " | SCHEMA"),
        SpecDefinition(
            "@composeDirective",
            201,
            _ALWAYS,
            "directive @$composeDirective(name: String) repeatable on SCHEMA",
        ),
        SpecDefinition(
            "@interfaceObject",
            203,
            _ALWAYS,
            "directive @$interfaceObject on OBJECT",
        ),
        SpecDefinition("Scope", 205, _ALWAYS, "scalar $Scope"),
        SpecDefinition(
            "@authenticated",
            205,
            _ALWAYS,
            (
                "directive @$authenticated on FIELD_DEFINITION | OBJECT |"
                " INTERFACE | SCALAR | ENUM"
            ),
        ),
        SpecDefinition(
            "@requiresScopes",
            205,
            _ALWAYS,
            (
                "directive @$requiresScopes(scopes: [[$Scope!]!]!) on"
                " FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM"
            ),
        ),
        SpecDefinition("Policy", 206, _ALWAYS, "scalar $Policy"),
        SpecDefinition(
            "@policy",
            206,
            _ALWAYS,
            (
                "directive @$policy(policies: [[$Policy!]!]!) on"
                " FIELD_DEFINITION | OBJECT | INTERFACE | SCALAR | ENUM"
            ),
        ),
        SpecDefinition(
            "ContextFieldValue", 208, _ALWAYS, "scalar $ContextFieldValue"
        ),
        SpecDefinition(
            "@context",
            208,
            _ALWAYS,
            (
                "directive @$context(name: String!) repeatable on INTERFACE |"
                " OBJECT | UNION"
            ),
        ),
        SpecDefinition(
            "@fromContext",
            208,
            _ALWAYS,
            (
                "directive @$fromContext(field: $ContextFieldValue) on"
                " ARGUMENT_DEFINITION"
            ),
        ),
        SpecDefinition(
            "@cost",
            209,
            _ALWAYS,
            (
                "directive @$cost(weight: Int!) on ARGUMENT_DEFINITION | ENUM"
                " | FIELD_DEFINITION | INPUT_FIELD_DEFINITION | OBJECT |"
                " SCALAR"
            ),
        ),
        SpecDefinition(
            "@listSize",
            209,
            _ALWAYS,
            (
                "directive @$listSize(assumedSize: Int, slicingArguments:"
                " [String!], sizedFields: [String!],"
                " requireOneSlicingArgument: Boolean = true) on"
                " FIELD_DEFINITION"
            ),
        ),
        SpecDefinition(
            "@cacheTag",
            212,
            _ALWAYS,
            (
                "directive @$cacheTag(format: String!) repeatable on OBJECT |"
                " FIELD_DEFINITION"
            ),
        ),
    ]
    var code = version.code()
    var out = List[SpecDefinition](capacity=len(all))
    var index = 0
    while index < len(all):
        if all[index].since <= code and all[index].until >= code:
            out.append(all[index].copy())
        index += 1
    return out^


def link_spec_definitions() -> List[SpecDefinition]:
    """Return the definitions of `https://specs.apollo.dev/link/v1.0`, as
    upstream `linkSpecDocument`.

    Returns:
        The definitions, in the order of upstream.
    """
    return [
        SpecDefinition(
            "@link",
            100,
            _ALWAYS,
            (
                "directive @$link(url: String, as: String, for: $Purpose,"
                " import: [$Import]) repeatable on SCHEMA"
            ),
        ),
        SpecDefinition("Import", 100, _ALWAYS, "scalar $Import"),
        SpecDefinition(
            "Purpose",
            100,
            _ALWAYS,
            '''enum $Purpose {
  """
  `SECURITY` features provide metadata necessary to securely resolve fields.
  """
  SECURITY

  """
  `EXECUTION` features provide metadata necessary for operation execution.
  """
  EXECUTION
}''',
        ),
    ]


def federation_1_spec_definitions() -> List[SpecDefinition]:
    """Return the definitions of a federation 1 subgraph, which does not
    link the federation specification, as upstream `federation1SpecDocument`.

    Returns:
        The definitions, in the order of upstream. No `@link` renames them,
        so they have no `$`.
    """
    return [
        SpecDefinition("_FieldSet", 100, _ALWAYS, "scalar _FieldSet"),
        SpecDefinition(
            "@key",
            100,
            _ALWAYS,
            (
                "directive @key(fields: _FieldSet!) repeatable on OBJECT |"
                " INTERFACE"
            ),
        ),
        SpecDefinition(
            "@requires",
            100,
            _ALWAYS,
            "directive @requires(fields: _FieldSet!) on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@provides",
            100,
            _ALWAYS,
            "directive @provides(fields: _FieldSet!) on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@external",
            100,
            _ALWAYS,
            "directive @external on FIELD_DEFINITION",
        ),
        SpecDefinition(
            "@extends",
            100,
            _ALWAYS,
            "directive @extends on OBJECT | INTERFACE",
        ),
        SpecDefinition(
            "@tag",
            100,
            _ALWAYS,
            (
                "directive @tag(name: String!) repeatable on FIELD_DEFINITION"
                " | INTERFACE | OBJECT | UNION | ARGUMENT_DEFINITION | SCALAR"
                " | ENUM | ENUM_VALUE | INPUT_OBJECT |"
                " INPUT_FIELD_DEFINITION"
            ),
        ),
    ]


def connect_spec_definitions() -> List[SpecDefinition]:
    """Return the definitions of `https://specs.apollo.dev/connect/v0.x`, as
    upstream `connectSpecDocument`. Each version has the same definitions.

    Returns:
        The definitions, in the order of upstream.
    """
    return [
        SpecDefinition(
            "@connect",
            1,
            _ALWAYS,
            (
                "directive @$connect(source: String, id: String, http:"
                " $ConnectHTTP, batch: $ConnectBatch, errors:"
                " $ConnectorErrors, selection: $JSONSelection!, entity:"
                " Boolean = false, isSuccess: $JSONSelection) repeatable on"
                " FIELD_DEFINITION | OBJECT"
            ),
        ),
        SpecDefinition(
            "@source",
            1,
            _ALWAYS,
            (
                "directive @$source(name: String!, http: $SourceHTTP!, errors:"
                " $ConnectorErrors, isSuccess: $JSONSelection) repeatable on"
                " SCHEMA"
            ),
        ),
        SpecDefinition("JSONSelection", 1, _ALWAYS, "scalar $JSONSelection"),
        SpecDefinition("URLTemplate", 1, _ALWAYS, "scalar $URLTemplate"),
        SpecDefinition(
            "ConnectorErrors",
            1,
            _ALWAYS,
            """input $ConnectorErrors {
  message: $JSONSelection
  extensions: $JSONSelection
}""",
        ),
        SpecDefinition(
            "HTTPHeaderMapping",
            1,
            _ALWAYS,
            """input $HTTPHeaderMapping {
  name: String!
  from: String
  value: String
}""",
        ),
        SpecDefinition(
            "ConnectBatch",
            1,
            _ALWAYS,
            """input $ConnectBatch {
  maxSize: Int
}""",
        ),
        SpecDefinition(
            "SourceHTTP",
            1,
            _ALWAYS,
            """input $SourceHTTP {
  baseURL: String!
  headers: [$HTTPHeaderMapping!]
  path: $JSONSelection
  queryParams: $JSONSelection
}""",
        ),
        SpecDefinition(
            "ConnectHTTP",
            1,
            _ALWAYS,
            """input $ConnectHTTP {
  GET: $URLTemplate
  POST: $URLTemplate
  PUT: $URLTemplate
  PATCH: $URLTemplate
  DELETE: $URLTemplate
  body: $JSONSelection
  headers: [$HTTPHeaderMapping!]
  path: $JSONSelection
  queryParams: $JSONSelection
}""",
        ),
    ]
