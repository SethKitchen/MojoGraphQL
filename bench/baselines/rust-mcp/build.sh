#!/bin/sh
# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#
# Copy the sources of the pinned apollo-mcp-server crate from the cargo
# registry into upstream/, make `Operation` and `RawOperation` public for the
# in-process benchmark, and build the release server and the `tool`
# benchmark. The patch changes two `pub(crate) use` lines to `pub use`, and
# nothing else. Cargo checks the crate against the checksum of the registry
# index, and the crate brings its own Cargo.lock.
set -e
VERSION=2.4.0
CRATE=apollo-mcp-server-$VERSION
if [ ! -f "upstream/$CRATE/Cargo.toml" ]; then
  rm -rf upstream
  mkdir -p upstream/fetch/src
  : > upstream/fetch/src/lib.rs
  cat > upstream/fetch/Cargo.toml <<EOF
[package]
name = "fetch"
version = "0.0.0"
edition = "2024"
[workspace]
[dependencies]
apollo-mcp-server = "=$VERSION"
EOF
  (cd upstream/fetch && cargo fetch --quiet)
  SOURCE=
  for candidate in "${CARGO_HOME:-$HOME/.cargo}"/registry/src/*/"$CRATE"; do
    if [ -f "$candidate/Cargo.lock" ]; then SOURCE=$candidate; fi
  done
  if [ -z "$SOURCE" ]; then
    echo "$CRATE is not in the cargo registry" >&2
    exit 1
  fi
  cp -R "$SOURCE" "upstream/$CRATE"
fi
FILE=upstream/$CRATE/src/operations.rs
sed -i.orig 's/^pub(crate) use operation::{Operation, client_operation_defs, operation_name};/pub use operation::Operation;\
pub(crate) use operation::{client_operation_defs, operation_name};/; s/^pub(crate) use raw_operation::RawOperation;/pub use raw_operation::RawOperation;/' "$FILE"
grep -q '^pub use operation::Operation;' "$FILE"
grep -q '^pub use raw_operation::RawOperation;' "$FILE"
export CARGO_TARGET_DIR="$PWD/target"
(cd "upstream/$CRATE" && cargo build --release --locked --quiet --bin apollo-mcp-server)
cargo build --release --locked --quiet
