<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# Subgraph

`gql_subgraph` builds an executable Apollo Federation subgraph from SDL. It is a port of `@apollo/subgraph` 2.17.1 (the npm package, MIT): `buildSubgraphSchema`, `printSubgraphSchema` and the `_entities` resolver. It needs `gql_language`, `gql_schema`, `gql_execution` and `gql_json`.

`@apollo/subgraph` 2.17.1 does not import `@apollo/federation-internals`, which has the Elastic License 2.0. This port does not read that package.

| Module | Contents | Upstream source |
| --- | --- | --- |
| `gql_subgraph.build_subgraph_schema` | `build_subgraph_schema`, `SchemaModule`, `SubgraphResolvers`, `SubgraphSchema` | `buildSubgraphSchema.ts`, `resolvers.ts` |
| `gql_subgraph.print_subgraph_schema` | `print_subgraph_schema`, `print_schema_with_directives` | `printSubgraphSchema.ts`, and `printSchemaWithDirectives` of `@graphql-tools/utils` 12.1.0 (MIT) |
| `gql_subgraph.entities` | `entities_resolver`, `ReferenceResolver`, `ReferenceResolvers` | `types.ts` |
| `gql_subgraph.subgraph` | `build_subgraph`, `Subgraph` | `buildSubgraph` of `buildSubgraphSchema.ts` |
| `gql_subgraph.link` | `find_federation_link`, `find_connect_link`, `LinkImports`, `SpecLink` | `link.ts` |
| `gql_subgraph.specs` | `SpecVersion`, and the definitions of the federation, link and connect specifications | `specs.ts` |
| `gql_subgraph.errors` | The messages of the `@link` errors | `errors.ts` |

```mojo
from gql_execution.execute import ExecutionArgs
from gql_language.parser import parse
from gql_subgraph.build_subgraph_schema import build_subgraph_schema
from gql_subgraph.print_subgraph_schema import print_subgraph_schema

var subgraph = build_subgraph_schema(parse(
    'extend schema @link(url: "https://specs.apollo.dev/federation/v2.3",'
    ' import: ["@key"])'
    ' type Query { me: User } type User @key(fields: "id") { id: ID! }'
))
var args = ExecutionArgs()
print(subgraph.execute(parse("{ _service { sdl } }"), args).to_json())
print(print_subgraph_schema(subgraph))
```

## Build a subgraph schema

| Function | Upstream call |
| --- | --- |
| `build_subgraph_schema(document)` | `buildSubgraphSchema(typeDefs)` |
| `build_subgraph_schema(modules)` | `buildSubgraphSchema([{ typeDefs, resolvers }, ...])` |
| `build_subgraph_schema(documents)` | `buildSubgraphSchema([typeDefs, ...])` |

The SDL of the modules is joined, as graphql-js `concatAST` joins it. The resolvers of each module are added in order, so a later module wins.

The result is a `SubgraphSchema`. It has these fields:

- `schema`: the executable `gql_schema` schema, with the federation types and fields.
- `resolvers`: the resolvers of `_service`, `_entities` and `_Entity`, then those of each module.
- `sdl`: the text of `_service.sdl`.

`SubgraphSchema.execute(document, args)` executes an operation. It does not validate the operation, and it does not read `args.resolvers`.

The resolvers of `_service` and `_entities` find the subgraph through a handle in the arena of the operation. `execute` adds the handle. When another executor runs the operation with `schema` and `resolvers.resolvers`, call `SubgraphSchema.attach(values)` on the arena of each operation. A `gql_server` plugin can call it in `execution_did_start`. [Compatibility](Compatibility) shows such a server.

## What federation adds

- An empty definition for each type that the SDL only extends.
- For federation 1: the definitions of `@key`, `@requires`, `@provides`, `@external`, `@tag` and `@extends`, and `scalar _FieldSet`.
- For federation 2: each directive and type of the linked version. A name that is not imported gets the `federation__` prefix, or the prefix of the `as` argument.
- For a schema with a `@link`: the `@link` definition and its types.
- For a schema that links the connect specification: the definitions of `@connect` and `@source`, and their types.
- `type _Service`. When there is an entity, also `scalar _Any` and `union _Entity`. The members are in the order of the JavaScript `sort`.
- `_entities(representations: [_Any!]!): [_Entity]!` when there is an entity, and `_service: _Service!`, on the query root type.

