#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/.build/rust"}
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$PWD/.build/module-cache}"
app="$PWD/dist/StillThinking.app"
unset STILLTHINKING_DEV_ORIGIN
flag=""
if [ "${1:-}" = "--distribution" ]; then
  app="${2:?Missing staging directory}/StillThinking.app"
  test ! -e "$app" || { echo "Distribution staging directory already contains an app" >&2; exit 1; }
elif [ "${1:-}" = "--local" ]; then
  export STILLTHINKING_DEV_ORIGIN="chrome-extension://gnghbpajnlhbhfpimkpnlmcldnkinlhc/"
  node mac/local-edge.mjs
  cp docs/本机试用.md "dist/本机试用/使用说明.md"
  flag="-DLOCAL_EDGE"
  app="$PWD/dist/本机试用/StillThinking.app"
fi
bin="$app/Contents/MacOS"
mkdir -p "$bin" "$app/Contents/Resources" "$CLANG_MODULE_CACHE_PATH"
cargo build --release --features mac-host --manifest-path core/Cargo.toml --locked
if [ -n "$flag" ] || [ "${1:-}" = "--distribution" ]; then
  node mac/notices.mjs "$app/Contents/Resources/Dependencies.txt"
fi
cp mac/Desktop/Info.plist "$app/Contents/"
cp connectors/deepseek-harness.mjs "$app/Contents/Resources/"
cp LICENSE THIRD_PARTY.md "$app/Contents/Resources/"
cp "$CARGO_TARGET_DIR/release/bridge" "$bin/"
xcrun swiftc $flag -O -parse-as-library -target "$(uname -m)-apple-macos13.0" mac/Desktop/*.swift "$CARGO_TARGET_DIR/release/libstillthinking.a" -framework Security -framework CoreFoundation -o "$bin/StillThinking"
icons="$PWD/.build/AppIcon.iconset"
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" artwork/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" artwork/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
# Remove local archive paths from linker debug symbols before final signing.
xcrun strip -S -x "$bin/StillThinking" "$bin/bridge"
if [ "${1:-}" = "--distribution" ]; then
  # Exercise hardened runtime before acquiring a release identity. No preview ZIP.
  codesign --force --sign - --options runtime --identifier com.stillthinking.bridge "$bin/bridge"
  codesign --force --sign - --options runtime "$app"
  codesign --verify --deep --strict "$app"
  exit 0
fi
codesign --force --sign - --identifier com.stillthinking.bridge "$bin/bridge"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [ -n "$flag" ]; then
  ditto -c -k --norsrc --noextattr --keepParent "dist/本机试用" "dist/StillThinking-0.11.0-macOS-$(uname -m).zip"
else
  ditto -c -k --keepParent "$app" "dist/StillThinking-Mac-0.11.0.zip"
fi
(cd extension && zip -q -FS -r ../dist/StillThinking-edge-0.11.0.zip . -x '*.DS_Store' '_metadata/*')
printf '%s\n' "$app"
