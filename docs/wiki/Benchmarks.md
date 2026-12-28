<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# Benchmarks

Each MojoGraphQL port must be faster than the upstream library that it ports. The benchmarks measure each implementation with the same method on the same input. `make bench-check` fails when a baseline is faster than Mojo.

## Why the rule exists

A port to Mojo is useful only when it is faster than the library that it replaces. A benchmark that runs with every change keeps a slow change from going in unseen. So the rule is a check, like the tests and the coverage.

When a baseline is faster, make the Mojo code faster. Do not make the workload smaller, and do not change the fixture.

## Run the benchmarks

```bash
make bench                         # run all, write the report
make bench-check                   # also fail when a baseline is faster
make bench PKG=gql_language        # one package and its dependents
```

The baselines need Node.js and npm, Cargo, and Go. `tools/bench.mojo` looks for them on `PATH`, then in `~/node/bin`, `~/.cargo/bin` and `~/go-sdk/go/bin`.

## Baselines

| Baseline | Language | Directory |
| --- | --- | --- |
| apollo-parser 0.8.8, from apollo-rs | Rust, a concrete syntax tree | `bench/baselines/rust` |
| apollo-compiler 1.34.0, from apollo-rs | Rust, an AST | `bench/baselines/rust` |
| graphql-go-tools 2.38.0 | Go | `bench/baselines/go` |
| graphql-js 16.15.0 | JavaScript, on Node.js | `bench/baselines/js` |
| graphql-js 16.15.0 `subscribe` and graphql-subscriptions 3.1.0 `PubSub`, for `gql_stream` and `gql_execution` | JavaScript, on Node.js | `bench/baselines/js-stream` |
| Apollo Client 4.3.12 `InMemoryCache`, for `gql_client` | JavaScript, on Node.js, the production build | `bench/baselines/js-client` |

A baseline runs only the workloads that its library has. For example, apollo-parser has no printer, so it has no `print` workloads.

## Method

Every program, Mojo or baseline, uses the same method for each workload:

1. It reads the fixture from `bench/fixtures/`.
2. It warms up for 200 ms.
3. It runs 5 timed rounds. Each round lasts at least one second.
4. It reports the fastest round, as nanoseconds for one operation.

The fastest round is the time with the least noise from the machine. Each program prints one line for each workload: `BENCH <workload> <nanoseconds per op>`.

`tools/bench.mojo` builds each `bench/<package>/*.mojo` in release mode, and runs it from the repository root. Then it builds and runs each baseline, one at a time, from its own directory. No two programs run at the same time.

The tool does all of this three times, and keeps the fastest time of each program. The passes are far apart. So a slow minute of the machine does not decide a comparison. The rule is the same for Mojo and for each baseline.

## A program that only starts

On the Linux machine of the latest run, Rover is faster than Mojo on one workload: `seamstress/subgraph-introspect-catalog`. Rover takes 8.3 ms, and `seamstress` takes 9.8 ms. So `make bench-check` fails there.

The workload times a whole process, from its start to its exit. A Mojo program that only prints two letters takes 9.7 ms to 10.8 ms on the same machine. The Mojo runtime reads the devices of the machine, starts its threads and measures the clock before `main` runs. This project cannot change that code. On the Intel N150 of the run of 2026-10-23, `seamstress` took 12.3 ms and Rover took 23.1 ms.

## Results on macOS

On an Apple M2 Pro with macOS 27.3, Mojo is faster than every baseline on 118 of the 128 workloads. The run is from 2026-12-28. `make bench-check` fails there, because a baseline is faster on these 10 workloads:

| Workload | Mojo | Fastest baseline | Mojo speedup |
| --- | ---: | --- | ---: |
| `seamstress/graph-introspect-github` | 26.9 ms | Rover, 18.1 ms | 0.67x |
| `hive-router/query_plan` | 678 µs | Hive Router, 467 µs | 0.69x |
| `incremental/defer-100` | 202 µs | graphql-js, 143 µs | 0.71x |
| `seamstress/subgraph-introspect-catalog` | 17.6 ms | Rover, 12.9 ms | 0.74x |
| `quic/echo-roundtrip-32b` | 119 µs | quinn, 97.2 µs | 0.81x |
| `h3/roundtrip-small-json` | 126 µs | h3 and quinn, 103 µs | 0.82x |
| `hive-router/subscription-event` | 3.13 µs | Hive Router, 2.69 µs | 0.86x |
| `http/parse-request` | 226 ns | hyper and httparse, 216 ns | 0.96x |
| `hive-router/execute` | 139 µs | Hive Router, 138 µs | 0.99x |
| `sse/subscribe-1000-next` | 1.18 ms | graphql-sse, 1.16 ms | 0.99x |

