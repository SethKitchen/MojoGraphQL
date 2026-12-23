# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#
# Copy the sources of the pinned h3 crate from the cargo registry into
# upstream/, then build the baselines. Cargo.lock holds the checksum of the
# crate, and cargo checks it at the download.
set -e
VERSION=0.0.9
cargo fetch --locked --quiet
SOURCE=
for candidate in "${CARGO_HOME:-$HOME/.cargo}"/registry/src/*/h3-$VERSION; do
  if [ -d "$candidate/src/qpack" ]; then SOURCE=$candidate; fi
done
if [ -z "$SOURCE" ]; then
  echo "h3 $VERSION is not in the cargo registry" >&2
  exit 1
fi
rm -rf upstream
mkdir -p upstream
cp -R "$SOURCE" upstream/h3
cargo build --release --locked --quiet
