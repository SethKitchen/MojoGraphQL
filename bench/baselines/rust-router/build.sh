#!/bin/sh
# Copyright (c) 2026 Seth Kitchen, PE
# SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
#
# Fetch the hive-router crate at the pinned version into upstream/, and build
# the query planner benchmark against it. Set CARGO_BUILD_JOBS to limit the
# build.
set -e
VERSION=0.6.2
SHA256=67c218eba18299341a029982768f7ddc5336bc8c58d1e8a2f409db8b86e8bc69
CRATES=${HIVE_ROUTER_CRATES:-https://static.crates.io/crates}
if [ "$(cat upstream/.version 2>/dev/null)" != "$VERSION" ]; then
  mkdir -p target
  curl -sSfL "$CRATES/hive-router/hive-router-$VERSION.crate" -o target/hive-router.crate
  echo "$SHA256  target/hive-router.crate" | sha256sum -c - >&2
  rm -rf upstream
  mkdir upstream
  tar -xzf target/hive-router.crate -C upstream --strip-components=1
  echo "$VERSION" > upstream/.version
fi
# The `hive-router/subscription-event` workload calls the step that upstream
# runs for each subscription event. Upstream keeps it private; this makes it
# public, and changes nothing else.
if grep -q '^async fn execute_query_plan_with_data<' upstream/src/executor/execution/plan.rs; then
  sed -i.orig 's/^async fn execute_query_plan_with_data</pub async fn execute_query_plan_with_data</' \
    upstream/src/executor/execution/plan.rs
fi
export CARGO_TARGET_DIR="$PWD/target"
[ "$(cat target/release/.version 2>/dev/null)" = "$VERSION" ] || {
  cargo build --release --quiet
  echo "$VERSION" > target/release/.version
}
