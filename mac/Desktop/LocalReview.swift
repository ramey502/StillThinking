import Foundation

// Only explicit wording counts. Reporting a check is not proof of a passed test.
enum CheckSignal {
    case request, plan, reported

    static func detect(in plain:String) -> Self? {
        let clauses = plain.components(separatedBy:CharacterSet(charactersIn:"，,。；;！!、\n"))
        var signal: Self?
        for clause in clauses {
            let part = clause.trimmingCharacters(in:.whitespaces)
            guard !part.isEmpty, !part.hasPrefix(">"), !part.contains("？"), !part.contains("?"),
                  !part.hasSuffix("吗"), !part.hasSuffix("了吗"),
                  !part.contains("如果"), !part.contains("假设"), !part.contains("比如"),
                  !part.contains("例如"), !part.contains("等我"),
                  !part.hasPrefix("不要"), !part.hasPrefix("不用") else { continue }
            func matches(_ pattern:String) -> Bool {
                part.range(of:pattern,options:.regularExpression) != nil
            }
            if matches(#"^(?:但|不过|刚才|刚刚|后来|然后|今天|其实)?我(?:自己|亲自)?(?:刚刚|刚才|刚|已经|已|又|也|实际|重新)?(?:核对|检查|验证|测试|实测|验收|复测|试|比对|对照|跑)(?:了|过|完)"#)
                || matches(#"^i (?:have |just |already )?(?:checked|verified|tested|retested)\b"#) {
                return .reported
            }
            if matches(#"^我(?:会|来|准备|计划|打算|稍后|想|要|再|先)(?:再|去|自己|亲自|来|先)?(?:核对|检查|验证|测试|实测|验收|复测|试一试|对照)"#) {
                signal = .plan
            } else if signal == nil && (
                matches(#"^(?:请你|你|请|帮我|麻烦你|你帮我|请帮我|务必|记得|先)(?:来|先|再|去|也|给我|帮我)?(?:核对|检查|验证|测试|复测|实测|验收|确认|跑一遍|对照)(?!了|过|完|好)"#)
                || matches(#"^(?:然后|请你|你|请|先)?用.{1,48}(?:来|去)?(?:验证一下|测试一下|核对一下|实测一下)"#)
                || matches(#"^验收标准(?:是|为|：|:)"#)
                || matches(#"^(?:please |can you )(?:check|verify|test|retest)\b"#)
            ) { signal = .request }
        }
        return signal
    }
}

// Each number is an index in the same ordered input the user can inspect.
struct LocalReview {
    let report: SemanticReport
    let verification: SemanticFinding?

    init(lines:[String]) {
        let cues = lines.map(MessageCues.init)
        let signals = cues.map { CheckSignal.detect(in:$0.line) }
        var findings = [SemanticFinding]()
        func add(_ text:String, _ indices:[Int]) {
            findings.append(SemanticFinding(observation:text,evidence:indices.map { $0+1 }))
        }
        var unknown = "这些文字没有记录你在对话之外做过的判断。"
        if let last = signals.lastIndex(where:{ $0 != nil }), let signal = signals[last] {
            let prior = signals[..<last].lastIndex(of:.request)
            switch signal {
            case .reported:
                if let prior {
                    add("在这段对话里，你先提出核对要求，后来也提到自己做过检查。",[prior,last])
                } else {
                    add("你在原话里写到了自己做过的检查。",[last])
                }
                unknown = "仅凭一次检查，不能判断所有验收条件都已满足。"
            case .plan:
                add("你说准备亲自核对。",[last])
                unknown = "这是一项计划。仅凭这些原话，无法确认后来是否做了检查。"
            case .request:
                if let brief = cues.indices.last(where:{ $0 > last && cues[$0].pattern == .brief }) {
                    add("你先提出核对要求，之后有一句简短确认。",[last,brief])
                } else {
                    add("你提出了核对要求。",[last])
                }
                unknown = "在这次请求之后，原话里尚未看到你亲自核对的结果。"
            }
        }
        verification = findings.first

        let inquiry = cues.indices.last { i in
            let line = cues[i].line
            return ["同意","好，","好的","可以，"].contains(where:line.hasPrefix)
                && ["是否","为什么","怎么","如何","？","?"].contains(where:line.contains)
        }
        if let inquiry { add("这句同意后面还提出了问题，值得连着看。",[inquiry]) }

        if let mixed = cues.indices.last(where:{ cues[$0].position != nil && (cues[$0].choice || cues[$0].execution) }) {
            add(cues[mixed].choice ? "你写明了看法或条件，同时请工具做选择。" : "你提出了自己的看法或条件，同时交代了执行工作。",[mixed])
        } else if let brief = cues.indices.last(where:{ cues[$0].pattern == .brief }),
                  let prior = cues[..<brief].lastIndex(where:{ $0.position != nil }) {
            add("简短确认之前，这段对话里已有你提出的看法或条件。",[prior,brief])
        } else if let choice = cues.lastIndex(where:{ $0.choice }) {
            add("这条原话里，你明确把选择交给了工具。",[choice])
        } else if let position = cues.lastIndex(where:{ $0.position != nil }) {
            add("这条原话里能看到你的看法或条件。",[position])
        }
        if findings.isEmpty {
            if let brief = cues.lastIndex(where:{ $0.pattern == .brief }) {
                add("这条回复是简短确认，单看它无法判断你做过哪些权衡。",[brief])
            } else {
                unknown = "这几条原话中，本机规则没有找到足够明确的判断或核验线索。"
            }
        }
        for i in lines.indices.reversed() {
            let bases = DecisionBasis.extract(lines[i])
            guard !bases.isEmpty else { continue }
            let observation = bases.prefix(2).map(\.summary).joined()
            findings.insert(SemanticFinding(observation:observation,evidence:[i+1]),at:0)
            if verification == nil && i+1 < lines.count && cues.last?.pattern == .brief {
                unknown = "最后一句简短确认没有写明理由，无法判断是否沿用了前面的考虑。"
            }
            break
        }
        if let trace = DecisionTrace.analyze(lines).first {
            findings.insert(SemanticFinding(observation:trace.title,evidence:trace.indices.map { $0+1 }),at:0)
            if verification == nil { unknown = "两次表述的差异不能说明是谁影响了你的决定。" }
        }
        report = SemanticReport(findings:Array(findings.prefix(3)),unknown:unknown)
    }
}

// Only the most recent relevant conversation is surfaced on the overview.
// A previous day's request can add context, but never appears as today's event.
struct CheckExample {
    let observation: String
    let examples: [Entry]

    static func latest(in period: ReviewPeriod, all:[Entry]) -> Self? {
        let threads = CodexConversation.active(in:period,all:all)
        return threads.compactMap { thread -> Self? in
            let entries = thread.recent
            guard let finding = LocalReview(lines:entries.map(\.text)).verification else { return nil }
            let examples = finding.evidence.map { entries[$0-1] }
            guard let last = examples.last, last.date >= period.start else { return nil }
            return Self(observation:finding.observation,examples:examples)
        }.max { ($0.examples.last?.time ?? "") < ($1.examples.last?.time ?? "") }
    }
}
