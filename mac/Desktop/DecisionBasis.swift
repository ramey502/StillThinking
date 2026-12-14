import Foundation

// Each excerpt is contiguous text in ONE submission. Never infer a reason
// from another turn, or treat a requirement as a completed check.
struct DecisionBasis: Equatable {
    enum Kind { case reason, condition, criterion }
    let kind: Kind
    let excerpt: String
    let decision: String?

    var heading: String {
        switch kind {
        case .reason: return "你写下了选择的理由"
        case .condition: return "你给出了前提条件"
        case .criterion: return "你明确了验收标准"
        }
    }

    var summary: String {
        switch kind {
        case .reason: return "你写下的理由是「\(excerpt)」。"
        case .condition: return "你提出的前提是「\(excerpt)」。"
        case .criterion: return "你写下的验收标准是「\(excerpt)」。"
        }
    }

    // Only pair a reason with a change if the decision clause itself
    // expresses the same subject. A nearby topic in a long turn is insufficient.
    func supports(_ trace:DecisionTrace) -> Bool {
        guard let decision, trace.kind != .reopened else { return false }
        return DecisionTrace.explicitTopics(in:decision) == [trace.topic.lowercased()]
    }

    private static let markers = ["因为","由于","理由是","原因是","前提是","条件是","验收标准","才算通过","才能上线","才能发布","才可以发布"]
    private static let excluded = [
        "为什么","请解释","帮我分析","能否","是否","是不是","要不要","假设","如果","比如","例如","举例",
        "引用","据说","他说","她说","你说","你认为","别人说","同事说","你建议","有人说","对方说",
        "不是因为","并非因为","不因为","可能是因为","也许","或许","不确定","并非由于","不是由于",
        "不要因为","别因为","并不是","不代表","不是我的","不是前提","不是理由","不是验收","不算通过",
        "请写","请帮我写","假如","假定","我没说","不一定","也可能","不需要解释","请举例","能不能"
    ]
    private static let decisions = [
        "我选","我决定","我同意","我不同意","同意","我倾向","我们选","我想做","我希望","我需要","不考虑",
        "暂缓","先做","先不做","先用","只做","只要考虑","只考虑","只分析","只收录","改用","改为","改成",
        "采用","不采用","换成","选用","保留","取消","不要写","我们需要","优先做","就用","就按","按这个做",
        "不做","不发布","暂不","我更看重","要支持","不支持","你来做","决定用","我们要","我觉得你需要"
    ]

