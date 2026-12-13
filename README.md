# OwnReason 原话簿

**When you tell an AI to go ahead, what have you agreed to?**

[Download for Mac · 0.6.1 preview](https://github.com/ramey502/ownreason/releases/download/v0.6.1/OwnReason-0.6.1-macOS-arm64.zip) · [中文介绍](README.zh-CN.md) · [安装与接入](docs/本机试用.md)

OwnReason is a local decision journal for people who work with AI. It brings one message back at the end of the day or week and gives you space to explain your choice.

The app has a **Simplified Chinese interface** and targets Apple silicon Macs running macOS 13 or later. The ZIP includes the Mac app, an optional Edge connector and a setup guide. This preview is ad hoc signed and **has not been notarized by Apple**. macOS may block it. See the [release and SHA-256 checksum](https://github.com/ramey502/ownreason/releases/tag/v0.6.1) or build from source below.

## Why we built it

At first we asked AI to write code, sort notes and compare options. Then it started suggesting which problem to solve, which tradeoffs to accept and how to decide when the work was finished. A whole afternoon could pass in a series of “looks good” and “keep going.”

The uncomfortable part came later. We could point to everything we had shipped, yet sometimes struggled to explain why we had chosen one approach over another. If a tool sets the goal, makes the tradeoffs and defines success, what judgment do we still bring to the work? How easily could someone else take our place?

A two-word reply can follow half an hour of careful checking. The message alone leaves that work invisible. OwnReason keeps the words you sent and lets you supply the missing reason.

## One message to revisit

![Weekly view showing three short replies among five messages to Codex, using fictional entries](docs/week.png)

In this fictional week, three of five messages to Codex were short replies. The app brings back “Okay, keep going.” Two possible notes explain why the count alone tells us so little.

> I checked ten refunds against the ledger. The amounts and dates matched.

> I never checked what happens when a refund fails. Tomorrow I'll retry one failed order.

The first note explains a deliberate delegation. Mark the second **还想再看** to bring it back first when you revisit that week.

## Start with one decision

Open **记下一个决定** and write down a choice. Add a reason if you have one. Switch between **日** and **周** for the daily and weekly views. Expand the records to search, filter by source, edit a reflection or delete a record.

The journal works offline without an account or extension. In **设置**, enable only the sources you want.

| Source | How it works |
| --- | --- |
| Edge | The optional connector looks for new matching user messages after a send gesture on selected ChatGPT, Claude, DeepSeek, Doubao, Zhipu Qingyan, Kimi, Qianwen, Tencent Yuanbao and Z.ai pages. |
| Codex | A UserPromptSubmit hook receives the text you submit. Review the generated configuration before enabling it. |
| WorkBuddy | Source build 0.7.0. An optional [submission hook](https://cloud.tencent.com/developer/article/2713175) forwards the submitted prompt. |
| DeepSeek Harness | Source build 0.7.0. The local plugin listens for [claimed messages](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/core.md) and requires explicit user attribution. |
| Native Mac clients | Experimental. Requires selecting an app and granting Accessibility permission. Only recognizable outgoing messages qualify. |

The two new connectors have been tested with simulated events. Live desktop compatibility is still unverified. The 0.6.1 download predates them.

Leave web capture collapsed if you only use apps. Ordinary Edge tabs require the connector. Clearing the editor alone does not save a message. Missing author markers or changing page layouts can cause missed entries. A visible submission cannot prove delivery. Check important entries against the original. [Setup guide in Chinese](docs/本机试用.md)

## Where AI fits

Local rules look for brief replies, questions, task requests and statements of opinion. They leave unfamiliar wording unclassified. A personal mark to revisit something takes priority. There is no score for intelligence, effort or dependence.

For a second perspective, open **请千问复盘…** in the weekly view. You can inspect the counts for the selected and previous weeks before choosing whether to send them. Qwen is asked for one observation and one question. The request excludes your words, reasons, source names, dates and identifiers.

This optional feature uses your own Alibaba Cloud Model Studio Beijing API key and may incur charges. The app saves neither the key nor the answer. Request construction and simulated replies have been tested. A live paid request has not been verified. [Privacy and deletion](PRIVACY.md)

## Build on macOS

Install Xcode Command Line Tools and stable Rust. From the repository root, run

```sh
sh mac/desktop.sh
open dist/OwnReason.app
```

For the paired Edge build, install Node.js 20+ and run `npm run mac:local`. Use the matching app and connector from `dist/本机试用/`. Run one copy at a time. Windows builds are not yet available.

The SwiftUI app lives in `mac/Desktop/`. The Rust core in `core/` manages SQLCipher storage, local permissions and backups. The browser connector lives in `extension/`.

## Contribute

We welcome examples where a short reply carried a great deal of thought. Use fictional examples and keep private conversations, backups and credentials out of issues.

[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [MIT license](LICENSE) · [Third-party notices](THIRD_PARTY.md)
