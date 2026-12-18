# StillThinking

**When you tell an AI to go ahead, what have you agreed to?**

[Download Mac preview 0.11.0](https://github.com/ramey502/StillThinking/releases/download/v0.11.0-preview.1/StillThinking-0.11.0-macOS-arm64.zip) · [Install the Edge extension](https://microsoftedge.microsoft.com/addons/detail/cdeeigkfegjiipbcgdccgemcfbhbejop) · [SHA256SUMS](https://github.com/ramey502/StillThinking/releases/download/v0.11.0-preview.1/SHA256SUMS) · [Release notes](https://github.com/ramey502/StillThinking/releases/tag/v0.11.0-preview.1) · [中文介绍](README.zh-CN.md) · [安装与接入](docs/本机试用.md)

StillThinking automatically reviews the messages you send to AI tools you select. It highlights where you expressed a view, set a condition or left a decision to AI.

**Apple silicon · macOS 13 or later · Simplified Chinese interface.** This preview is ad hoc signed and **has not been notarized by Apple**. macOS may block it. See [Apple’s guidance on opening apps](https://support.apple.com/en-us/102445).

1. Save the ZIP and SHA256SUMS in the same folder. Run `shasum -a 256 -c SHA256SUMS` there and check that the ZIP reports `OK`.
2. Back up your journal and quit any existing copy before upgrading. Unzip the archive, move `StillThinking.app` from `本机试用` into Applications and open it there.
3. Choose **收录来源** in the sidebar and follow the setup steps for your tools. For web capture, install either the store extension or the bundled copy, then follow the [pairing guide](docs/本机试用.md#edge-网页). Codex uses a separate submission hook.

## Why we built it

At first we asked AI to write code, sort notes and compare options. Then it started suggesting which problem to solve, which tradeoffs to accept and how to decide when the work was finished. A whole afternoon could pass in a series of “looks good” and “keep going.”

The uncomfortable part came later. We could point to everything we had shipped, yet sometimes struggled to explain why we had chosen one approach over another. If a tool sets the goal, makes the tradeoffs and defines success, what judgment do we still bring to the work? How easily could someone else take our place?

A two-word reply can follow half an hour of careful checking. The message alone leaves that work invisible. StillThinking keeps the words you sent so you can see where you named a constraint, checked a result or left a choice open.

## Which decisions changed?

![Daily view comparing two fictional choices of export format](docs/day.png)

In 0.9.0 the daily review compares earlier and later statements within a single Codex conversation. It distinguishes explicit changes from a narrower scope, an open question or a reaffirmed choice. The example shows a switch from PDF to Excel and the user's reason. The local rules cover selected Chinese phrasing and can miss implicit changes. Expand the original messages to verify an interpretation.

In 0.9.1, the daily and local Codex reviews quote reasons, prerequisites and acceptance criteria from individual Chinese messages. A later “OK” does not inherit an earlier reason. Stated requirements do not establish that checks passed.

## Who made the call?

![Weekly review with fictional decisions about an export format and a spending limit](docs/week.png)

In 0.10.0, the week lists days with submissions. Here, the user set a budget, left a choice to AI, switched from PDF to Excel and reported checking two refunds. Open an item to see that day's evidence. Choose **看这一周** to return. Only a linked Codex conversation can supply earlier context for a change, which counts on the date of the later message. A reported check does not establish that the result passed.

Expand **四周变化** to compare proportions over four weeks. Weeks without records have no percentage. Select a date range to revisit that week.

## Choose your sources once

In the collapsible sidebar, open **收录来源** and connect the tools you want. **每日回顾** and **每周回顾** update automatically on your Mac. Use **原话簿** to search, filter, annotate or delete entries. In 0.7.3, **核对原话** in the source list opens the latest message on demand. An automatic receipt means a new message was saved during this run. Screenshots use the 0.10.1 source build.

| Source | How it works |
| --- | --- |
| Edge | The optional connector looks for new matching user messages after a send gesture on selected ChatGPT, Claude, DeepSeek, Doubao, Zhipu Qingyan, Kimi, Qianwen, Tencent Yuanbao and Z.ai pages. |
| Codex | A UserPromptSubmit hook receives the text you submit. Review the generated configuration before enabling it. |
| WorkBuddy | Since 0.7.0. An optional [submission hook](https://cloud.tencent.com/developer/article/2713175) forwards the submitted prompt. |
| DeepSeek Harness | Since 0.7.0. The local plugin listens for [claimed messages](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/subsystems/core.md) and requires explicit user attribution. |
| Native Mac clients | Experimental. Requires selecting an app and granting Accessibility permission. Only recognizable outgoing messages qualify. |

WorkBuddy and DeepSeek Harness have been tested with simulated events. Live compatibility with these clients is still unverified.

Leave web capture collapsed if you only use apps. Ordinary Edge tabs require the connector. Clearing the editor alone does not save a message. Missing author markers or changing page layouts can cause missed entries. A visible submission cannot prove delivery. Check important entries against the original. [Setup guide in Chinese](docs/本机试用.md)

## Where AI fits

Local wording rules identify brief confirmations, questions, task requests, delegated choices, opinions and checks. Unfamiliar wording stays unclassified. There is no score for intelligence, effort or dependence.

From 0.8.0, **回顾 Codex 对话…** groups new Codex messages by a local pseudonymous session tag. Review up to twelve of your messages from one conversation, deselect sensitive ones, then ask the on-device model where available. From 0.8.1, an offline review opens automatically. It distinguishes requests, plans and self-reported checks, with expandable references to the original submissions. Only an explicit switch to Qwen and a separate confirmation send the selected original text to the cloud. Each observation links back to local messages. Older ungrouped messages remain in the archive.

![Offline review of a fictional conversation about checking refund amounts](docs/conversation.png)

For a counts-only review, open **千问看统计…** in the weekly view. You can inspect the counts for the selected and previous weeks before choosing whether to send them. Qwen is asked for one observation and one question. The request excludes your words, reasons, source names, dates and identifiers.

This optional feature uses your own Alibaba Cloud Model Studio Beijing API key and may incur charges. The app saves neither the key nor the answer. Request construction and simulated replies have been tested. A live paid request has not been verified. [Privacy and deletion](PRIVACY.md)

## Build on macOS

Install Xcode Command Line Tools and stable Rust. From the repository root, run

```sh
sh mac/desktop.sh
open dist/StillThinking.app
```

For the paired Edge build, install Node.js 20+ and run `npm run mac:local`. Use the matching app and connector from `dist/本机试用/`. Run one copy at a time. Windows builds are not yet available.

The SwiftUI app lives in `mac/Desktop/`. The Rust core in `core/` manages SQLCipher storage, local permissions and backups. The browser connector lives in `extension/`.

## Contribute

We welcome examples where a short reply carried a great deal of thought. Use fictional examples and keep private conversations, backups and credentials out of issues.

[Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [MIT license](LICENSE) · [Third-party notices](THIRD_PARTY.md)
