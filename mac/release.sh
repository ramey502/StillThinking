#!/bin/sh
# Build and notarize a standalone Developer ID app. No passwords in arguments.
set -eu
cd "$(dirname "$0")/.."
export LC_ALL=C
fail() { echo "$*" >&2; exit 1; }
version=$(plutil -extract CFBundleShortVersionString raw mac/Desktop/Info.plist)
arch=$(uname -m)
action=${1:-}
case "$action" in
  prepare)
    mkdir -p .build
    stage=$(mktemp -d "$PWD/.build/release.XXXXXXXX")
    sh mac/desktop.sh --distribution "$stage" >&2
    ;;
  sign|submit|finish|verify)
    stage=$(cd "${2:?Provide the directory printed by prepare}" && pwd -P)
    ;;
  *) fail 'Usage: sh mac/release.sh prepare | sign|submit|finish|verify STAGE' ;;
esac
app="$stage/StillThinking.app"
archive="StillThinking-$version-macOS-$arch.zip"
profile=${STILLTHINKING_NOTARY_PROFILE:-StillThinking}
preflight() {
  test "$(plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist")" = com.stillthinking.desktop || fail 'Wrong bundle ID'
  test "$(plutil -extract CFBundleShortVersionString raw "$1/Contents/Info.plist")" = "$version" || fail 'Version mismatch'
  test -s "$1/Contents/Resources/Dependencies.txt" || fail 'Missing dependency notices'
  codesign --verify --strict --deep "$1"
  codesign --verify --strict -R='identifier "com.stillthinking.bridge"' "$1/Contents/MacOS/bridge"
  for binary in "$1/Contents/MacOS/bridge" "$1/Contents/MacOS/StillThinking"; do
    lipo -verify_arch "$arch" "$binary"
    codesign -dv "$binary" 2>&1 | grep -Eq '^CodeDirectory .*flags=.*[(,]runtime[,)]' || fail 'Missing hardened runtime'
    # Installation of the unpacked extension is restricted to local builds.
    if grep -aq 'gnghbpajnlhbhfpimkpnlmcldnkinlhc' "$binary"; then fail 'Development Edge origin present'; fi
  done
  grep -aq 'cdeeigkfegjiipbcgdccgemcfbhbejop' "$1/Contents/MacOS/StillThinking" || fail 'Missing production Edge origin'
  node mac/check-release-bridge.mjs "$1/Contents/MacOS/bridge"
}
verify_identity() {
  preflight "$1"
  test -f "$stage/team" || fail 'Developer ID signing has not completed'
  team=$(cat "$stage/team")
  test "${#team}" = 10 && echo "$team" | grep -Eq '^[A-Z0-9]{10}$' || fail 'Invalid team'
  for object in "$1" "$1/Contents/MacOS/bridge"; do
    codesign --verify --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$team\" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists" "$object"
    codesign -dvv "$object" 2>&1 | grep -q '^Timestamp=' || fail 'Missing secure timestamp'
  done
}
verify_archive() {
  check=$(mktemp -d "$stage/check.XXXXXXXX")
  ditto -x -k "$1" "$check"
  verify_identity "$check/StillThinking.app"
  xcrun stapler validate "$check/StillThinking.app"
  spctl --assess --type execute --verbose=2 "$check/StillThinking.app"
}
case "$action" in
  prepare)
    preflight "$app"
    printf '%s\n' "$stage"
    ;;
  sign)
    test ! -e "$stage/submission.json" || fail 'Already submitted. Use finish or prepare a new build.'
    preflight "$app"
    identities=$(security find-identity -v -p codesigning |
      awk -v team="${STILLTHINKING_TEAM_ID:-}" '/"Developer ID Application: / {
        id=substr($0,length($0)-11,10)
        if (team=="" || team==id) print $2, id
      }')
    test -n "$identities" || fail 'No valid Developer ID Application identity for this team'
    test "$(printf '%s\n' "$identities" | wc -l)" -eq 1 || fail 'Select one identity by setting STILLTHINKING_TEAM_ID or resolve duplicate certificates'
    identity=${identities%% *}
    printf '%s\n' "${identities#* }" > "$stage/team"
    codesign --force --options runtime --timestamp --sign "$identity" --identifier com.stillthinking.bridge "$app/Contents/MacOS/bridge"
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
    verify_identity "$app"
    ;;
  submit)
    verify_identity "$app"
    test ! -e "$stage/submission.json" || fail 'Already submitted. Resume with finish.'
    ditto -c -k --keepParent "$app" "$stage/submit.zip"
    xcrun notarytool submit "$stage/submit.zip" --keychain-profile "$profile" --output-format json > "$stage/response.json"
    plutil -extract id raw "$stage/response.json" >/dev/null
    mv "$stage/response.json" "$stage/submission.json"
    ;;
  finish)
    verify_identity "$app"
    id=$(plutil -extract id raw "$stage/submission.json")
    xcrun notarytool wait "$id" --keychain-profile "$profile" --output-format json --timeout 20m > "$stage/result.json"
    test "$(plutil -extract status raw "$stage/result.json")" = Accepted || fail 'Apple has not accepted this submission. Check notarytool log.'
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    mkdir -p "$stage/output"
    ditto -c -k --keepParent "$app" "$stage/$archive"
    verify_archive "$stage/$archive"
    mv "$stage/$archive" "$stage/output/"
    (cd "$stage/output" && shasum -a 256 "$archive" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
    ;;
  verify)
    (cd "$stage/output" && shasum -a 256 -c SHA256SUMS)
    verify_archive "$stage/output/$archive"
    ;;
esac
