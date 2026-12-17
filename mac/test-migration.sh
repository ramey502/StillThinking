#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/.build/rust"}
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
mkdir -p .build
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" mac/Desktop/Model.swift mac/Desktop/Migration.swift mac/Desktop/Reflection.swift mac/Desktop/Native.swift tests/DesktopFixture.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" -framework Security -framework CoreFoundation -o .build/fixture
migration=$(mktemp -d /private/tmp/st-migration.XXXXXXXX)
for step in --seed --upgrade --restart; do
  .build/fixture "$migration" "$step"
done
