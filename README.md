<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# MojoGraphQL

[![Mojo 1.3.0](https://img.shields.io/badge/Mojo-1.3.0-orange)](https://docs.modular.com/mojo/)
[![License: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/license-PolyForm%20Noncommercial%201.0.0-blue)](LICENSE)
[![Coverage requirement: 100% line, branch, condition, MC/DC](https://img.shields.io/badge/coverage%20requirement-100%25%20line%20%7C%20branch%20%7C%20condition%20%7C%20MC%2FDC-informational)](https://github.com/SethKitchen/MojoGraphQL/wiki/Coverage-tool)
[![Benchmark requirement: faster than upstream](https://img.shields.io/badge/benchmark%20requirement-faster%20than%20upstream-informational)](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks)

MojoGraphQL is a GraphQL library written from scratch in Mojo. It ports MIT licensed GraphQL projects: graphql-js, apollo-rs, Apollo Server, Apollo Client, Hive Router and others. Each part is a separate Mojo package, so you install only the parts that you need. Each port must be faster than its upstream, and a benchmark proves it.

The project has thirty-three finished packages.

`gql_language` has the lexer, parser, printer and visitor. `gql_json` reads and writes JSON. `gql_schema` holds the type system. `gql_validation` checks operations, and `gql_execution` runs them. `gql_http` is an HTTP/1.1 server and client. `gql_client` is the Apollo Client normalized cache.

`gql_server` is Apollo Server, and `gql_subgraph` builds Apollo Federation subgraphs. `gql_mcp` is the Apollo MCP Server. `gql_codegen` writes Mojo models for operations, as Apollo Kotlin does. `gql_composition` composes a supergraph, and `seamstress` (`gql_seamstress`) runs the offline Rover commands. `gql_router` plans and runs federated operations over a supergraph. `gql_http2`, `gql_tls` and `gql_http3` serve HTTP/2, HTTPS and HTTP/3, and fall back to what the network supports.

Subscriptions and streams go through the whole stack. `gql_stream` holds the event streams. `gql_execution` runs subscriptions and `@defer`/`@stream`. `gql_ws` and `gql_sse` carry them over WebSocket and Server-Sent Events, and `gql_http` streams `multipart/mixed`. `gql_ws_http2` and `gql_ws_http3` run WebSockets over HTTP/2 and HTTP/3. The client tries HTTP/3, then HTTP/2, then HTTP/1.1.

`gql_server_ws` adds subscriptions to `gql_server`, and `gql_router_stream` adds subscriptions and streamed `@defer` to `gql_router`. A user who needs no streams does not build these packages.

`gql_scorchql` is ScorchQL, a federated gateway. Subgraphs publish to it, and it composes them and serves the supergraph with `gql_router`. Its web explorer shows the schema, runs operations and draws query plans.

`gql_forge` is Forge, a control plane for those graphs. People and companies register the endpoints that they already host. Forge does not host the graphs. It stores telemetry, compares environments, and answers questions about the schemas.

The [feature checklist](#features) shows what is done and what is planned.

## Install

You need Linux on x86-64 or aarch64, macOS on Apple Silicon, or Windows with WSL 2. You also need [uv](https://docs.astral.sh/uv/) to install the Mojo toolchain.

```bash
git clone https://github.com/SethKitchen/MojoGraphQL.git
cd MojoGraphQL
uv venv --python 3.13 && uv pip install "mojo==1.3.0"
make check
```

The toolchain is pinned to Mojo `1.3.0` (`421b1046`). Other Mojo versions do not work. See [How to install](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-install) for the details and for Windows.

## Start

Parse a document, read its nodes, and print it again:

```mojo
from gql_language.ast import Role
from gql_language.parser import parse
from gql_language.printer import print_ast


def main() raises:
    var document = parse("query Hero($id: ID!) { hero(id: $id) { name } }")
    print(print_ast(document))
    for definition in document.definitions():
        var selections = document.child(definition, Role.SELECTION_SET)
        for field in document.children(selections, Role.SELECTION):
            print(document.name(field), document.location(field))
```

Run it from the repository root:

```bash
.venv/bin/mojo run -I . hello.mojo
```

A syntax error raises a `GraphQLError`. Print the error to get the graphql-js message and source excerpt. Call `to_json()` to get the GraphQL response error. The [Language reference](https://github.com/SethKitchen/MojoGraphQL/wiki/Language) gives the full API.

## Documentation

The wiki holds the documentation. Its source is in `docs/wiki/`.

- [Home](https://github.com/SethKitchen/MojoGraphQL/wiki/Home): the map of the documentation.
- [How to install](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-install): install the toolchain and run the checks.
- [How to pick packages](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-pick-packages): build and use only the packages that you need.
- [How to host a gateway](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-host-a-gateway): run ScorchQL, publish subgraphs, and open its explorer.
- [How to run Forge](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-run-Forge): start Forge and register a customer-hosted supergraph.
- [Language](https://github.com/SethKitchen/MojoGraphQL/wiki/Language): the `gql_language` reference.
- [Benchmarks](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks): how the benchmarks measure speed.
- [Coverage tool](https://github.com/SethKitchen/MojoGraphQL/wiki/Coverage-tool): how `make coverage` measures the tests.
- [How to add a feature](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-add-a-feature): port a part of an upstream project.
- [How to write documentation](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-write-documentation): the writing rules.

Read [CONTRIBUTING.md](CONTRIBUTING.md) before you open a pull request.

## Features

Each package ports one upstream project, or one part of it. A checked box is done and tested. An open box is planned.

### gql_language

Port of graphql-js 16.15.0 `src/language`.

- [x] [Source and source locations](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#source-and-sourcelocation)
- [x] [Lexer](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#lexer)
- [x] [Parser for documents, values, types and schema coordinates](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#parse-functions)
- [x] [AST in one arena](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#document)
- [x] [Printer](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#printer)
- [x] [Block strings and quoted strings](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#block-strings-and-quoted-strings)
- [x] [GraphQLError](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#graphqlerror)
- [x] Visitor
- [x] [AST utilities: `stripIgnoredCharacters`, `concatAST`, `separateOperations`, `getOperationAST`, `sortValueNode`](https://github.com/SethKitchen/MojoGraphQL/wiki/Language#ast-utilities)

### gql_schema

Port of graphql-js 16.15.0 `src/type` and the schema utilities of `src/utilities`.

- [x] [Build a schema from SDL, and extend it](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#build-extend-and-print)
- [x] [Print a schema as SDL](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#build-extend-and-print)
- [x] [SDL validation](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#sdl-validation)
- [x] [Schema validation](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#schema-validation)
- [x] [Type comparators](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#type-comparators)
- [x] Input value coercion and printing (`valueFromAST`, `astFromValue`)
- [x] [Breaking and dangerous changes (`findBreakingChanges`)](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#breaking-and-dangerous-changes)
- [x] [Sort a schema (`lexicographicSortSchema`) and `typeFromAST`](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#schema-utilities)
- [x] [Introspection and `buildClientSchema`](https://github.com/SethKitchen/MojoGraphQL/wiki/Schema#introspection-and-client-schemas)

### Packages

- [x] [`gql_json`](https://github.com/SethKitchen/MojoGraphQL/wiki/Json): a strict RFC 8259 parser and a `JSON.stringify` writer, for requests and responses.
- [x] [`gql_validation`](https://github.com/SethKitchen/MojoGraphQL/wiki/Validation): the validation rules of the GraphQL specification.
- [x] [`gql_execution`](https://github.com/SethKitchen/MojoGraphQL/wiki/Execution): execution of operations against a schema, with introspection, subscriptions, and [incremental delivery](https://github.com/SethKitchen/MojoGraphQL/wiki/Execution#incremental-delivery) of `@defer` and `@stream` from graphql-js 17.0.2.
- [x] [`gql_http`](https://github.com/SethKitchen/MojoGraphQL/wiki/Http): an HTTP/1.1 server, client and parser, for GraphQL over HTTP. It streams response bodies, chunked or held, and reads and writes `multipart/mixed`.
- [x] [`gql_kqueue`](https://github.com/SethKitchen/MojoGraphQL/wiki/Kqueue): the Linux calls that macOS does not have, through `kqueue`. Only the network packages use it.
- [x] [`gql_sse`](https://github.com/SethKitchen/MojoGraphQL/wiki/Sse): a port of graphql-sse, GraphQL over Server-Sent Events, in the single and distinct connection modes. `gql_sse_execution` runs its operations, subscriptions and `@defer`.
- [x] [`gql_http2`](https://github.com/SethKitchen/MojoGraphQL/wiki/Http2): HTTP/2 and HPACK in Mojo. The server detects the HTTP/2 preface and falls back to HTTP/1.1.
- [x] [`gql_tls`](https://github.com/SethKitchen/MojoGraphQL/wiki/Tls): TLS 1.3 and ALPN through the system OpenSSL, loaded at run time. Only users who pick it need OpenSSL.
- [x] [`gql_https2`](https://github.com/SethKitchen/MojoGraphQL/wiki/Https2): HTTP/2 over TLS. ALPN picks `h2`, and the same connection falls back to HTTPS/1.1.
- [x] [`gql_quic`](https://github.com/SethKitchen/MojoGraphQL/wiki/Quic): a QUIC transport in Mojo, a port of quinn-proto. OpenSSL does only the TLS handshake and the packet protection.
- [x] [`gql_http3`](https://github.com/SethKitchen/MojoGraphQL/wiki/Http3): HTTP/3 and QPACK over `gql_quic`, with `Alt-Svc`. Its client falls back in this order: h3, h2 over TLS, HTTPS/1.1, h2c, HTTP/1.1.
- [x] [`gql_stream`](https://github.com/SethKitchen/MojoGraphQL/wiki/Stream): event streams for subscriptions, polled by an epoll event loop with no thread per stream, and an in-process PubSub.
- [x] [`gql_ws`](https://github.com/SethKitchen/MojoGraphQL/wiki/Ws): WebSocket (RFC 6455) and the `graphql-transport-ws` protocol of graphql-ws, as server and client. `gql_ws_execution` runs its operations and subscriptions.
- [x] [`gql_server`](https://github.com/SethKitchen/MojoGraphQL/wiki/Server): a port of Apollo Server, with the request pipeline, plugins, batching, persisted queries, incremental delivery over `multipart/mixed` and a standalone server. `gql_server_ws` serves its subscriptions over graphql-ws, on the same port.
- [x] [`gql_subgraph`](https://github.com/SethKitchen/MojoGraphQL/wiki/Subgraph): a port of `@apollo/subgraph` and the Apollo Federation subgraph specification, with subscriptions and `@defer`.
- [x] [`gql_composition`](https://github.com/SethKitchen/MojoGraphQL/wiki/Composition): a port of Hive Federation Composition: subgraph validation, supergraph composition, satisfiability and contracts, for federation v1 and v2.0 to v2.15.
- [x] [`gql_router`](https://github.com/SethKitchen/MojoGraphQL/wiki/Router): a port of Hive Router. It plans a federated operation with the [query planner](https://github.com/SethKitchen/MojoGraphQL/wiki/Router#planner), runs the plan against the subgraphs, and serves the supergraph over HTTP. It has the operation cache, [authorization](https://github.com/SethKitchen/MojoGraphQL/wiki/Router#authorization) by `@authenticated`, `@requiresScopes` and `@policy`, and [null bubbling](https://github.com/SethKitchen/MojoGraphQL/wiki/Router#null-bubbling).
- [x] [`gql_router_stream`](https://github.com/SethKitchen/MojoGraphQL/wiki/RouterStream): subscriptions and streamed `@defer` through the router. Clients use WebSocket, SSE or multipart HTTP. Subgraphs use WebSocket or HTTP streaming, and each event gets its entities.
- [x] [`gql_client`](https://github.com/SethKitchen/MojoGraphQL/wiki/Client): a port of the Apollo Client normalized cache, `InMemoryCache` with type and field policies. It merges `@defer` and `@stream` payloads and writes each one, and each subscription result, to the cache. `gql_client_http` reads multipart HTTP responses.
- [x] [`gql_codegen`](https://github.com/SethKitchen/MojoGraphQL/wiki/Codegen): code generation in the style of Apollo Kotlin. It writes Mojo models for operations.
- [x] [`gql_compiler`](https://github.com/SethKitchen/MojoGraphQL/wiki/Compiler): a port of apollo-compiler and apollo-parser from apollo-rs. It has the schema and executable document models, the schema printer and validation. Its parser recovers from syntax errors.
- [x] [`gql_normalization`](https://github.com/SethKitchen/MojoGraphQL/wiki/Normalization): a port of the operation tooling of graphql-go-tools: operation normalization, minification and variables validation.
- [x] [`gql_mcp`](https://github.com/SethKitchen/MojoGraphQL/wiki/Mcp): a port of Apollo MCP Server.
- [x] [`gql_seamstress`](https://github.com/SethKitchen/MojoGraphQL/wiki/Seamstress): `seamstress`, a port of the MIT parts of the Rover CLI: `supergraph compose`, `subgraph introspect` and `graph introspect`.
- [x] [`gql_scorchql`](https://github.com/SethKitchen/MojoGraphQL/wiki/ScorchQL): ScorchQL, a federated gateway. It keeps a registry of published subgraphs, composes them on each publish, and reloads every worker without a restart. Its web explorer builds operations, runs them and draws query plans.
- [x] [`gql_forge`](https://github.com/SethKitchen/MojoGraphQL/wiki/Forge): Forge, a control plane for customer-hosted supergraphs. It records endpoints, pulls or stores schemas, compares environments, ingests telemetry and answers questions about the graph.
- [x] [Compatibility](https://github.com/SethKitchen/MojoGraphQL/wiki/Compatibility): the Apollo Federation subgraph compatibility suite, as tests of `gql_subgraph`. Every check passes, federated tracing (`ftv1`) included.

The `@apollo/subgraph` port does not use `@apollo/federation-internals`, which is Elastic licensed. It implements the public federation specification instead, with Hive Federation Composition as the MIT reference.

## Pick the parts you need

Each package is a top-level directory and a separate Mojo package. `packages.toml` lists each package and the packages that it imports. `make packages-check` refuses an import that `packages.toml` does not list, and a cycle.

Build one package and the packages that it depends on:

```bash
make package PKG=gql_language
```

The command writes one precompiled `dist/<package>.mojoc` file for the package and for each package in its dependency closure. It builds nothing else. Put the files on the import path of your project with `-I dist`. A precompiled package loads only in the Mojo version that built it. On another Mojo version, copy the source directories of the closure instead. See [How to pick packages](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-pick-packages).

| Package | Status | Depends on | Ports |
| --- | --- | --- | --- |
| `gql_language` | Done | nothing | graphql-js 16.15.0 `src/language` |
| `gql_json` | Done | nothing | RFC 8259; ECMAScript `JSON.stringify` |
| `gql_schema` | Done | `gql_language`, `gql_json` | graphql-js `src/type`, `src/utilities` |
| `gql_validation` | Done | `gql_schema` | graphql-js `src/validation` |
| `gql_execution` | Done | `gql_schema`, `gql_json`, `gql_stream` | graphql-js 16.15.0 `src/execution`; graphql-js 17.1.0 incremental delivery |
| `gql_http` | Done | nothing | RFC 9110, RFC 9112; GraphQL over HTTP |
| `gql_sse` | Done | `gql_http`, `gql_json`, `gql_stream` | graphql-sse 2.6.4 |
| `gql_sse_execution` | Done | `gql_sse`, `gql_execution`, `gql_validation` | graphql-sse 2.6.4 `handler.ts` |
| `gql_kqueue` | Done | none | none; macOS only |
| `gql_stream` | Done | `gql_json` | graphql-subscriptions PubSub and `withFilter` |
| `gql_ws` | Done | `gql_http`, `gql_stream` | RFC 6455; graphql-ws `graphql-transport-ws`; tungstenite |
| `gql_ws_execution` | Done | `gql_ws`, `gql_execution`, `gql_validation` | graphql-ws `useServer` |
| `gql_ws_http2` | Done | `gql_ws`, `gql_http2` | RFC 8441; h2 0.4.21 extended CONNECT |
| `gql_ws_http3` | Done | `gql_ws_http2`, `gql_http3` | RFC 9220; hyperium/h3 extended CONNECT |
| `gql_http2` | Done | `gql_http` | hyperium/h2 0.4.21; RFC 9113, RFC 7541 |
| `gql_tls` | Done | `gql_http`; system OpenSSL 3 at run time | RFC 8446, RFC 7301 |
| `gql_https2` | Done | `gql_tls`, `gql_http2` | RFC 9113 over TLS; RFC 7301 |
| `gql_quic` | Done | `gql_tls`; system OpenSSL 3.5 at run time | quinn-proto 0.11.19; RFC 9000, RFC 9001, RFC 9002 |
| `gql_http3` | Done | `gql_quic`, `gql_https2`; OpenSSL 3.5 at run time | hyperium/h3; RFC 9114, RFC 9204 |
| `gql_server` | Done | `gql_validation`, `gql_execution`, `gql_http`, `gql_stream` | Apollo Server 6.0.1 |
| `gql_server_ws` | Done | `gql_server`, `gql_ws_execution` | Apollo Server 6.0.1 subscriptions with graphql-ws |
| `gql_subgraph` | Done | `gql_execution` | `@apollo/subgraph` 2.17.1 |
| `gql_composition` | Done | `gql_language` | Hive Federation Composition v0.30.0 |
| `gql_router` | Done | `gql_language`, `gql_json`, `gql_http`, `gql_validation` | Hive Router 0.6.2 query planner, executor and pipeline |
| `gql_router_stream` | Done | `gql_router`, `gql_ws`, `gql_stream` | Hive Router 0.6.2 subscriptions; streamed `@defer` |
| `gql_client` | Done | `gql_language`, `gql_json` | Apollo Client 4.3.12 `src/cache`, `src/incremental` |
| `gql_client_http` | Done | `gql_http`, `gql_json` | Apollo Client 4.3.12 `parseAndCheckHttpResponse.ts` |
| `gql_codegen` | Done | `gql_validation`, `gql_json` | Apollo Kotlin `apollo-compiler` |
| `gql_compiler` | Done | `gql_language` | apollo-compiler 1.34.0 (apollo-rs) |
| `gql_normalization` | Done | `gql_schema`, `gql_json` | graphql-go-tools v2 `astnormalization`, `astminify`, `variablesvalidation` |
| `gql_mcp` | Done | `gql_validation`, `gql_http` | Apollo MCP Server 2.4.0 |
| `gql_seamstress` | Done | `gql_composition`, `gql_execution`, `gql_http` | Rover 1.0.0, MIT parts |
| `gql_scorchql` | Done | `gql_router_stream`, `gql_composition`, `gql_ws` | None: original work |
| `gql_forge` | Done | `gql_schema`, `gql_http` | None: original work |

The dependencies of a planned package can change before it is written. `packages.toml` is the record for each package that exists.

## Benchmarks

On Linux, Mojo is faster than every baseline on 127 of the 128 workloads. On an Apple M2 Pro, it is faster on 118 of the 128. Each package with a hot path has a benchmark against its upstream library, on the same fixtures. Mojo must be faster than every baseline.

The exception on Linux is `subgraph introspect` in `gql_seamstress`, at 0.85x of the speed of Rover. The command does almost no work, so its time is the start of the Mojo runtime. [Benchmarks](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks#a-program-that-only-starts) gives the measurements. [Results on macOS](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks#results-on-macos) lists the exceptions on the Mac.

The table has the Linux results.

| Package | Workload | Mojo 1.3 | Mojo 1.2 | Fastest other library | Mojo speedup |
| --- | --- | ---: | ---: | --- | ---: |
| `gql_language` | Parse the GitHub schema (368 KB of SDL) | 419 µs | 528 µs | graphql-go-tools, 2.62 ms | 6.27x |
| `gql_language` | Parse the introspection query (graphql-js benchmark) | 3.82 µs | 3.53 µs | graphql-go-tools, 8.07 µs | 2.11x |
| `gql_language` | Print the kitchen sink (graphql-js benchmark) | 2.04 µs | 2.30 µs | apollo-compiler, 2.32 µs | 1.14x |
| `gql_language` | Strip ignored characters from the GitHub schema | 703 µs | 776 µs | graphql-js, 4.49 ms | 6.39x |
| `gql_json` | Parse the introspection result | 1.53 ms | 1.33 ms | Node.js `JSON`, 2.72 ms | 1.77x |
| `gql_json` | Stringify a small response | 1.47 µs | 1.38 µs | astjson, 1.97 µs | 1.34x |
| `gql_http` | Parse a request | 176 ns | 200 ns | hyper and httparse, 180 ns | 1.02x |
| `gql_http` | Keep-alive request with a JSON body | 5.95 µs | 5.79 µs | hyper and httparse, 9.59 µs | 1.61x |
| `gql_http` | Stream a chunked response of 16 parts | 6.47 µs | 5.96 µs | hyper and httparse, 16.7 µs | 2.57x |
| `gql_http` | Parse a `multipart/mixed` body of 100 parts | 79.2 µs | 65.7 µs | meros, 184 µs | 2.32x |
| `gql_sse` | Subscribe and send 1000 `next` events | 935 µs | 968 µs | graphql-sse, 2.36 ms | 2.53x |
| `gql_sse` | Parse 1000 `next` events | 307 µs | 298 µs | graphql-sse, 692 µs | 2.25x |
| `gql_http2` | HPACK encode a GraphQL request header block | 671 ns | 680 ns | hyper and h2, 876 ns | 1.31x |
| `gql_http2` | HPACK decode the same block | 960 ns | 960 ns | hyper and h2, 2.36 µs | 2.46x |
| `gql_http2` | h2c round trip with a small JSON body | 34.6 µs | 35.1 µs | hyper and h2, 38.8 µs | 1.12x |
| `gql_tls` | TLS keep-alive request round trip | 38.2 µs | 39.4 µs | hyper, h2 and rustls, 41.0 µs | 1.07x |
| `gql_https2` | h2 over TLS round trip with a small JSON body | 40.9 µs | 41.6 µs | hyper, h2 and rustls, 53.8 µs | 1.32x |
| `gql_quic` | Echo 32 bytes on one QUIC stream | 40.7 µs | 41.6 µs | quinn, 47.6 µs | 1.17x |
| `gql_http3` | QPACK encode a request header block | 590 ns | 630 ns | h3 and quinn, 2.05 µs | 3.47x |
| `gql_http3` | QPACK decode a request header block | 1.01 µs | 1.08 µs | h3 and quinn, 2.61 µs | 2.59x |
| `gql_http3` | HTTP/3 round trip with a small JSON body | 49.0 µs | 50.6 µs | h3 and quinn, 57.8 µs | 1.18x |
| `gql_schema` | Parse and build the GitHub schema | 1.06 ms | 1.13 ms | apollo-compiler, 8.15 ms | 7.71x |
| `gql_schema` | Validate the GitHub schema SDL (graphql-js benchmark) | 2.69 ms | 3.11 ms | graphql-js, 7.54 ms | 2.80x |
| `gql_schema` | Build a schema from a parsed AST, as graphql-js `buildASTSchema` (graphql-js benchmark) | 480 µs | 526 µs | graphql-js, 4.71 ms | 9.81x |
| `gql_compiler` | Build a schema from a parsed AST, as apollo-compiler `Schema::from_ast` | 170 µs | 167 µs | apollo-compiler, 347 µs | 2.04x |
| `gql_compiler` | Build the GitHub query against the GitHub schema | 35.0 µs | 34.2 µs | apollo-compiler, 73.8 µs | 2.11x |
| `gql_compiler` | Print the GitHub schema, as apollo-compiler `Schema::to_string` | 489 µs | 492 µs | apollo-compiler, 892 µs | 1.82x |
| `gql_compiler` | Validate `many_arguments` (apollo-compiler benchmark) | 1.47 ms | 1.67 ms | apollo-compiler, 3.95 ms | 2.69x |
| `gql_compiler` | Validate `big_schema_many_fragments` (apollo-compiler benchmark) | 1.11 ms | 1.11 ms | apollo-compiler, 3.62 ms | 3.27x |
| `gql_compiler` | Parse with syntax error recovery: `many_aliases` (apollo-parser benchmark) | 374 µs | 434 µs | apollo-parser, 2.62 ms | 7.00x |
| `gql_compiler` | Parse with syntax error recovery: the supergraph (apollo-parser benchmark) | 37.3 µs | 44.0 µs | apollo-parser, 278 µs | 7.43x |
| `gql_normalization` | Normalize an operation (graphql-go-tools benchmark) | 465 ns | 480 ns | graphql-go-tools, 634 ns | 1.36x |
| `gql_normalization` | Minify an operation (graphql-go-tools benchmark) | 11.3 µs | 10.5 µs | graphql-go-tools, 33.5 µs | 2.96x |
| `gql_normalization` | Fragment spread depth (graphql-go-tools benchmark) | 79.3 ns | 80.0 ns | graphql-go-tools, 894 ns | 11.3x |
| `gql_stream` | Publish to 1000 subscribers | 157 µs | 176 µs | graphql-subscriptions, 1.04 ms | 6.66x |
| `gql_execution` | Subscribe, publish 100 events and execute each | 187 µs | 206 µs | graphql-js, 549 µs | 2.94x |
| `gql_execution` | Execute 100 `@defer` fragments and deliver each payload | 124 µs | 133 µs | graphql-js 17.1.0, 297 µs | 2.39x |
| `gql_execution` | Execute a `@stream` of 1000 items | 265 µs | 313 µs | graphql-js 17.1.0, 1.16 ms | 4.36x |
| `gql_ws` | Parse a WebSocket frame | 88.1 ns | 100 ns | tungstenite and tokio-tungstenite, 1.05 µs | 11.9x |
| `gql_ws` | Echo a message over a WebSocket | 4.78 µs | 4.88 µs | ws, 10.8 µs | 2.25x |
| `gql_ws_http2` | Echo a message over a WebSocket on HTTP/2 (RFC 8441) | 4.74 µs | 4.84 µs | h2 and tungstenite, 9.86 µs | 2.08x |
| `gql_ws` | Send 1000 subscription events over graphql-transport-ws | 1.46 µs per event | 1.47 µs per event | graphql-ws, 18.1 µs | 12.3x |
| `gql_validation` | Validate the introspection query (graphql-js benchmark) | 32.8 µs | 38.5 µs | graphql-js, 301 µs | 9.18x |
| `gql_validation` | `many_same_nested_field` (apollo-compiler benchmark) | 111 µs | 622 µs | apollo-compiler, 2.14 ms | 19.4x |
| `gql_validation` | `big_schema_many_fragments` (apollo-compiler benchmark) | 331 µs | 384 µs | apollo-compiler, 3.81 ms | 11.5x |
| `gql_execution` | Execute the introspection query on the GitHub schema (graphql-js benchmark) | 1.70 ms | 2.36 ms | graphql-js, 22.2 ms | 13.0x |
| `gql_execution` | Parse and execute many repeated fields (graphql-js benchmark, no validation) | 10.6 µs | 13.8 µs | graphql-js, 190 µs | 17.8x |
| `gql_execution` | Build a client schema from the GitHub introspection result | 2.57 ms | 2.99 ms | graphql-js, 5.73 ms | 2.23x |
| `gql_client` | Write a 1000-item query result into a new cache | 1.64 ms | 1.71 ms | Apollo Client, 16.5 ms | 10.1x |
| `gql_client` | Read a 1000-item query from the cache | 844 µs | 811 µs | Apollo Client, 9.61 ms | 11.4x |
| `gql_client` | Extract the cache as JSON text | 498 µs | 594 µs | Apollo Client, 1.07 ms | 2.15x |
| `gql_client` | Merge 100 deferred chunks into one result | 139 µs | 139 µs | Apollo Client, 447 µs | 3.22x |
| `gql_server` | Execute a small operation | 1.77 µs | 2.05 µs | Apollo Server, 14.3 µs | 8.06x |
| `gql_server` | Answer an automatic persisted query hit | 2.10 µs | 2.21 µs | Apollo Server, 12.9 µs | 6.14x |
| `gql_server` | Serve a small POST over HTTP | 17.1 µs | 17.2 µs | Apollo Server, 78.7 µs | 4.61x |
| `gql_server` | Execute with a federated trace (`ftv1`) | 16.3 µs | 17.4 µs | Apollo Server, 62.3 µs | 3.81x |
| `gql_server` | Answer a `@defer` request over `multipart/mixed` | 26.1 µs | 31.5 µs | Apollo Server, 76.2 µs | 2.92x |
| `gql_subgraph` | Build a catalog subgraph schema | 274 µs | 406 µs | `@apollo/subgraph`, 1.06 ms | 3.89x |
| `gql_subgraph` | Print the catalog subgraph schema | 61.0 µs | 32.8 µs | `@apollo/subgraph`, 411 µs | 6.74x |
| `gql_subgraph` | Answer `_service { sdl }` | 1.30 µs | 1.20 µs | `@apollo/subgraph`, 243 µs | 187x |
| `gql_subgraph` | Resolve 100 entities | 88.9 µs | 85.3 µs | `@apollo/subgraph`, 263 µs | 2.96x |
| `gql_mcp` | List 200 operation tools | 562 µs | 582 µs | Apollo MCP Server, 2.82 ms | 5.02x |
| `gql_mcp` | Call an operation tool | 66.6 µs | 66.3 µs | Apollo MCP Server, 264 µs | 3.97x |
| `gql_mcp` | Call the search tool | 558 µs | 601 µs | Apollo MCP Server, 3.72 ms | 6.67x |
| `gql_mcp` | Call the introspect tool | 139 µs | 154 µs | Apollo MCP Server, 680 µs | 4.89x |
| `gql_mcp` | Call the validate tool | 52.3 µs | 54.3 µs | Apollo MCP Server, 234 µs | 4.48x |
| `gql_mcp` | Make a tool from a large operation | 510 µs | 575 µs | Apollo MCP Server, 3.30 ms | 6.48x |
| `gql_codegen` | Generate code for four operations on the GitHub schema | 3.53 ms | 4.48 ms | Apollo Kotlin, 140 ms | 39.5x |
| `gql_composition` | Validate the subgraphs of the Netflix DGS example | 7.88 ms | 8.29 ms | Hive, 34.4 ms | 4.36x |
| `gql_composition` | Validate a huge subgraph schema | 43.9 ms | 44.4 ms | Hive, 183 ms | 4.16x |
| `gql_router` | Plan the Hive Router benchmark query (`qp_benches.rs`) | 522 µs | 569 µs | Hive Router, 644 µs | 1.23x |
| `gql_router` | Execute the plan of that query against canned subgraph responses | 161 µs | 157 µs | Hive Router, 180 µs | 1.12x |
| `gql_router_stream` | Run one subscription event with an entity fetch (Hive e2e supergraph) | 2.50 µs | 2.48 µs | Hive Router, 3.85 µs | 1.54x |
| `gql_seamstress` | `supergraph compose` of five subgraphs | 1.10 ms | 1.25 ms | Hive `composeServices`, 6.11 ms | 5.56x |
| `gql_seamstress` | `graph introspect` of the GitHub schema | 18.2 ms | 18.0 ms | Rover, 18.6 ms | 1.02x |
| `gql_seamstress` | `subgraph introspect` of the catalog subgraph | 9.82 ms | 9.23 ms | Rover, 8.32 ms | 0.85x |

Each time is one operation: the fastest of 5 rounds of at least one second, after a warm-up. Every program ran three times, and the fastest time counts. The numbers are from one full run on 2026-12-22, on a Linux cloud machine with an Intel Xeon at 2.10 GHz and 4 logical cores. Mojo 1.3.0 runs this version, and Mojo 1.2.0 runs the version before the upgrade, on the same machine. Other machines give other times and other ratios. Each workload compares libraries that do the same work: [Benchmarks](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks#like-for-like) explains the schema builds.

```bash
make bench         # run the benchmarks and write the report
make bench-check   # fail when a baseline is faster than Mojo
```

[bench/RESULTS.md](bench/RESULTS.md) holds the latest results of Linux, and [bench/RESULTS-macos.md](bench/RESULTS-macos.md) those of macOS. [Benchmarks](https://github.com/SethKitchen/MojoGraphQL/wiki/Benchmarks) explains the method.

## Development

| Command | What it does |
| --- | --- |
| `make check` | Format check, package graph, lint, tests and documentation |
| `make test` | Build and run the test suites; fail a test that takes more than 5 seconds |
| `make lint` | Check docstrings and warnings, as errors |
| `make coverage` | Measure line, branch, condition and MC/DC coverage; fail below 100% |
| `make bench` | Run the benchmarks against the upstream libraries |
| `make bench-check` | Fail when Mojo is not the fastest |
| `make package` | Build precompiled `.mojoc` packages into `dist/` |
| `make fmt` | Format the sources |
| `make packages-check` | Enforce the package graph in `packages.toml` |
| `make docs-check` | Check the documentation writing rules |
| `make clean` | Remove the build outputs |

Add `PKG=<name>` to limit a task to one package. For `test`, `lint` and `coverage`, that is the package and every package that depends on it. All the tools are Mojo programs. The project has no Python.

## License

MojoGraphQL is free for noncommercial use under the [PolyForm Noncommercial License 1.0.0](LICENSE). Commercial use needs a paid license. See [LICENSE-COMMERCIAL.md](LICENSE-COMMERCIAL.md).

The upstream projects are MIT licensed, and their notices are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). MojoGraphQL ports no Apache-only code and no Elastic licensed code.
