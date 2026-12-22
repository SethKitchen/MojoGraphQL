# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
# Noncommercial use is free; commercial use requires a paid license.
# See LICENSE, LICENSE-COMMERCIAL.md and THIRD-PARTY-NOTICES.md.

"""Apollo Federation subgraphs: build a subgraph schema, print it, and
resolve its entities.

Port of `@apollo/subgraph` 2.17.1 (`apollographql/subgraph-js`, MIT) and of
`printSchemaWithDirectives` of `@graphql-tools/utils` 12.1.0 (MIT). See the
Subgraph page of the wiki.
"""
