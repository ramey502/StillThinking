#!/bin/sh
# Run after mac/test.sh. Use a separate program so the test reads only its own window.
set -eu
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/.build/rust"}
mkdir -p .build
cat mac/Desktop/Native.swift tests/MacWindowFixture.swift > .build/NativeWindowTest.swift
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
xcrun swiftc -parse-as-library -target "$(uname -m)"-apple-macos13.0 mac/Desktop/Model.swift mac/Desktop/Migration.swift mac/Desktop/Reflection.swift .build/NativeWindowTest.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" -framework Security -framework CoreFoundation -o .build/window-test && .build/window-test
