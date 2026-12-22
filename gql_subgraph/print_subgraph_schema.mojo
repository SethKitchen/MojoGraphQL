# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Print a subgraph schema with its directives, as `printSubgraphSchema`.

Port of `@apollo/subgraph` 2.17.1 `src/printSubgraphSchema.ts` (MIT), which
calls `printSchemaWithDirectives` of `@graphql-tools/utils` 12.1.0 (MIT).
That function is `print_schema_with_directives` here: a port of
`src/print-schema-with-directives.ts`, `src/get-directives.ts`,
`src/getDirectiveExtensions.ts`, `src/astFromValue.ts` and
`src/astFromValueUntyped.ts`.

The text has the complete schema, with the federation definitions: the
schema definition, the directives, then the types in the order of the type
map. The directives of an element are in groups by name. `@deprecated`,
`@specifiedBy` and `@oneOf` are last. An application that repeats another
one with the same arguments prints once.

**Differences from upstream.**

- A `Schema` has no `extensions`, so directives come only from the SDL.
- An enum value or an input object that has the wrong JavaScript type
  prints as a value with no type.
"""

from gql_language.ast import NO_NODE, Role
from gql_language.block_string import print_block_string, print_string
from gql_schema.builtins import SPECIFIED_DIRECTIVE_NAMES
from gql_schema.definition import (
    NO_TYPE,
    AstRef,
    Range,
    Schema,
    TypeKind,
    TypeRef,
)
from gql_schema.values import (
    UNDEFINED,
    JsKind,
    JsValues,
    default_value,
    js_number_to_string,
    print_ast_from_value,
    value_from_ast_untyped,
)
from gql_subgraph.build_subgraph_schema import SubgraphSchema


def _untyped(values: JsValues, value: Int) -> String:
    """Print a value with no type, as `astFromValueUntyped`."""
    var kind = values.kind(value)
    ref node = values.nodes[value]
    if kind == JsKind.NULL:
        return String("null")
    if kind == JsKind.BOOLEAN:
        return String("true") if node.flag else String("false")
    if kind == JsKind.NUMBER:
        return js_number_to_string(node.number)
    if kind == JsKind.STRING:
        return print_string(node.text)
    var is_list = kind == JsKind.LIST
    var out = String("[") if is_list else String("{")
    var index = 0
    while index < len(node.items):
        if index > 0:
            out += ", "
        if not is_list:
            out += node.keys[index] + ": "
        out += _untyped(values, node.items[index])
        index += 1
    return out + ("]" if is_list else "}")


def _typed(
    schema: Schema, values: JsValues, value: Int, type: TypeRef
) raises -> String:
    """Print a value of an input type, as `astFromValue`."""
    var kind = values.kind(value)
    if kind == JsKind.NULL:
        return String("null")
    ref node = values.nodes[value]
    var nullable = type.nullable()
    if nullable.is_list():
        var item_type = nullable.of_type()
        if kind != JsKind.LIST:
            return _typed(schema, values, value, item_type)
        var out = String("[")
        var index = 0
        while index < len(node.items):
            if index > 0:
                out += ", "
            out += _typed(schema, values, node.items[index], item_type)
            index += 1
        return out + "]"
    ref named = schema.types[Int(nullable.named)]
    if named.kind == TypeKind.INPUT_OBJECT and kind == JsKind.OBJECT:
        var out = String("{")
        var field = Int(named.input_fields.start)
        while field < named.input_fields.end():
            ref input = schema.input_values[field]
            field += 1
            var index = 0
            while index < len(node.keys):
                if node.keys[index] == input.name:
                    if out.byte_length() > 1:
                        out += ", "
                    out += input.name + ": "
                    out += _typed(schema, values, node.items[index], input.type)
                index += 1
        return out + "}"
    if named.kind == TypeKind.ENUM and kind == JsKind.STRING:
        return node.text
    if named.is_builtin:
        return print_ast_from_value(schema, values, value, nullable).value()
    return _untyped(values, value)


def _description(schema: Schema, at: AstRef) -> String:
    """Print a description as a block string and a line break, unless it has
    only white space."""
    if not at.exists():
        return String("")
    var text = schema.description_text(at)
    if text.strip() == "":
        return String("")
    return print_block_string(text) + "\n"


def _indent(text: String) -> String:
    """Indent each line, as graphql-js `indent`."""
    return "  " + text.replace("\n", "\n  ")


def _directive(schema: Schema, at: AstRef) raises -> String:
    """Print one application of a directive, as `makeDirectiveNode`."""
    ref document = schema.documents[Int(at.document)]
    var name = document.name(Int(at.node))
    var definition = schema.directive_named(name)
    var values = JsValues()
    var out = "@" + String(name)
    var argument = document.child(Int(at.node), Role.ARGUMENT)
    if argument == NO_NODE:
        return out^
    out += "("
    var is_first = True
    while argument != NO_NODE:
        if not is_first:
            out += ", "
        is_first = False
        var argument_name = document.name(argument)
        var value = value_from_ast_untyped(
            document, document.child(argument, Role.VALUE), values
        )
        # The SDL is valid, so the directive has the argument.
        var input = schema.directive_argument_named(definition, argument_name)
        out += argument_name
        out += ": "
        out += _typed(schema, values, value, schema.input_values[input].type)
        argument = document.next_with_role(argument)
    return out + ")"


def _directives(
    schema: Schema, applied: Range, is_scalar: Bool
) raises -> String:
    """Print the directives of an element, each after a space, as
    `getDirectiveNodes`. The directives of a scalar all keep their order."""
    var names = List[String]()
    var groups = List[List[String]]()
    var index = Int(applied.start)
    while index < applied.end():
        var at = schema.applied[index]
        index += 1
        var text = _directive(schema, at)
        var name = String(schema.documents[Int(at.document)].name(Int(at.node)))
        var group = 0
        while group < len(names) and names[group] != name:
            group += 1
        if group == len(names):
            names.append(name^)
            groups.append(List[String]())
        if text not in groups[group]:
            groups[group].append(text^)
    var out = String("")
    # `@include` and `@skip` are first, and no element of a schema has them.
    var native = List[String](length=5, fill=String(""))
    index = 0
    while index < len(groups):
        var specified = -1
        if not is_scalar:
            specified = _specified_index(names[index])
        if specified >= 0:
            native[specified] = " " + groups[index][0]
        else:
            out += " " + " ".join(groups[index])
        index += 1
    return out + "".join(native)


def _specified_index(name: String) -> Int:
    """Return the position of a specified directive, or -1 for another
    directive."""
    var specified = materialize[SPECIFIED_DIRECTIVE_NAMES]()
    var index = len(specified) - 1
    while index >= 0 and name != specified[index]:
        index -= 1
    return index


def _input_value(schema: Schema, index: Int) raises -> String:
    """Print an argument or an input field, as `astFromArg` and
    `astFromInputField`."""
    ref input = schema.input_values[index]
    var out = _description(schema, input.description) + input.name + ": "
    out += schema.type_name(input.type)
    var values = JsValues()
    var value = default_value(schema, index, values)
    if value != UNDEFINED:
        out += " = " + _typed(schema, values, value, input.type)
    return out + _directives(schema, input.directives, False)


def _arguments(schema: Schema, arguments: Range) raises -> String:
    """Print the arguments of a field or a directive: on one line, or one
    for each line when one of them has a description."""
    if arguments.count == 0:
        return String("")
    var items = List[String]()
    var is_multiline = False
    var index = Int(arguments.start)
    while index < arguments.end():
        items.append(_input_value(schema, index))
        if "\n" in items[len(items) - 1]:
            is_multiline = True
        index += 1
    if is_multiline:
        return "(\n" + _indent("\n".join(items)) + "\n)"
    return "(" + ", ".join(items) + ")"


def _block(items: List[String]) -> String:
    """Print items in braces after a space, or nothing for no items."""
    if len(items) == 0:
        return String("")
    return " {\n" + _indent("\n".join(items)) + "\n}"


def _type_names(schema: Schema, types: Range, separator: String) -> String:
    """Print the names of the interfaces or the members of a type."""
    var names = List[String]()
    var index = Int(types.start)
    while index < types.end():
        names.append(schema.types[Int(schema.type_lists[index])].name)
        index += 1
    return separator.join(names)


def _type(schema: Schema, type: Int) raises -> String:
    """Print a type definition, as `astFromObjectType` and the functions for
    the other kinds."""
    ref named = schema.types[type]
    var kind = named.kind
    var out = _description(schema, named.description)
    var directives = _directives(
        schema, named.directives, kind == TypeKind.SCALAR
    )
    if kind == TypeKind.SCALAR:
        return out + "scalar " + named.name + directives
    if kind == TypeKind.UNION:
        out += "union " + named.name + directives
        var members = _type_names(schema, named.members, " | ")
        return out + (" = " if members != "" else "") + members
    var items = List[String]()
    if kind == TypeKind.ENUM:
        var index = Int(named.enum_values.start)
        while index < named.enum_values.end():
            ref value = schema.enum_values[index]
            items.append(
                _description(schema, value.description)
                + value.name
                + _directives(schema, value.directives, False)
            )
            index += 1
        return out + "enum " + named.name + directives + _block(items)
    if kind == TypeKind.INPUT_OBJECT:
        var index = Int(named.input_fields.start)
        while index < named.input_fields.end():
            items.append(_input_value(schema, index))
            index += 1
        return out + "input " + named.name + directives + _block(items)
    var index = Int(named.fields.start)
    while index < named.fields.end():
        ref field = schema.fields[index]
        items.append(
            _description(schema, field.description)
            + field.name
            + _arguments(schema, field.arguments)
            + ": "
            + schema.type_name(field.type)
            + _directives(schema, field.directives, False)
        )
        index += 1
    out += "type " if kind == TypeKind.OBJECT else "interface "
    out += named.name
    var interfaces = _type_names(schema, named.interfaces, " & ")
    if interfaces != "":
        out += " implements " + interfaces
    return out + directives + _block(items)


def _directive_definition(schema: Schema, directive: Int) raises -> String:
    """Print a directive definition, as `astFromDirective`."""
    ref definition = schema.directives[directive]
    var out = _description(schema, definition.description)
    out += "directive @" + definition.name
    out += _arguments(schema, definition.arguments)
    out += " repeatable on " if definition.is_repeatable else " on "
    ref document = schema.documents[Int(definition.definition.document)]
    var node = document.child(Int(definition.definition.node), Role.LOCATION)
    var locations = List[String]()
    while node != NO_NODE:
        locations.append(String(document.text(node)))
        node = document.next_with_role(node)
    return out + " | ".join(locations)


def _schema_definition(schema: Schema) raises -> String:
    """Print the schema definition, as `astFromSchema`: empty for a schema
    with no root type and no directive."""
    var roots = List[String]()
    if schema.query_type != NO_TYPE:
        roots.append("query: " + schema.types[Int(schema.query_type)].name)
    if schema.mutation_type != NO_TYPE:
        roots.append(
            "mutation: " + schema.types[Int(schema.mutation_type)].name
        )
    if schema.subscription_type != NO_TYPE:
        roots.append(
            "subscription: " + schema.types[Int(schema.subscription_type)].name
        )
    var directives = _directives(schema, schema.schema_directives, False)
    if len(roots) == 0:
        # An extension prints no description.
        return "extend schema" + directives if directives != "" else String("")
    return (
        _description(schema, schema.description)
        + "schema"
        + directives
        + _block(roots)
    )


def print_schema_with_directives(schema: Schema) raises -> String:
    """Print a schema and the directives of each element, as
    `printSchemaWithDirectives` of `@graphql-tools/utils`.

    The specified scalars, the specified directives and the introspection
    types are left out.

    Args:
        schema: The schema.

    Returns:
        The SDL, with no line break at the end.

    Raises:
        Error: When a default value has the wrong type.
    """
    var parts = List[String]()
    var definition = _schema_definition(schema)
    if definition != "":
        parts.append(definition^)
    # A schema always has directives and types: the specified ones.
    var index = 0
    while index < len(schema.directives):
        if _specified_index(schema.directives[index].name) < 0:
            parts.append(_directive_definition(schema, index))
        index += 1
    index = 0
    while index < len(schema.type_map):
        var type = Int(schema.type_map[index])
        if not schema.types[type].is_builtin:
            parts.append(_type(schema, type))
        index += 1
    return "\n\n".join(parts)


def print_subgraph_schema(subgraph: SubgraphSchema) raises -> String:
    """Print the SDL of a subgraph schema, with its directives and the
    federation definitions, as `printSubgraphSchema`.

    Args:
        subgraph: The subgraph schema.

    Returns:
        The SDL, with no line break at the end.

    Raises:
        Error: As `print_schema_with_directives` raises.
    """
    return print_schema_with_directives(subgraph.schema)
