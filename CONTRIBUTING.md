# Contributing to StillThinking

Start with a concrete decision someone wants to revisit. Explain what the app will retain and what it should ignore. Please open an issue before adding a new permission, a network service, or a new data source.

## Local checks

Use a Mac with Xcode Command Line Tools, stable Rust and Node 20+. No npm install is needed.

```sh
npm test
cargo fmt --manifest-path core/Cargo.toml --check
cargo test --manifest-path core/Cargo.toml --locked --release
npm run mac:local
sh mac/test-review.sh
```

Run `npm run mac:test-sidebar` in an unlocked Mac session after building. It clicks the native toolbar button in a separate window and checks that the sidebar collapses and reopens. The test model skips Keychain, storage and capture.

For full integration testing, install Microsoft Edge in /Applications. Run `npm run mac:test`, then `npm run mac:test-window`. The browser test uses a temporary profile, synthetic pages, temporary keys and a disposable journal. A test wrapper drops a receipt after commit to check retry behavior. The native fixture briefly opens its own AppKit window. These checks cannot certify a third-party client's current layout.

To reproduce the no-extension comparison, run `node tests/edge-accessibility.mjs` with Edge installed. It uses a fresh profile, no extensions and synthetic HTML on a blank page. DOM-only author attributes can produce identical accessible roles, names and values for a user message and a reply. Explicit accessibility labels distinguish the positive control. This test does not inspect a signed-in profile or establish which labels a particular production site exposes.

## Pull requests

- Use synthetic text and redact screenshots. Never include personal conversations, local paths, recovery keys, cookies or AI account information.
- Keep changes focused and describe the behavior you verified. Include negative tests for unapproved sources, draft text and pauses when relevant.
- Add fixtures for changes to selectors. A new site must use exact origins and opt-in permissions. Document how users turn it off.
- Keep the original message distinct from the user's reflection. Short replies, response times and activity counts cannot establish a person's state of mind.
- Preserve compatibility with existing local journals and backups or provide a tested migration.

Contributions are accepted under the project's MIT license. Please be constructive, respect different workflows and discuss design choices using evidence.

See [Mac distribution](docs/mac-release.md) for Developer ID signing, notarization and verification of the GitHub release assets.
