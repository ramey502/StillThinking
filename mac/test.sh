#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/.build/rust"}
cargo test --release --locked --manifest-path core/Cargo.toml
sh mac/desktop.sh --local
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
sh mac/test-review.sh
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" mac/Desktop/Model.swift mac/Desktop/Reflection.swift mac/Desktop/Native.swift tests/DesktopFixture.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" -framework Security -framework CoreFoundation -o .build/fixture
node tests/edge-smoke.mjs
TEST_GRANTS=1 node tests/edge-smoke.mjs
