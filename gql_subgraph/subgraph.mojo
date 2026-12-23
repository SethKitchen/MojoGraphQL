# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Assemble the complete document of a subgraph from its SDL.

Port of `buildSubgraph` of `@apollo/subgraph` 2.17.1
`src/buildSubgraphSchema.ts` (MIT). The document has, in this order:

1. The SDL of the user.
2. An empty definition for each type that the SDL only extends.
3. The definitions of the link specification, for a schema with a `@link`,
   then those of the linked federation version, then those of the connect
   specification. A schema that does not link the federation specification
   is a federation 1 subgraph, and gets the federation 1 definitions. A
   definition of the user replaces the one with the same name.
4. `type _Service`, `scalar _Any`, `union _Entity`, and the `_entities` and
   `_service` fields of the query root type.

Entities are the object types with a `@key`, and the object types that
implement an interface with a `@key`.

**Differences from upstream.** `Subgraph` holds the text of
`_service.sdl`, which upstream prints again for each request.
"""

from gql_language.ast import NO_NODE, Document, Kind, OperationType, Role
from gql_language.concat_ast import concat_ast
from gql_language.names import NOT_FOUND, NameTable
from gql_language.parser import parse
from gql_language.printer import print_ast, print_node
from gql_subgraph.link import (
    LINK_NAMESPACE,
    LinkImports,
    apply_link_naming,
    find_connect_link,
    find_federation_link,
    find_link_spec_imports,
    has_link_directive,
)
from gql_subgraph.specs import (
    SpecDefinition,
    connect_spec_definitions,
    federation_1_spec_definitions,
    federation_spec_definitions,
    link_spec_definitions,
)

comptime _TYPES = 0
comptime _DIRECTIVES = 1


struct Subgraph(Movable):
    """What a subgraph schema is built from."""

    var document: Document
    """The SDL of the user and everything that federation adds."""
    var sdl: String
    """The text of `_service.sdl`."""
    var query_root_name: String
    """The query root type."""
    var entity_type_names: List[String]
    """The members of `_Entity`, sorted."""

    def __init__(
        out self,
        var document: Document,
        var sdl: String,
        var query_root_name: String,
        var entity_type_names: List[String],
    ):
        """Gather the parts of a subgraph.

        Args:
            document: The complete document.
            sdl: The text of `_service.sdl`.
            query_root_name: The query root type.
            entity_type_names: The members of `_Entity`.
        """
        self.document = document^
        self.sdl = sdl^
        self.query_root_name = query_root_name^
        self.entity_type_names = entity_type_names^


def _has_directive(document: Document, node: Int, name: String) -> Bool:
    """Return whether a definition has a directive with the name."""
    var directive = document.child(node, Role.DIRECTIVE)
    while directive != NO_NODE:
        if document.name(directive) == name:
            return True
        directive = document.next_with_role(directive)
    return False


def _find_entity_type_names(document: Document, key: String) -> List[String]:
    """Return the entities, as upstream `findEntityTypeNames`."""
    var keyed_interfaces = NameTable()
    var definition = document.first_child(document.root)
    while definition != NO_NODE:
        var kind = document.kind(definition)
        if (
            kind == Kind.INTERFACE_TYPE_DEFINITION
            or kind == Kind.INTERFACE_TYPE_EXTENSION
        ):
            if _has_directive(document, definition, key):
                keyed_interfaces.assign(-1, document.name(definition), 0)
        definition = document.next_sibling(definition)
    var entities = List[String]()
    definition = document.first_child(document.root)
    while definition != NO_NODE:
        var kind = document.kind(definition)
        if (
            kind == Kind.OBJECT_TYPE_DEFINITION
            or kind == Kind.OBJECT_TYPE_EXTENSION
        ):
            var found = _has_directive(document, definition, key)
            var interface = document.child(definition, Role.INTERFACE)
            while interface != NO_NODE and not found:
                found = (
                    keyed_interfaces.find(-1, document.name(interface))
                    != NOT_FOUND
                )
                interface = document.next_with_role(interface)
            if found:
                _insert_sorted(entities, String(document.name(definition)))
        definition = document.next_sibling(definition)
    return entities^


def _insert_sorted(mut names: List[String], var name: String):
    """Add a name to a sorted list, unless the list has it."""
    var at = len(names)
    while at > 0 and names[at - 1] > name:
        at -= 1
    if at == 0 or names[at - 1] != name:
        names.insert(at, name^)


def _definition_keyword(extension: Kind) -> StaticString:
    """Return the keyword of the definition that an extension extends."""
    if extension == Kind.SCALAR_TYPE_EXTENSION:
        return "scalar "
    if extension == Kind.OBJECT_TYPE_EXTENSION:
        return "type "
    if extension == Kind.INTERFACE_TYPE_EXTENSION:
        return "interface "
    if extension == Kind.UNION_TYPE_EXTENSION:
        return "union "
    if extension == Kind.ENUM_TYPE_EXTENSION:
        return "enum "
    return "input "


struct _Parts(Movable):
    """The SDL to add, and what the user's SDL defines."""

    var defined: NameTable
    """The types and the directives that the user defines, and the types
    that the user only extends."""
    var elements: NameTable
    """The names that federation 1 keeps out of `_service.sdl`."""
    var sdl: String
    """The definitions to add."""

    def __init__(out self, document: Document):
        """Read the definitions of the user's SDL, and add an empty one for
        each type that it only extends."""
        self.defined = NameTable()
        self.elements = NameTable()
        self.sdl = String("")
        var definition = document.first_child(document.root)
        while definition != NO_NODE:
            var kind = document.kind(definition)
            if kind == Kind.DIRECTIVE_DEFINITION:
                self.defined.assign(_DIRECTIVES, document.name(definition), 0)
            elif kind.is_type_definition():
                self.defined.assign(_TYPES, document.name(definition), 0)
            definition = document.next_sibling(definition)
        definition = document.first_child(document.root)
        while definition != NO_NODE:
            var kind = document.kind(definition)
            if kind.is_type_extension() and self.defined.insert(
                _TYPES, document.name(definition), 0
            ):
                self.sdl += _definition_keyword(kind)
                self.sdl += document.name(definition)
                self.sdl += "\n"
            definition = document.next_sibling(definition)

    def defines(self, owner: Int, name: StringSpan) -> Bool:
        """Return whether the user's SDL has a type or a directive."""
        return self.defined.find(owner, name) != NOT_FOUND

    def add_spec(
        mut self,
        definitions: List[SpecDefinition],
        imports: LinkImports,
        namespace: String,
        is_federation: Bool,
    ):
        """Add the definitions of a specification that the user does not
        define."""
        # A specification has at least one definition.
        var index = 0
        while index < len(definitions):
            ref definition = definitions[index]
            index += 1
            var owner = _TYPES
            var name = String(definition.name.removeprefix("@"))
            var is_named = "$" in definition.sdl
            if definition.name.startswith("@"):
                owner = _DIRECTIVES
                if is_named:
                    name = imports.linked_directive_name(namespace, name)
            elif is_named:
                name = imports.linked_name(namespace, name)
            if is_federation:
                self.elements.assign(owner, name, 0)
            if not self.defines(owner, name):
                self.sdl += apply_link_naming(
                    definition.sdl, imports, namespace
                )
                self.sdl += "\n"


