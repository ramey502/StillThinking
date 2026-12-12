# OwnReason · 主见

**A private decision journal for people who work with AI.**

[简体中文](README.zh-CN.md) · [Privacy](PRIVACY.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

When you type “go ahead”, what made the proposal good enough? You might have checked the numbers, delegated a routine task, or accepted a claim you meant to verify. The words are identical. Only you can supply the reason.

OwnReason lets you keep the original words, add the reason, and revisit decisions that still need evidence. It runs locally on macOS. No account, model API key, or browser extension is required to keep a journal.

## Try it in one minute

1. In **每日回顾** (daily review), choose **记下一个决定** and write a decision. For example, “Release to ten customers first.”
2. Add a reason. “The export is irreversible. I want to see a successful restore before a wider launch.”
3. Mark it **还想再看** (revisit). At the end of the week, open **每周报告** and click a day to return to the original entry.

Short acknowledgments are suggestions to revisit. They never become automatic judgments. Reports count your own labels and reasons. They do not measure intelligence, attention, addiction, or thought.

## What works today

| Path | Scope |
| --- | --- |
| Standalone Mac app | Manual decisions, daily and weekly reviews, search, deletion and encrypted backup. UI currently in Simplified Chinese. |
| Optional Edge connector | Selected chat pages on ChatGPT, Claude, DeepSeek, Doubao, Zhipu Qingyan, Kimi, Qianwen, Tencent Yuanbao and Z.ai. Page changes can break capture. |
| Codex | Optional, reviewed `UserPromptSubmit` hook for your text. No assistant replies. |
| Native Mac clients | Experimental. Requires explicit selection and Accessibility access. Only supported message layouts can be recognized. |
| Windows | Shared Rust core under development. No Windows desktop build yet. |

**First public preview · 0.5.0.** The Mac app is built locally with an ad hoc signature. No notarized installer is offered. A connector recognizes an apparent submission in the UI, which cannot guarantee the provider received it. Always check important entries.

## Build on macOS

Tested on Apple silicon. The deployment target is macOS 13+. Install Xcode Command Line Tools and stable Rust with Cargo. Node.js 20+ is needed for the optional unpacked Edge build and JavaScript tests.

```sh
sh mac/desktop.sh
open dist/OwnReason.app
```

The app runs without Node.js or a separate server. Start with a manual decision. To also try Edge, use `npm run mac:local` and follow the [Mac setup guide](docs/本机试用.md). Use the matching build from `dist/本机试用/`. Run only one copy at a time.

## How it works

- `mac/Desktop/` contains the SwiftUI journal, source controls, native reader and calendar reports.
- `core/` contains the Rust service, SQLCipher storage, authorization checks, signed challenges and backup handling.
- `extension/` contains the Manifest V3 connector. Browser permissions are optional and site-specific.
- `tests/` contains synthetic browser fixtures and native smoke tests. See [testing](CONTRIBUTING.md).

Your journal and reasons stay in the local encrypted database. Browser-only history has a different protection boundary. Read [how data moves and how to delete it](PRIVACY.md) before enabling capture.

## Project principles

Keep the reasons editable and the source words intact. Make each integration optional. Respect deliberate delegation. Show missing evidence instead of inventing a conclusion. Never turn a private journal into employee surveillance.

[MIT license](LICENSE) · [Third-party software](THIRD_PARTY.md)
