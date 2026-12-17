# Privacy and data flow

[浏览器扩展隐私说明（简体中文）](PRIVACY.zh-CN.md)

StillThinking is a personal journal. Use it for your own work on a device you control. The project runs no collection server and has no advertising or analytics SDK. Local review works offline. Your AI providers continue to handle anything you send them under their own terms.

| Input | What is retained | User control |
| --- | --- | --- |
| Legacy journal and notes | Previous entries and optional notes | Review, annotate or delete in the archive. Legacy journal entries are excluded from automatic summaries. |
| Browser only | Submitted text, source, timestamp, event and session identifiers in the current browser profile | Enable one site at a time, pause or remove permission. Browser history has no extra app-level encryption. |
| Paired browser | A signed native message to the same Mac. Pending items are encrypted using a key in the browser profile. | Approve selected origins on the Mac, disable one site, disconnect or revoke the profile. Existing browser history requires explicit import. |
| Native application | A selected foreground application's input length and newly marked outgoing UI messages are examined. Only confirmed text is submitted to storage. | Choose an application by bundle and path, grant macOS Accessibility access, then disable the application or revoke access at any time. |
| Codex and WorkBuddy | Each tool has its own opt-in submission hook. The journal stores user text, time, source and a deduplication ID. Codex also stores a pseudonymous conversation tag for new messages when possible. | Review the hook in the corresponding client, toggle the source in the app and remove the hook to stop invoking the helper. |
| DeepSeek Harness | A local plugin passes text from claimed inbox items with an explicit user role and user source. It skips attachment blocks, tools, ambiguous sources and relays. | Enable the separate source and load the plugin in the desktop profile. Remove its configuration to stop invoking it. |

The local bridge supports `--connection-status` for troubleshooting. It shows source switches, authorized and disabled websites, pause state, record counts, the total number of linked Codex entries, the count of Codex conversations with at least two entries and the last automatic delivery time per submission tool or website since launch, including test deliveries. The receipt linking that time to a message is held in memory only. Imports, restores and duplicate deliveries do not refresh it. The four-week comparison stays on the device. It never prints journal entries, device identifiers or keys. Disabling a source stops storage. Remove its external hook or plugin to stop the helper from being invoked.

## Codex conversations

From 0.8.0 the journal derives an HMAC-SHA256 tag from a valid Codex session ID and a separate random key in the encrypted library. It stores the tag with the user's submitted message. It does not store the raw session ID or read conversation transcripts. Older entries and submissions without a usable session ID remain ungrouped. Encrypted backups preserve tags but do not export the grouping key. After restoring into a different library, new messages will not automatically join the restored groups.

Daily and weekly reviews examine submissions locally. They compare linked Codex messages through the end of the selected day or week and may display older supporting quotes from the same conversation. Opening a day limits the comparison to that day and earlier context. No new transcript, inferred decision history or model request is saved by this comparison. The separate model preview retains its existing selection limit.

## Optional analysis

The app never runs cloud analysis in the background. The browser connector never calls a model. Opening a review does not send journal content.

- The weekly statistics action only sends counts for two weeks and a fixed instruction. It excludes original messages.
- The Codex conversation action shows up to twelve user submissions from one conversation through the selected period, including earlier days. The initial review uses local wording rules, with an optional on-device model on supported systems. There is no automatic cloud fallback. Choosing Qwen, entering an API key and explicitly confirming sends the selected **original text**, sequential numbers and a fixed analysis instruction. The app does not add conversation IDs, source labels, timestamps, annotations or assistant responses. Any information inside your own text, including quoted replies, is included. Deselect sensitive messages before sending.
- The model's observations can be wrong. The app validates evidence indices and displays the corresponding messages from the local preview. Valid references do not guarantee a correct interpretation.

Qwen requests use Alibaba Cloud Model Studio Beijing at `dashscope.aliyuncs.com` with your bearer API key and model parameters. The provider can see network metadata and link requests to your account. Its terms and rates apply. Follow your workplace rules. An ephemeral session rejects redirects. StillThinking does not save the key or model result. Cancelling cannot recall data already sent.

## Local storage

The Mac database uses SQLCipher and a random key in Keychain. Version 0.11.0 checks the old encrypted journal before moving its directory from `~/Library/Application Support/Zhiduo` to `~/Library/Application Support/StillThinking`. It verifies a copy of the same key under the new Keychain service `com.stillthinking.desktop` and retains the previous Keychain item. If both directories exist, the upgrade stops without merging them. The local service uses a user-private Unix socket. It opens no management web port. Device compromise or a malicious process running as the same user can still expose sensitive material.

Within the same extension ID and profile, the extension transfers records, non-exportable keys and pending ciphertext in a single IndexedDB upgrade transaction. It checks the stored keys before removing the previous database. Different extension IDs cannot share these records. See the [upgrade guide](docs/本机试用.md) before switching channels.

In a paired profile, unconfirmed items are limited to 500. Acknowledged items are removed. Entries older than seven days expire when the extension next runs cleanup. A disconnected service can cause missed submissions. Local captures can contain sensitive text you deliberately put in an AI prompt. Never rely on the app to redact secrets.

Deleting a Mac entry removes its content and reflection. A source and ID remain to prevent old retries from restoring it. Browser-only originals and exported backups are independent copies. Remove them separately. Each backup uses its own recovery key and excludes device permissions. Losing the backup key makes that backup unreadable. A backup restored into a new library can contain older deleted content.

Uninstalling the Mac app does not erase its database, preferences, native host registration or Keychain entry. See the [setup guide](docs/本机试用.md). Do not attach any of these files to a public issue.
