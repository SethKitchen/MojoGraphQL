#!/bin/sh
# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#
# Install the official release build of Apollo Rover 1.0.0 from npm, and build
# the Mojo process driver of bench/gql_seamstress/_driver.mojo, which times
# the seamstress program too. Rover is a measurement here, not a port: nothing
# of it is copied. Set ROVER_BIN to measure another build.
set -e
VERSION=1.0.0
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) PLATFORM=linux-x64 ;;
  Linux-aarch64) PLATFORM=linux-arm64 ;;
  Darwin-x86_64) PLATFORM=darwin-x64 ;;
  Darwin-arm64) PLATFORM=darwin-arm64 ;;
  *) echo "Rover has no build for this machine." >&2; exit 1 ;;
esac
if [ ! -x target/release/rover ]; then
  mkdir -p target/release
  if [ -z "$ROVER_BIN" ]; then
    npm install --silent --no-save --no-package-lock --ignore-scripts \
      --prefix target "@apollo/rover-$PLATFORM@$VERSION"
    ROVER_BIN=$(find target/node_modules/@apollo -type f -name rover | head -n 1)
  fi
  cp "$ROVER_BIN" target/release/rover
  chmod +x target/release/rover
fi
(cd ../../.. && ([ -x .cache/bin/seamstress_driver ] || (mkdir -p .cache/bin && .venv/bin/mojo build -I . -o \
  .cache/bin/seamstress_driver bench/gql_seamstress/_driver.mojo > /dev/null)))
