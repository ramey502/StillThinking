# Privacy and data flow

OwnReason is a personal journal. Use it for your own work on a device you control. The project runs no collection server and has no advertising or analytics SDK. Local review works offline. Your AI providers continue to handle anything you send them under their own terms.

| Input | What is retained | User control |
| --- | --- | --- |
| Legacy journal and notes | Previous entries and optional notes | Review, annotate or delete in the archive. Legacy journal entries are excluded from automatic summaries. |
| Browser only | Submitted text, source, timestamp, event and session identifiers in the current browser profile | Enable one site at a time, pause or remove permission. Browser history has no extra app-level encryption. |
| Paired browser | A signed native message to the same Mac. Pending items are encrypted using a key in the browser profile. | Approve selected origins on the Mac, disable one site, disconnect or revoke the profile. Existing browser history requires explicit import. |
| Native application | A selected foreground application's input length and newly marked outgoing UI messages are examined. Only confirmed text is submitted to storage. | Choose an application by bundle and path, grant macOS Accessibility access, then disable the application or revoke access at any time. |
| Codex and WorkBuddy | Each tool has its own opt-in submission hook. The journal stores user text, time, source and a deduplication ID. | Review the hook in the corresponding client, toggle the source in the app and remove the hook to stop invoking the helper. |
| DeepSeek Harness | A local plugin passes text from claimed inbox items with an explicit user role and user source. It skips attachment blocks, tools, ambiguous sources and relays. | Enable the separate source and load the plugin in the desktop profile. Remove its configuration to stop invoking it. |

The local bridge supports `--connection-status` for troubleshooting. It shows source switches, authorized and disabled websites, pause state, record counts and the last automatic delivery time per submission tool or website since launch, including test deliveries. The receipt linking that time to a message is held in memory only. Imports, restores and duplicate deliveries do not refresh it. The four-week comparison stays on the device. It never prints journal entries, device identifiers or keys. Disabling a source stops storage. Remove its external hook or plugin to stop the helper from being invoked.

## Optional Qwen review

Only the Mac weekly view can initiate a request. Opening the preview does not contact anyone. After explicit confirmation the app sends the previewed counts (records, six wording groups for the selected and previous weeks), a fixed instruction and model parameters to Alibaba Cloud Model Studio at `dashscope.aliyuncs.com`. The API key is sent as a bearer credential. The provider can see network metadata and link the request to your account. Its terms and rates apply. Counts can still disclose activity patterns. Do not submit if your workplace prohibits external processing.

No original messages, reasons, source names, timestamps, identifiers, or conversation links are included. The request uses an ephemeral session with redirects disabled. OwnReason does not save the key or reply. Closing the sheet clears the view. Cancelling cannot recall data already sent. There is no scheduled upload. The browser extension never calls the model.

## Local storage

The Mac database uses SQLCipher and a random key in Keychain. To keep earlier installations readable, the storage directory remains `~/Library/Application Support/Zhiduo`, with the historical bundle and keychain identifiers. The local service uses a user-private Unix socket. It opens no management web port. Device compromise or a malicious process running as the same user can still expose sensitive material.

In a paired profile, unconfirmed items are limited to 500. Acknowledged items are removed. Entries older than seven days expire when the extension next runs cleanup. A disconnected service can cause missed submissions. Local captures can contain sensitive text you deliberately put in an AI prompt. Never rely on the app to redact secrets.

Deleting a Mac entry removes its content and reflection. A source and ID remain to prevent old retries from restoring it. Browser-only originals and exported backups are independent copies. Remove them separately. Each backup uses its own recovery key and excludes device permissions. Losing the backup key makes that backup unreadable. A backup restored into a new library can contain older deleted content.

Uninstalling the Mac app does not erase its database, preferences, native host registration or Keychain entry. See the [setup guide](docs/本机试用.md). Do not attach any of these files to a public issue.
