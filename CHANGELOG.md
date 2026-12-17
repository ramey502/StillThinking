# Changelog

## 0.11.0 · StillThinking identifiers

- Move the existing encrypted journal and preserve device grants, source selections and Codex conversation continuity. The app, Keychain service, bridge and Edge host now use StillThinking identifiers.
- Migrate records, profile keys and queued messages in the same Edge profile and extension ID. Keep the old extension installed during the upgrade.
- Write new encrypted backups as `.stillthinking` and continue reading `.zd` archives. See the [upgrade guide](docs/本机试用.md).

## 0.10.1 · StillThinking

- Use StillThinking across the app, connectors, packages and documentation. Existing journal keys, conversation tags and browser storage remain compatible. Update external connector paths after installing the renamed app.

## 0.10.0 · Local preview

- Link the weekly summary to dated daily evidence for stated choices, changes, delegation and reported checks. Keep older supporting quotes out of the current period's message totals.
- Use 回顾 consistently throughout the interface. Retain local four-week trends, the collapsible sidebar and the optional counts-only model request.

## 0.9.1 · Local preview

- Surface the user's stated reasons, prerequisites and acceptance criteria in the daily and local Codex reviews. Keep each excerpt with its original message and avoid assigning earlier reasons to brief confirmations.

## 0.9.0 · Local preview

- Compare explicit positions within one Codex conversation. Separate changes of mind from adjustments in scope, questions and reaffirmations.
- Redesign the daily review around dated, expandable messages. Attribute a change to the later statement, with earlier evidence shown in context. No additional data is sent to a model.

## 0.8.1 · Local preview

- Open a local conversation review without a model or API key. Separate requests for checks, planned checks and descriptions of completed checks. Show the original messages alongside the observation.
- Add aggregate Codex grouping diagnostics without disclosing session identifiers. Cancel pending model requests when closing the conversation view.

## 0.8.0 · Local preview

- Group new Codex submissions within each local library using a keyed session tag. Existing entries remain available without inferred grouping.
- Preview a conversation, select user messages and check the evidence behind model observations. The default is on-device analysis where available. Sending original text to Qwen requires a separate confirmation. The weekly counts action stays separate.

## 0.7.3 · Local preview

- Verify the latest message from a source on demand. Distinguish an automatic delivery this session from historical records. The matching Edge connector marks automatic deliveries.
- Compare four calendar weeks locally, with links to each week and a separate state for weeks without data. Optional Qwen requests still cover two weeks.

## 0.7.2 · Local preview

- Use the English product name and reserve 原话簿 for the searchable archive. Keep the same app identifier and data paths.
- Show when a request gives AI a task or a choice alongside the user's own view or constraint. Count each message once in the six aggregate categories.
- Show the latest message time by submission tool and authorized website, ignoring recognized setup checks.

## 0.7.1 · Local preview

- Restore the collapsible sidebar and direct access to capture sources and searchable records.
- Show a local daily and weekly review of submitted words with examples. Exclude legacy manual notes and recognized setup checks from review counts.

## 0.7.0 · Local preview

- Update the localized display name. Existing application paths, encryption keys and browser grants are preserved.
- Add independent opt-in WorkBuddy and DeepSeek Harness connectors and local connection diagnostics. Live client validation is pending.
- Recognize DeepSeek's chat editor and outgoing bubbles, and explain how to recover when Edge has yet to activate native messaging.

## 0.6.1 · 2026-12-12

- Use the app name directly, mark browser entries as web and show only sources present in the current review period.
- Collapse optional Edge setup and show only authorized sites. Stored identifiers and permissions are unchanged.
- Require a new matching user message after a send gesture. Skip ambiguous submissions, manual draft edits and expired matches.

## 0.6.0 · 2026-12-12

First downloadable Apple silicon preview. The app uses an ad hoc signature and has not been notarized.

- Switch between day and week on one page. Search the original text and reasons in the same place.
- Start with one message and a question. Open statistics and source filters when needed.
- Manage capture and backups from Settings. Existing local storage and connector identities are unchanged.
- Optionally preview and send two weeks of counts to Qwen with your own key. Local review remains the default.

## 0.5.0 · 2026-12-12

First public source preview.

- Write a decision and its reason without enabling a connector.
- Revisit brief acknowledgments and mark decisions in your own words.
- Review daily entries and Monday-to-Sunday reports using the local calendar.
- Preserve original text when editing a reflection. Include reflections in encrypted backups.
- Keep Edge, Codex and experimental native capture optional. Keep legacy storage identifiers for existing installations.