An entity is an object type with a `@key`, or an object type that implements an interface with a `@key`. A definition of the user replaces the definition with the same name.

`_service.sdl` depends on the subgraph:

- Federation 2: the complete document, with the federation definitions.
- Federation 1: the SDL of the user, without the federation definitions.
- Federation 2 with connectors: the document without `_Service`, `_entities` and `_service`.

The supported versions are federation 1, federation 2.0 to 2.15, and connect 0.1 to 0.4.

## Resolvers

`SubgraphResolvers` holds the resolver map of a module:

| Method | Upstream key |
| --- | --- |
| `field(type_name, field_name, resolve)` | A field resolver |
| `subscribe(type_name, field_name, subscribe)` | The `subscribe` key of a subscription field |
| `resolve_type(type_name, resolve)` | `__resolveType` |
| `is_type_of(type_name, check)` | `__isTypeOf` |
| `resolve_reference(type_name, resolve)` | `__resolveReference` |

A `ReferenceResolver` gets the arena, the representation, the context value and the `ResolveInfo`. It returns the entity, `null`, or an error value. The resolver gives the entity the `__typename` of its type. For an interface entity, the interface's `resolveType`, or the `__typename` of the value, gives the object type.

## Subscriptions and incremental delivery

A `subscribe` function returns the source event stream: a value that `Values.add_stream` made, such as the iterator of a `gql_stream` `PubSub`. `SubgraphSchema.subscribe(document, args)` runs a subscription, as graphql-js `subscribe` runs the schema of upstream. Each event of the stream gives one result. With no `subscribe` function, the call raises `Subscription field must return Async Iterable. Received: undefined.`, as graphql-js 16 does.

`SubgraphSchema.execute_incrementally(document, args)` runs `@defer` and `@stream`, as graphql-js 17 `experimentalExecuteIncrementally` runs the schema of upstream. The schema must define the directives. `@apollo/subgraph` adds nothing for them.

## Print a subgraph

`print_subgraph_schema(subgraph)` prints the complete schema with its directives, as `printSubgraphSchema` does. The text has the federation definitions, `_entities` and `_service`. It leaves out the scalars and the directives of the GraphQL specification. `print_schema_with_directives(schema)` prints any `Schema` in the same way.

Until 2.14.4, `printSubgraphSchema` left out what federation adds.

## Differences from @apollo/subgraph

- **Federation checks.** As upstream 2.17.1, `build_subgraph_schema` checks the `@link` directives and the GraphQL rules, and checks no federation rule. Use [Composition](Composition) to validate a subgraph.
- **Resolver maps.** A `GraphQLScalarType` and the internal values of an enum cannot be given. A `subscribe` function returns a `gql_stream` event stream, not an async iterator.
- **Execution.** Execution is synchronous. A `__resolveReference` that raises fails the whole `_entities` field. One that returns an error value fails its item only, as a rejected promise does.
- **Errors.** An error has the message of upstream, and no error class. An error message has no source excerpt.
- **Names.** An alias that is not a GraphQL name, such as `"@a-b"`, is a syntax error.
- **Not ported.** `@cacheControl` hints.

## Tests

The tests are in `tests/gql_subgraph/`. `@apollo/subgraph` 2.17.1 ships no tests in its npm package. The expected results come from `@apollo/subgraph` 2.17.1 in Node.js, with the cases of the upstream suites of 2.14.4 and one case for each new behavior. In `test_subscriptions.mojo`, the subscription of upstream runs, and each result is that of graphql-js `subscribe` in Node.js.

## Benchmarks

`bench/gql_subgraph/subgraph.mojo` runs against `@apollo/subgraph` 2.17.1 in `bench/baselines/js-subgraph/`. Both use `bench/fixtures/subgraph-catalog.graphql`, a federation 2.3 subgraph of 24 types.

| Workload | What it times |
| --- | --- |
| `subgraph/build-catalog` | Parse the SDL and build the subgraph schema |
| `subgraph/print-catalog` | `print_subgraph_schema` of the built schema |
| `subgraph/service-sdl` | Execute `{ _service { sdl } }` |
| `subgraph/entities-100` | Execute `_entities` with 100 representations and a `__resolveReference` |