    static func extract(_ raw:String) -> [Self] {
        guard markers.contains(where:raw.contains) else { return [] }
        // Discard the whole sentence around quoted material. Removing just the
        // quotation could join unrelated fragments into an invented excerpt.
        let text = raw.replacingOccurrences(
            of:#"(?ms)^\s*>[^\n]*|\x60{3}.*?\x60{3}|\x60[^\x60]*\x60|“[^”]*”|「[^」]*」|『[^』]*』|【[^】]*】|"[^"]*""#,
            with:"\u{fffc}",options:.regularExpression)
        // A self-answered “为什么？因为…” is explicit only when a choice precedes it.
        let sentences = text.replacingOccurrences(of:#"[，,]\s*为什么[？?]\s*(?=因为)"#,
                                                    with:"，",options:.regularExpression)
            .components(separatedBy:CharacterSet(charactersIn:"。；;！!\n"))
            .map { $0.trimmingCharacters(in:.whitespaces) }
        func safe(_ s:String) -> Bool {
            !s.isEmpty && s.count <= 400 && !s.contains("\u{fffc}") &&
            !s.contains("？") && !s.contains("?") && !s.hasSuffix("吗") &&
            !excluded.contains(where:s.contains)
        }
        func position(_ s:String) -> String? {
            let part = s.trimmingCharacters(in:CharacterSet(charactersIn:"，,：: "))
            guard safe(part), part.count <= 100, !part.hasPrefix("所以呢"),
                  !["你同意","他同意","她同意","帮我选","替我选","你来选","你选择","他选择","她选择","没有同意"].contains(where:part.contains),
                  decisions.contains(where:part.contains) || !DecisionTrace.explicitTopics(in:part).isEmpty else { return nil }
            return part
        }
        func value(_ s:String) -> String? {
            let part = s.trimmingCharacters(in:CharacterSet(charactersIn:"，,：: "))
            guard (2...80).contains(part.count), raw.contains(part),
                  !["什么","这样","这个","如下","因为","没有","未知","待定","不清楚","不知道"].contains(part)
            else { return nil }
            return part
        }
        var result = [Self]()
        func add(_ kind:Kind, _ quote:String, _ decision:String?) {
            guard let excerpt = value(quote) else { return }
            let item = Self(kind:kind,excerpt:excerpt,decision:decision)
            if !result.contains(item) { result.append(item) }
        }
        for (i,s) in sentences.enumerated() where safe(s) {
            let pieces = s.components(separatedBy:CharacterSet(charactersIn:"，,"))
                .map { $0.trimmingCharacters(in:.whitespaces) }
            for (j,part) in pieces.enumerated() {
                guard markers.contains(where:part.contains) else { continue }
                let before = j > 0 ? position(pieces[j-1]) : nil
                let after = j+1 < pieces.count ? pieces[j+1] : ""
                let next = i+1 < sentences.count ? sentences[i+1] : ""
                let prior = i > 0 ? sentences[i-1] : ""
                if let marker = ["验收标准是","验收标准为","验收标准：","验收标准:"].first(where:part.hasPrefix) {
                    add(.criterion,String(part.dropFirst(marker.count)),before)
                } else if let marker = ["前提是","条件是","我的条件是","但前提是","但条件是"].first(where:part.hasPrefix) {
                    add(.condition,String(part.dropFirst(marker.count)),before)
                } else if ["才算通过","才能上线","才能发布","才可以发布"].contains(where:part.hasSuffix) {
                    add(part.hasSuffix("才算通过") ? .criterion : .condition,part,nil)
                }
                if let link = part.range(of:"是因为"), let action = position(String(part[..<link.lowerBound])) {
                    add(.reason,String(part[link.upperBound...]),action)
                    continue
                }
                guard let marker = ["因为","由于","我的理由是","理由是","原因是"].first(where:part.hasPrefix) else { continue }
                let why = String(part.dropFirst(marker.count))
                if let split = why.range(of:"所以"), let action = position(String(why[split.upperBound...])) {
                    add(.reason,String(why[..<split.lowerBound]),action)
                } else if after.hasPrefix("所以") || (after.isEmpty && next.hasPrefix("所以")) {
                    let conclusion = after.isEmpty ? next : after
                    if let action = position(String(conclusion.dropFirst(2))) { add(.reason,why,action) }
                } else if let action = before {
                    // Keep a short qualification in the original wording.
                    let qualified = j == 2 && action.hasPrefix("不要") && position(pieces[0]) != nil
                        ? s.range(of:part).flatMap { position(String(s[..<$0.lowerBound])) } : nil
                    add(.reason,why,qualified ?? action)
                } else if j == 0 {
                    if let action = position(after) {
                        add(.reason,why,action)
                    } else if let action = position(prior) {
                        add(.reason,why,action)
                    } else if part.hasPrefix("我的理由是") {
                        add(.reason,why,nil)
                    }
                }
            }
        }
        return result
    }
}

// Keep explicit changes first. A single submission can provide its own basis
// even when there is no earlier linked choice to compare it against.
struct DailyFocus: Identifiable {
    let id: String
    let title: String
    let detail: String
    let entries: [Entry]

    static func all(in period:ReviewPeriod, moments:[DecisionMoment]) -> [Self] {
        var byEntry = [String:[DecisionBasis]]()
        let rows = period.entries.filter { $0.source == "codex" && $0.contributesToReview }
        for row in rows { byEntry[row.id] = DecisionBasis.extract(row.text) }
        var items = [Self]()
        for moment in moments {
            guard let last = moment.entries.last else { continue }
            let trace = moment.trace
            let detail: String
            if let index = byEntry[last.id]?.firstIndex(where:{ $0.supports(trace) }),
               let basis = byEntry[last.id]?.remove(at:index) {
                detail = basis.summary
            } else {
                switch trace.kind {
                case .changed: detail = "同一段对话里，你先后给出了两个不同的选择。"
                case .scope: detail = "这次调整涉及当前范围，未必是长期决定。"
                case .kept: detail = "你重新提出了问题，后来又明确保留了先前的选择。"
                case .reopened: detail = "你提出了新的疑问，后续原话里还没有明确的新选择。"
                }
            }
            items.append(Self(id:moment.id,title:trace.title,detail:detail,entries:moment.entries))
        }
        for row in rows.sorted(by:{ $0.time > $1.time }) {
            for (index,basis) in (byEntry[row.id] ?? []).enumerated() {
                let title = basis.decision.flatMap { action in
                    (4...28).contains(action.count) ? "「\(action)」" : nil
                } ?? basis.heading
                items.append(Self(id:"basis:\(row.id):\(index)",title:title,detail:basis.summary,entries:[row]))
            }
        }
        return items
    }
}
