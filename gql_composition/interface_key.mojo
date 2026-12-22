# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""An interface `@key` needs every implementation type in that subgraph.

Port of `InterfaceKeyMissingImplementationTypeRule` of Hive Federation
Composition v0.30.0
`src/supergraph/validation/rules/interface-key-missing-implementation-type.ts`.

The rule reads each subgraph that defines the interface. It skips a
subgraph older than federation `v2.3`, an `@interfaceObject` type, and an
interface with no resolvable `@key`. The reported key is the first
resolvable `@key`.
"""

from gql_composition.error_code import CompositionError, ErrorCode
from gql_composition.later_versions import GraphFacts, TypeFacts
from gql_composition.merged import (
    append_new,
    contains,
    join_and,
    type_names,
)
from gql_composition.state import TypeKind


def check_interface_key(
    facts: List[GraphFacts], mut found: List[String]
) -> List[CompositionError]:
    """Report a keyed interface that a subgraph does not fully implement.

    Args:
        facts: The subgraphs, in id order, after a clean subgraph phase.
        found: Receives the interface name for each error, in the same
            order.

    Returns:
        The `INTERFACE_KEY_MISSING_IMPLEMENTATION_TYPE` errors.
    """
    var errors = List[CompositionError]()
    var names = type_names(facts, TypeKind.INTERFACE)
    for index in range(len(names)):
        _check_interface(facts, String(names[index]), errors, found)
    return errors^


def _check_interface(
    facts: List[GraphFacts],
    interface_name: String,
    mut errors: List[CompositionError],
    mut found: List[String],
):
    """Append the errors for one interface.

    Args:
        facts: The subgraphs, in id order.
        interface_name: The interface.
        errors: The errors to append.
        found: Receives the interface name for each error.
    """
    var merged = _merged_implementers(facts, interface_name)
    sort(merged)
    var graph_index = 0
    while graph_index < len(facts):
        ref graph = facts[graph_index]
        graph_index += 1
        if graph.version_number < 203:
            continue
        var type_at = graph.find_kind(interface_name, TypeKind.INTERFACE)
        if type_at == -1:
            continue
        ref type = graph.types[type_at]
        if type.is_interface_object:
            continue
        var key = _resolvable_key(type)
        if key == -1:
            continue
        var missing = _missing(merged, type.implemented_by)
        if len(missing) == 0:
            continue
        found.append(String(interface_name))
        errors.append(
            CompositionError(
                _message(
                    graph.graph_name,
                    interface_name,
                    type.keys[key],
                    missing,
                ),
                ErrorCode.INTERFACE_KEY_MISSING_IMPLEMENTATION_TYPE,
                None,
            )
        )


def _resolvable_key(type: TypeFacts) -> Int:
    """Return the index of the first resolvable `@key`.

    Args:
        type: The interface in one subgraph.

    Returns:
        The index in `keys`, or -1.
    """
    for index in range(len(type.keys)):
        if type.key_resolvable[index]:
            return index
    return -1


def _message(
    graph_name: String,
    interface_name: String,
    key_fields: String,
    missing: List[String],
) -> String:
    """Return one Hive message.

    Args:
        graph_name: The subgraph name.
        interface_name: The interface.
        key_fields: The first resolvable `@key` field set.
        missing: The implementation types that subgraph does not define,
            sorted.

    Returns:
        The error message, including the `[subgraph]` prefix.
    """
    var word = String("type")
    var pronoun = String("it")
    if len(missing) > 1:
        word = "types"
        pronoun = "them"
    return (
        "["
        + graph_name
        + '] Interface type "'
        + interface_name
        + '" has a resolvable key (@key(fields: "'
        + key_fields
        + '")) in subgraph "'
        + graph_name
        + '" but that subgraph is missing some of the supergraph implementation'
        ' types of "'
        + interface_name
        + '". Subgraph "'
        + graph_name
        + '" should define '
        + word
        + " "
        + join_and(missing)
        + " (and have "
        + pronoun
        + ' implement "'
        + interface_name
        + '").'
    )


def _missing(merged: List[String], local: List[String]) -> List[String]:
    """Return merged implementers that one subgraph does not define.

    Args:
        merged: Every implementer, sorted.
        local: The implementers in one subgraph.

    Returns:
        The names from `merged` that are not in `local`, in sorted order.
    """
    var names = List[String]()
    for index in range(len(merged)):
        if not contains(local, merged[index]):
            names.append(String(merged[index]))
    return names^


def _merged_implementers(
    facts: List[GraphFacts], interface_name: String
) -> List[String]:
    """Return every object that implements an interface.

    Args:
        facts: The subgraphs, in id order.
        interface_name: The interface.

    Returns:
        The object names, once each, before sorting.
    """
    var names = List[String]()
    var graph_index = 0
    while graph_index < len(facts):
        ref graph = facts[graph_index]
        graph_index += 1
        var type_at = graph.find_kind(interface_name, TypeKind.INTERFACE)
        if type_at == -1:
            continue
        ref local = graph.types[type_at].implemented_by
        for index in range(len(local)):
            append_new(names, local[index])
    return names^
