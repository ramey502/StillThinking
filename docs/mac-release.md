# Distributing StillThinking for macOS

Use a clean checkout of the commit intended for the release. The current release targets Apple silicon. Run on an Apple silicon Mac with Xcode, Rust and Node 20 or newer. The distribution build contains the app and its helper. It accepts only the production Edge Add-ons ID. Keep the unpacked extension and the ad hoc preview packages out of the release.

## Prepare and check

Run the [local tests](../CONTRIBUTING.md) before distributing. Preparation needs no Apple account. It puts an ad hoc test build in a unique staging directory under `.build`, verifies the hardened runtime and exercises the bridge without touching the user's journal. It prints the directory to standard output.

```sh
stage=$(sh mac/release.sh prepare)
printf '%s\n' "$stage"
```

## Sign and submit

Select the paid Apple Developer Program team in Xcode. You need a valid [Developer ID Application identity](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) and its private key in the local keychain. For multiple teams, set `STILLTHINKING_TEAM_ID` to the desired team ID. The signing step refuses an ambiguous selection.

Configure a local notarytool profile once, using Apple's interactive prompts. Keep credentials out of the repository, terminal command history and support messages. An existing profile can be chosen with `STILLTHINKING_NOTARY_PROFILE`.

```sh
xcrun notarytool store-credentials StillThinking
```

Sign the bridge before the enclosing app. The submit step uploads a signed ZIP to Apple. It records the submission ID so an interrupted wait can resume without another upload.

```sh
sh mac/release.sh sign "$stage"
sh mac/release.sh submit "$stage"
sh mac/release.sh finish "$stage"
sh mac/release.sh verify "$stage"
```

If waiting times out, rerun `finish` with the same stage. For an invalid submission, review the Apple diagnostics privately before making a new build.

```sh
id=$(plutil -extract id raw "$stage/submission.json")
xcrun notarytool log "$id" --keychain-profile "${STILLTHINKING_NOTARY_PROFILE:-StillThinking}"
```

## GitHub release

After Apple accepts the submission, the script staples the ticket to the app and repackages it. It verifies the extracted app's signatures, stapled ticket and Gatekeeper assessment. Publish only the verified ZIP and SHA256SUMS from `$stage/output` at the matching version tag. The intermediate submit.zip has no stapled ticket. Never upload the whole staging directory.

Confirm both assets download and match their checksums, then update both README download links. Check the current [Edge listing](https://microsoftedge.microsoft.com/addons/detail/cdeeigkfegjiipbcgdccgemcfbhbejop) before announcing browser connectivity. An older store version may not support the new host.