def _count_definitions(document: Document) -> Int:
    """Return how many definitions a document has."""
    var count = 0
    var definition = document.first_child(document.root)
    while definition != NO_NODE:
        count += 1
        definition = document.next_sibling(definition)
    return count


def _machinery(
    parts: _Parts,
    query_root_name: String,
    add_query_root: Bool,
    entities: List[String],
) -> String:
    """Return the types and the root fields that the router uses, as
    upstream `federationMachinery`."""
    var sdl = String("")
    if not parts.defines(_TYPES, "_Service"):
        sdl += "type _Service {\n  sdl: String\n}\n"
    var has_entities = len(entities) > 0
    if has_entities:
        if not parts.defines(_TYPES, "_Any"):
            sdl += "scalar _Any\n"
        if not parts.defines(_TYPES, "_Entity"):
            sdl += "union _Entity = " + " | ".join(entities) + "\n"
    if parts.defines(_TYPES, query_root_name):
        sdl += "extend "
    sdl += "type " + query_root_name + " {\n"
    if has_entities:
        sdl += "  _entities(representations: [_Any!]!): [_Entity]!\n"
    sdl += "  _service: _Service!\n}\n"
    if add_query_root:
        sdl += "extend schema {\n  query: " + query_root_name + "\n}\n"
    return sdl^


