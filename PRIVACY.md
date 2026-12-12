# Privacy and data flow

OwnReason is a personal journal. Use it for your own work on a device you control. The project runs no collection server and has no advertising, analytics SDK or model API. Your AI providers continue to handle anything you send them under their own terms.

| Input | What is retained | User control |
| --- | --- | --- |
| Manual journal | Decision, time, optional personal label and reason | Create, review or delete. Manual writing still works while automatic capture is paused. |
| Browser only | Submitted text, source, timestamp, event and session identifiers in the current browser profile | Enable one site at a time, pause or remove permission. Browser history has no extra app-level encryption. |
| Paired browser | A signed native message to the same Mac. Pending items are encrypted using a key in the browser profile. | Approve selected origins on the Mac, disable one site, disconnect or revoke the profile. Existing browser history requires explicit import. |
| Native application | A selected foreground application's input length and newly marked outgoing UI messages are examined. Only confirmed text is submitted to storage. | Choose an application by bundle and path, grant macOS Accessibility access, then disable the application or revoke access at any time. |
| Codex | The hook receives the submission event. The journal stores user text, time, source and a deduplication ID. | Review the hook in Codex, toggle the source in the app and remove the hook to stop invoking the helper. |

The Mac database uses SQLCipher and a random key in Keychain. To keep earlier installations readable, the storage directory remains `~/Library/Application Support/Zhiduo`, with the historical bundle and keychain identifiers. The local service uses a user-private Unix socket. It opens no management web port. Device compromise or a malicious process running as the same user can still expose sensitive material.

In a paired profile, unconfirmed items are limited to 500. Acknowledged items are removed. Entries older than seven days expire when the extension next runs cleanup. A disconnected service can cause missed submissions. Local captures can contain sensitive text you deliberately put in an AI prompt. Never rely on the app to redact secrets.

Deleting a Mac entry removes its content and reflection. A source and ID remain to prevent old retries from restoring it. Browser-only originals and exported backups are independent copies. Remove them separately. Each backup uses its own recovery key and excludes device permissions. Losing the backup key makes that backup unreadable. A backup restored into a new library can contain older deleted content.

Uninstalling the Mac app does not erase its database, preferences, native host registration or Keychain entry. See the [setup guide](docs/本机试用.md). Do not attach any of these files to a public issue.
