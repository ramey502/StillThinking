#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/.build/rust}"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
mkdir -p .build
xcrun swiftc -D SIDEBAR_TEST -parse-as-library -target "$(uname -m)-apple-macos13.0" \
  mac/Desktop/*.swift tests/SidebarFixture.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" \
  -framework Security -framework CoreFoundation -o .build/sidebar-test
.build/sidebar-test