Two causes are known:

- The Mojo runtime allocates memory slowly on macOS. One allocation and its release take about 57 ns, and the `malloc` and `free` of the system take about 13 ns. One operation of `query_plan` makes about 8,300 allocations. In an experiment with the `malloc` of the system, `query_plan` took 374 µs, `defer-100` 103 µs, `subscription-event` 1.95 µs and `subscribe-1000-next` 820 µs. Each of these is faster than its baseline.
- The Mojo runtime starts slowly. A Mojo program that only prints two letters takes 11.8 ms on this Mac. An empty C program takes 5.6 ms, and `rover --version` takes 8.1 ms. Both `seamstress` workloads time a whole process.

This project cannot change the runtime. Code that allocates less memory is faster on both systems.

The causes for the other workloads are not measured. Security software of the machine used one of its 10 cores during the run. The three passes make this effect smaller.

## Fixtures

All implementations read the same bytes. The fixtures are in `bench/fixtures/`, and its `README.md` gives the origin of each file.

- `kitchen-sink.graphql` and `github-schema.graphql` come from graphql-js 16.14.2 `benchmark/`. Do not change them.
- `github-query.graphql` is a MojoGraphQL query that is valid against the GitHub schema.

## Workloads

- `parse/<fixture>` parses the text into a document.
- `print/<fixture>` parses the text and prints the document again, as graphql-js `print(parse(text))`.

## Like for like

A workload compares two libraries only when both do the same work. A schema build is the main case:

- `graphql-js/build-ast-schema` runs graphql-js `buildASTSchema`. It resolves every type reference and orders the type map. `gql_schema` does the same work, so it is compared with graphql-js.
- `apollo-compiler/schema-from-ast` runs apollo-compiler `Schema::builder().add_ast(&ast).build()`. It points into the AST and resolves no types. `gql_compiler` ports that model, so it is compared with apollo-compiler.
- `apollo-compiler/executable-from-ast` runs apollo-compiler `ExecutableDocument::builder` with `add_ast_document` and `build`, on the GitHub query against the GitHub schema. It resolves each field definition and does not validate. `gql_compiler.executable` ports that model, so it is compared with apollo-compiler.
- `apollo-compiler/schema-serialize` runs apollo-compiler `schema.to_string()` on the GitHub schema. The schema is built outside the timer. `gql_compiler.serialize` ports that printer, so it is compared with apollo-compiler.
- `apollo-compiler-validate/<name>` runs the same `ExecutableDocument::parse_and_validate` as `apollo-compiler/<name>`, for the eight executable validation benchmarks of apollo-compiler. The Rust baseline times each closure under both names. `gql_compiler` ports that validation, so it is compared with apollo-compiler under the `apollo-compiler-validate/` name. `gql_validation` is compared under the `apollo-compiler/` name.

Until `gql_compiler` existed, the apollo-compiler build was a baseline of `graphql-js/build-ast-schema`. That pairing compared different work, so it moved to its own workload.

## Results

`make bench` writes `bench/RESULTS.md`. It has one table for each workload, with the time of each implementation and its speedup. It also names the machine and the toolchains. The speedup is the baseline time divided by the Mojo time, so a speedup above 1.00 means that Mojo is faster.

Do not edit `bench/RESULTS.md` by hand. On macOS, the tool writes `bench/RESULTS-macos.md`, so a run on a Mac keeps the report of Linux. Numbers from different machines are not comparable. `bench/results/` keeps the report of each earlier Mojo version.

## The check

`make bench-check` fails when a baseline is faster than Mojo on a workload that both run. It names each such workload. It also fails when a baseline does not build or prints no results, because a missing comparison is not a pass.

## Add a benchmark

1. Make `bench/<package>/<name>.mojo`. Use the method above, and print one `BENCH` line for each workload.
2. Add the same workload to each baseline whose library has the feature.
3. Use the existing fixtures where you can. Record the origin of a new fixture in `bench/fixtures/README.md`.
4. Run `make bench-check PKG=<package>`.
