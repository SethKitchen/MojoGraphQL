<!--
Copyright (c) 2026 Seth Kitchen, PE
SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
-->

# How to install

Install Mojo `1.3.0` into a virtual environment in the repository, then run `make check`. The project needs no other toolchain.

## Requirements

- Linux on x86-64 or aarch64, macOS on Apple Silicon, or Windows with WSL 2.
- [uv](https://docs.astral.sh/uv/), to install Mojo.
- `git` and `make`.
- Python 3.10 or later, which `mojo format` needs. `uv` installs it when you give the version.
- OpenSSL 3, for the tests of `gql_tls` and `gql_https2`. The tests of `gql_quic`, `gql_http3` and `gql_ws_http3` need OpenSSL 3.5 or later. With an earlier OpenSSL, those tests fail, and each failure says that it needs OpenSSL 3.5 or newer. The other packages do not need OpenSSL.

The project does not need a GPU, MAX or Python code of its own. `uv` installs Mojo from the Python package index, but the project has no Python.

## Install on Linux or macOS

1. Clone the repository:

   ```bash
   git clone https://github.com/SethKitchen/MojoGraphQL.git
   cd MojoGraphQL
   ```

2. Install the pinned toolchain:

   ```bash
   uv venv --python 3.13 && uv pip install "mojo==1.3.0"
   ```

3. Check the installation:

   ```bash
   .venv/bin/mojo --version
   make check
   ```

The version must be `1.3.0` (`421b1046`). The pin is exact. Earlier Mojo versions do not compile the project, and the project does not support other versions.

## Install OpenSSL on macOS

macOS has no OpenSSL 3. You need it for the packages that use TLS or QUIC, and for their tests.

1. Install it with Homebrew:

   ```bash
   brew install openssl@3
   ```

2. If OpenSSL is in another folder, give that folder:

   ```bash
   export OPENSSL_DIR="$HOME/openssl"
   ```

The libraries must be in `$OPENSSL_DIR/lib`. The tests also run the `openssl` program, so put `$OPENSSL_DIR/bin` first on the `PATH`.

## Install on Windows

Use WSL 2. Clone the repository on the Windows drive or in the Linux file system, and run every command in WSL.

From a Windows terminal, run one command in WSL like this:

```bash
wsl -e bash -lc 'cd /mnt/d/git/MojoGraphQL && make check'
```

Use `wsl -e` and not `wsl --`. Change the path to the location of your clone.

## Run the checks

`make check` runs the format check, the package graph check, the lint, the tests and the documentation check. It must pass before you commit.

```bash
make check
make coverage
make bench-check
```

Add `PKG=<name>` to check one package and the packages that depend on it. The first run builds the tools in `tools/` into `.cache/bin/`.

## Install the agent skills

The project pins Modular skills that teach an AI agent to write Mojo. Restore them after a clone:

```bash
npx skills install
```

This step is optional. It needs Node.js.