def _append(mut document: Document, sdl: String) raises -> Int:
    """Add the definitions of some SDL to a document, and return their
    count."""
    var added = parse(sdl)
    var count = 0
    var definition = added.first_child(added.root)
    while definition != NO_NODE:
        var copy = document.copy_subtree(added, definition, Role.DEFINITION)
        document.append_child(document.root, copy)
        count += 1
        definition = added.next_sibling(definition)
    return count


def _print_some(document: Document, count: Int, hidden: NameTable) -> String:
    """Print the first `count` definitions, except the types and the
    directives whose name is hidden."""
    var out = String("")
    var definition = document.first_child(document.root)
    var index = 0
    while index < count:
        index += 1
        var kind = document.kind(definition)
        var keep = True
        if kind == Kind.DIRECTIVE_DEFINITION:
            keep = (
                hidden.find(_DIRECTIVES, document.name(definition)) == NOT_FOUND
            )
        elif kind.is_type_definition() or kind.is_type_extension():
            keep = hidden.find(_TYPES, document.name(definition)) == NOT_FOUND
        if keep:
            if out != "":
                out += "\n\n"
            out += print_node(document, definition)
        definition = document.next_sibling(definition)
    return out^


def build_subgraph(documents: List[Document]) raises -> Subgraph:
    """Assemble a complete subgraph document, as upstream `buildSubgraph`.

    Args:
        documents: The SDL documents, which are joined as graphql-js
            `concatAST` joins them.

    Returns:
        The document, the text of `_service.sdl`, the query root type and
        the entities.

    Raises:
        Error: A message of `gql_subgraph.errors`, for a `@link` that is
            not valid.
    """
    var document = concat_ast(documents)
    var link = find_federation_link(document)
    var parts = _Parts(document)
    var user_count = _count_definitions(document)
    var links = has_link_directive(document)
    var empty_count = _append(document, parts.sdl) if parts.sdl != "" else 0
    parts.sdl = String("")
    if links:
        parts.add_spec(
            link_spec_definitions(),
            find_link_spec_imports(document),
            String(LINK_NAMESPACE),
            True,
        )
    var key = String("key")
    if link:
        ref spec = link.value()
        parts.add_spec(
            federation_spec_definitions(spec.version),
            spec.imports,
            spec.namespace,
            True,
        )
        key = spec.imports.linked_directive_name(spec.namespace, "key")
    else:
        parts.add_spec(
            federation_1_spec_definitions(), LinkImports(), String(""), True
        )
    var connect = find_connect_link(document)
    if connect:
        ref spec = connect.value()
        parts.add_spec(
            connect_spec_definitions(), spec.imports, spec.namespace, False
        )
    var query_root_name = String("Query")
    var declares_root = False
    var declares_query = False
    var definition = document.first_child(document.root)
    while definition != NO_NODE:
        # Only a schema definition and its extensions have operation types.
        var operation = document.child(definition, Role.OPERATION_TYPE)
        while operation != NO_NODE:
            declares_root = True
            if document.operation(operation) == OperationType.QUERY:
                declares_query = True
                query_root_name = String(
                    document.named_type(document.child(operation, Role.TYPE))
                )
            operation = document.next_with_role(operation)
        definition = document.next_sibling(definition)
    var entities = _find_entity_type_names(document, key)
    # graphql-js reads the root types only from the schema definition when
    # the SDL has one.
    var machinery = _machinery(
        parts, query_root_name, declares_root and not declares_query, entities
    )
    parts.elements.assign(_TYPES, "_Service", 0)
    parts.elements.assign(_TYPES, "_Any", 0)
    parts.elements.assign(_TYPES, "_Entity", 0)
    var spec_count = _append(document, parts.sdl) if parts.sdl != "" else 0
    # Composition reads the links of a federation 2 subgraph, so its SDL is
    # the complete document. A federation 1 subgraph must not define the
    # federation directives. A subgraph with connectors leaves out the
    # router fields, which no connector resolves.
    var sdl = String("")
    if not link:
        sdl = _print_some(document, user_count + empty_count, parts.elements)
    elif connect:
        sdl = _print_some(
            document, user_count + empty_count + spec_count, NameTable()
        )
    _ = _append(document, machinery)
    if link and not connect:
        sdl = print_ast(document)
    return Subgraph(document^, sdl^, query_root_name^, entities^)
