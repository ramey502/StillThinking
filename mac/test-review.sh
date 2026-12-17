#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/.build/rust"}
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" mac/Desktop/Model.swift mac/Desktop/Migration.swift mac/Desktop/Reflection.swift mac/Desktop/Analysis.swift mac/Desktop/Conversation.swift mac/Desktop/LocalReview.swift mac/Desktop/Decisions.swift mac/Desktop/DecisionBasis.swift mac/Desktop/ReviewDigest.swift mac/Desktop/Native.swift tests/ReviewTests.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" -framework Security -framework CoreFoundation -o .build/review-tests
.build/review-tests
