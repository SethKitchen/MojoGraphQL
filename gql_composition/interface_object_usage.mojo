# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""An interface cannot be an `@interfaceObject` in every subgraph.

Port of `InterfaceObjectUsageErrorRule` of Hive Federation Composition
v0.30.0 `src/supergraph/validation/rules/interface-object-usage-error.ts`.

The rule also reports a Federation 1 subgraph that has `@key` on the
interface. That `@key` does not resolve the `__typename` that an
`@interfaceObject` type needs.
"""

from gql_composition.error_code import CompositionError, ErrorCode
from gql_composition.later_versions import GraphFacts
from gql_composition.merged import subgraph_names, type_names
from gql_composition.state import TypeKind


def check_interface_object_usage(
    facts: List[GraphFacts], mut found: List[String]
) -> List[CompositionError]:
    """Report an `@interfaceObject` that no interface can resolve.

    Args:
        facts: The subgraphs, in id order, after a clean subgraph phase.
        found: Receives the interface name for each error, in the same
            order.

    Returns:
        The `INTERFACE_OBJECT_USAGE_ERROR` errors.
    """
    var errors = List[CompositionError]()
    var names = type_names(facts, TypeKind.INTERFACE)
    for index in range(len(names)):
        _check_interface(facts, String(names[index]), errors, found)
    return errors^


def _check_interface(
    facts: List[GraphFacts],
    name: String,
    mut errors: List[CompositionError],
    mut found: List[String],
):
    """Append the error for one interface.

    Args:
        facts: The subgraphs, in id order.
        name: The interface name.
        errors: The errors to append.
        found: Receives the interface name for each error.
    """
    var objects = List[String]()
    var federation_1 = List[String]()
    var defined = False
    var graph_index = 0
    while graph_index < len(facts):
        ref graph = facts[graph_index]
        graph_index += 1
        var type_at = graph.find_kind(name, TypeKind.INTERFACE)
        if type_at == -1:
            continue
        ref type = graph.types[type_at]
        if type.is_interface_object:
            objects.append(String(graph.graph_name))
            continue
        defined = True
        if graph.version_number < 200 and len(type.keys) > 0:
            federation_1.append(String(graph.graph_name))
    if len(objects) == 0:
        return
    sort(objects)
    sort(federation_1)
    var message: String
    if not defined:
        message = (
            'Type "'
            + name
            + '" is declared with @interfaceObject in all the subgraphs in'
            " which it is defined (it is defined in "
            + subgraph_names(objects)
            + " but should be defined as an interface in at least one subgraph)"
        )
    elif len(federation_1) > 0:
        message = (
            'The @interfaceObject directive is used on type "'
            + name
            + '" in '
            + subgraph_names(objects)
            + ", which requires other subgraphs to resolve its type name via an"
            " interface @key. However, @key on an interface in a federation 1"
            " subgraph does not mean it can fulfill the __typename-resolution"
            " requirement that @interfaceObject depends on. For "
            + subgraph_names(federation_1)
            + ", either upgrade them to federation 2 subgraphs or remove @key"
            " from the type."
        )
    else:
        return
    found.append(name)
    errors.append(
        CompositionError(message, ErrorCode.INTERFACE_OBJECT_USAGE_ERROR, None)
    )
