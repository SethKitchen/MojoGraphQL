<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# MojoGraphQL: rules for AI assistants and contributors

MojoGraphQL ports MIT licensed GraphQL libraries to Mojo. Read the [README](README.md) first and [CONTRIBUTING.md](CONTRIBUTING.md) second. The wiki source is `docs/wiki/`.

## Language

- Write American English everywhere: `color`, `center`, `gray`, `behavior`, `-ize`. `make docs-check` flags British spellings in the documentation.
- Write documentation in Simplified Technical English (ASD-STE100). Short sentences, one instruction per sentence, active voice, "must" and "can". See [How to write documentation](https://github.com/SethKitchen/MojoGraphQL/wiki/How-to-write-documentation).
- Put the main point first, in every page and every section.
- Keep the Diátaxis types apart: a tutorial teaches, a how-to solves a task, a reference states, an explanation says why.

## Code

- `make check` must pass before a commit. `make coverage` must stay at 100% for lines, branches, conditions and MC/DC.
- Each test must run in 5 seconds or less (`TEST_TIMEOUT`). When a test is slower, make the library faster. Do not change the test.
- Every public symbol has a docstring with `Args`, `Returns` and `Raises`.
- Every id, mode and kind is a type with `is_valid`, not a bare integer: `TokenKind`, `Kind`, `Role`, `OperationType`, `DirectiveLocation`.
- Keep the upstream API, names and behavior. A change from upstream needs the correction process in CONTRIBUTING.md, and a "Differences from upstream" entry in the module docstring and the wiki page.
- Tests are `tests/<package>/test_*.mojo`. Port them from the upstream test suite where one exists, and name the upstream file in the module docstring.

## Packages

- Each package is a top-level directory with an `__init__.mojo`, listed in `packages.toml` with its `depends` and `upstream`.
- A package imports only the packages that it lists. `make packages-check` enforces this, and refuses a cycle.
- A user builds one package and its closure with `make package PKG=<name>`. Do not add an import that pulls in a package the user did not ask for.
- A package with a hot path has a benchmark in `bench/<package>/` against its upstream. `make bench-check` must pass: Mojo must be faster than every baseline.

## Linux and macOS

- The project runs on Linux and macOS. Put code for one system in a
  `comptime if` on `CompilationTarget.is_macos()`, or in a function that starts
  with that `comptime assert`. The coverage tool then measures it on its own
  system only.
- Linux-only calls have a macOS version in `gql_kqueue`. Do not write an error
  number or a socket constant as a number: import it from `gql_http.socket`.
- In a test, wait for a socket before you use it. A loopback connection or
  message on macOS can arrive after the call returns.

## Licensing

- Port only MIT code, or the MIT arm of a dual license. Never port code that is only Apache-2.0, and never port Elastic License 2.0 code.
- `@apollo/subgraph` imports `@apollo/federation-internals`, which is Elastic licensed. Implement federation logic from the public specification and from Hive Federation Composition (MIT), never from `internals-js`.
- Record the upstream revision of each port in `packages.toml` and in `THIRD-PARTY-NOTICES.md`. The excluded files are listed there.

## Tooling

- All the tooling is Mojo: `tools/packages.mojo`, `tools/run_suite.mojo`, `tools/doc_lint.mojo`, `tools/bench.mojo` and `coverage/`. Do not add Python, or any other language, to the project.
- The benchmark baselines in `bench/baselines/` run the upstream libraries in their own languages. They are measurements, not tooling.

## Toolchain

The pin is exact: Mojo `1.3.0` (`421b1046`), installed with
`uv venv --python 3.13 && uv pip install "mojo==1.3.0"`. It is a pin and not a floor,
because one source cannot serve two minor versions. These things moved in
1.1, 1.2 and 1.3, and they are easy to write back the old way by habit:

- `String.find` and `rfind` return `Optional[Int]` in 1.3. The old test
  `text.find(x) == -1` still compiles, with no warning, and is always false.
  Write `x in text` or `x not in text`, and `text.find(x).or_else(-1)` for an
  index. The `find` methods of this project, such as `JsonDocument.find`,
  still return an `Int`.
- `union`, `enum` and `guard` are keywords in 1.3. Rename a variable. Put a
  method that keeps an upstream name in backticks: `` tables.`union`(a, b) ``.
  When a new version adds a keyword, add it to `_MOJO_KEYWORDS` in
  `gql_codegen/strings.mojo` too, because the generated code is Mojo.
- A pointer, span or reference into a `List` has the origin of its elements in
  1.3: write `origin_of(self.data[0])`, not `origin_of(self.data)`. A call that
  can change the list ends the pointer's life, so get the pointer again after
  the call.
- A `Pointer` made from address 0 aborts the program at run time in 1.3. Use
  `Pointer[T, origin].unsafe_dangling()` for a placeholder, and check an
  address that C code gives.
- `text = "[" + text` is a compile error in 1.3, because the result and the
  right operand are the same variable. Use a temporary variable.
- In `__init__`, give every field a value before the first nested loop. Mojo
  1.3.0 has a compiler bug: when a nested loop uses a field of `self`, a field
  that is first set after the loop is destroyed before it has a value. The
  code compiles with no warning, and the program corrupts its memory.
- `StringSlice` is `StringSpan`, `Int.MAX` is `Int.max`, and
  `Layout[T](count=n)` is `Layout[T](length=n)` in 1.3.
- `FileHandle.close` consumes the file in 1.3: write `file^.close()`.
- `FileHandle.handle` is gone in 1.3, and no public name replaces it. The
  registry locks use `file._get_raw_fd()._raw()`.
- `TestSuite` prints `pass`, `fail` and `skip` in lower case in 1.3.
  `tools/run_suite.mojo` reads that output.
- `TaskGroup` is `from std.runtime._asyncrt import TaskGroup`. The public
  `std.runtime` keeps only `parallelism_level` and `initialize_runtime`, and
  nothing public in `std` runs work on a thread pool. No package uses it now.
- The project reaches past a leading underscore in `std` in three places only:
  the registry locks, `_DLCallable` in `gql_tls/openssl.mojo`, and `_Global`
  in `gql_kqueue/system.mojo`.
- A C function with variable arguments, such as `fcntl`, needs
  `external_call[..., num_fixed_args=2]`. Without it the call compiles, and
  macOS on Apple Silicon passes a random value.
- `Hasher` is `from std.hash import Hasher`. In 1.1 it was in `std.hashlib`.
- A transfer sigil (`^`) on a value passed to a borrowed (`imm`) argument is a
  warning in 1.3, so it fails `make lint` and `make test`. That includes
  `String(unsafe_from_utf8=bytes)`.
- A module beside the file being compiled is found before any `-I` path.
  That is why `make coverage` runs the suites from inside `coverage/build/`,
  beside the instrumented copies.
- `mojo package` is deprecated. `mojo precompile <dir> -o <name>.mojoc`
  builds a package, and the output must end in `.mojoc`. A precompiled
  package loads only in the compiler version that built it.

The `mojo-syntax` skill describes the current syntax. Install it with
`npx skills install`, which restores the revision in `skills-lock.json`.
Where the skill and the pinned compiler disagree, the compiler is right.
