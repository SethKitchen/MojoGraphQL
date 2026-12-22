# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""A deprecated field cannot implement a field that is not deprecated.

Port of `DeprecatedInterfaceFieldImplementationRule` of Hive Federation
Composition v0.30.0
`src/supergraph/validation/rules/deprecated-interface-field-implementation-rule.ts`.

The rule reads the merged fields. A merged field is deprecated when one
subgraph has `@deprecated` on the field. The rule reads the fields of
object types and of interface types that implement an interface.
"""

from gql_composition.error_code import CompositionError, ErrorCode
from gql_composition.later_versions import GraphFacts
from gql_composition.merged import (
    append_new,
    field_names,
    has_field,
    type_names,
)
from gql_composition.state import TypeKind


def check_deprecated_implementations(
    facts: List[GraphFacts], mut found: List[String]
) -> List[CompositionError]:
    """Report a deprecated field of an interface field that is not
    deprecated.

    Args:
        facts: The subgraphs, in id order, after a clean subgraph phase.
        found: Receives `Type.field` for each error, in the same order.

    Returns:
        The `INVALID_GRAPHQL` errors for this rule. Object fields come
        first.
    """
    var errors = List[CompositionError]()
    _check_kind(facts, TypeKind.OBJECT, errors, found)
    _check_kind(facts, TypeKind.INTERFACE, errors, found)
    return errors^


def _check_kind(
    facts: List[GraphFacts],
    kind: TypeKind,
    mut errors: List[CompositionError],
    mut found: List[String],
):
    """Append the errors for the types of one kind.

    Args:
        facts: The subgraphs, in id order.
        kind: `OBJECT` or `INTERFACE`.
        errors: The errors to append.
        found: Receives `Type.field` for each error.
    """
    var names = type_names(facts, kind)
    for index in range(len(names)):
        var type_name = String(names[index])
        var interfaces = _interfaces(facts, type_name, kind)
        if len(interfaces) == 0:
            continue
        var fields = field_names(facts, type_name, kind)
        # A valid type has at least one field.
        for field_index in range(len(fields)):  # pragma: no branch
            var field_name = String(fields[field_index])
            if not _is_deprecated(facts, type_name, kind, field_name):
                continue
            # The type has an interface: see above.
            for interface_index in range(len(interfaces)):  # pragma: no branch
                _check_field(
                    facts,
                    type_name,
                    interfaces[interface_index],
                    field_name,
                    errors,
                    found,
                )


def _check_field(
    facts: List[GraphFacts],
    type_name: String,
    interface_name: String,
    field_name: String,
    mut errors: List[CompositionError],
    mut found: List[String],
):
    """Append the error for one deprecated field and one interface.

    Args:
        facts: The subgraphs, in id order.
        type_name: The type that implements the interface.
        interface_name: The interface.
        field_name: The deprecated field.
        errors: The errors to append.
        found: Receives `Type.field` for the error.
    """
    if not has_field(facts, interface_name, TypeKind.INTERFACE, field_name):
        return
    if _is_deprecated(facts, interface_name, TypeKind.INTERFACE, field_name):
        return
    var coordinate = type_name + "." + field_name
    found.append(coordinate)
    errors.append(
        CompositionError(
            "Interface field "
            + interface_name
            + "."
            + field_name
            + " is not deprecated, so implementation field "
            + coordinate
            + " must not be deprecated.",
            ErrorCode.INVALID_GRAPHQL,
            None,
        )
    )


def _interfaces(
    facts: List[GraphFacts], type_name: String, kind: TypeKind
) -> List[String]:
    """Return the merged interfaces of a type, in first-seen order.

    Args:
        facts: The subgraphs, in id order.
        type_name: The type.
        kind: The kind of the type.

    Returns:
        The interface names, once each.
    """
    var names = List[String]()
    # A subgraph has the type, so there is at least one subgraph.
    for graph_index in range(len(facts)):  # pragma: no branch
        ref graph = facts[graph_index]
        var at = graph.find_kind(type_name, kind)
        if at == -1:
            continue
        for index in range(len(graph.types[at].interfaces)):
            append_new(names, graph.types[at].interfaces[index])
    return names^


def _is_deprecated(
    facts: List[GraphFacts],
    type_name: String,
    kind: TypeKind,
    field_name: String,
) -> Bool:
    """Return True when one subgraph has `@deprecated` on a field.

    Args:
        facts: The subgraphs, in id order.
        type_name: The type.
        kind: The kind of the type.
        field_name: The field.

    Returns:
        Whether the merged field is deprecated.
    """
    # The caller found the type in a subgraph.
    for graph_index in range(len(facts)):  # pragma: no branch
        ref graph = facts[graph_index]
        var at = graph.find_kind(type_name, kind)
        if at == -1:
            continue
        var field = graph.types[at].find_field(field_name)
        if field == -1:
            continue
        if graph.types[at].fields[field].deprecation.byte_length() > 0:
            return True
    return False
