# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""The messages of the federation errors that building a subgraph raises.

Port of `@apollo/subgraph` 2.17.1 `src/errors.ts` (MIT).

**Differences from upstream.** Upstream has an error class for each problem.
A Mojo `Error` has only a message, so each function returns an `Error` with
the message of the class that it names.
"""

from gql_language.ast import Document
from gql_language.printer import print_node
from gql_subgraph.specs import (
    EARLIEST_CONNECT_VERSION,
    LATEST_CONNECT_VERSION,
    LATEST_FEDERATION_VERSION,
)


def _links_text(document: Document, links: List[Int]) -> String:
    """Return each `@link`, after a line break and a tab."""
    var out = String("")
    var index = 0
    while index < len(links):
        out += "\n\t" + print_node(document, links[index])
        index += 1
    return out^


def multiple_federation_links_error(
    document: Document, links: List[Int]
) -> Error:
    """Return the `MultipleFederationLinksError` of upstream.

    Args:
        document: The SDL.
        links: The `@link` nodes.

    Returns:
        The error.
    """
    return Error(
        "Schema links the federation specification more than once. Only a"
        " single @link to https://specs.apollo.dev/federation is allowed,"
        " found:"
        + _links_text(document, links)
    )


def unsupported_federation_version_error(url: String) -> Error:
    """Return the `UnsupportedFederationVersionError` of upstream.

    Args:
        url: The URL of the `@link`.

    Returns:
        The error.
    """
    return Error(
        'Unsupported federation version linked from "'
        + url
        + '". Expected a URL of the form'
        " https://specs.apollo.dev/federation/v2.x, up to "
        + String(LATEST_FEDERATION_VERSION)
        + "."
    )


def multiple_connect_links_error(document: Document, links: List[Int]) -> Error:
    """Return the `MultipleConnectLinksError` of upstream.

    Args:
        document: The SDL.
        links: The `@link` nodes.

    Returns:
        The error.
    """
    return Error(
        "Schema links the connect specification more than once. Only a single"
        " @link to https://specs.apollo.dev/connect is allowed, found:"
        + _links_text(document, links)
    )


def unsupported_connect_version_error(url: String) -> Error:
    """Return the `UnsupportedConnectVersionError` of upstream.

    Args:
        url: The URL of the `@link`.

    Returns:
        The error.
    """
    return Error(
        'Unsupported connect version linked from "'
        + url
        + '". Expected a URL of the form'
        " https://specs.apollo.dev/connect/v0.x, from "
        + String(EARLIEST_CONNECT_VERSION)
        + " up to "
        + String(LATEST_CONNECT_VERSION)
        + "."
    )


def unknown_import_error(name: String, specification: String) -> Error:
    """Return the `UnsupportedLinkImportError.unknownName` of upstream.

    Args:
        name: The imported name.
        specification: What the `@link` links, such as `federation
            specification v2.5`.

    Returns:
        The error.
    """
    return Error(
        'Cannot import "'
        + name
        + '": it is not part of the '
        + specification
        + "."
    )


def malformed_import_error(document: Document, node: Int) -> Error:
    """Return the `UnsupportedLinkImportError.malformed` of upstream.

    Args:
        document: The SDL.
        node: The value that is not an import.

    Returns:
        The error.
    """
    return Error(
        "Invalid @link import "
        + print_node(document, node)
        + '. Imports must be a string ("@key") or an object with a name and an'
        ' optional alias ({ name: "@key", as: "@primaryKey" }).'
    )
