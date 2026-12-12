import Foundation

enum Judgment: String, CaseIterable {
    case unmarked, proposed, checked, delegated, revisit
    var title: String {
        switch self {
        case .unmarked: return "未标记"
        case .proposed: return "我提出的"
        case .checked: return "我核对过"
        case .delegated: return "明确委托"
        case .revisit: return "还想再看"
        }
    }
}

struct ReviewDraft: Identifiable {
    let id = UUID()
    let entry: Entry?
    let day: Date
    init(_ entry: Entry? = nil, day: Date) {
        self.entry = entry
        self.day = day
    }
}

extension Entry {
    var judgment: Judgment { Judgment(rawValue:reflection?.kind ?? "") ?? .unmarked }
    var isShortApproval: Bool {
        judgment == .unmarked && (reflection?.note ?? "").isEmpty && pattern == .brief
    }

    // Literal, conservative cues. A single entry can contribute to at most one group.
    var pattern: Wording? {
        guard source != "journal" else { return nil }
        let line = text.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        if line.count <= 32 {
            let answer = line.trimmingCharacters(in:CharacterSet(charactersIn:"。.!！,，"))
                .replacingOccurrences(of:" ",with:"").replacingOccurrences(of:",",with:"，")
            if ["嗯","好","好的","可以","同意","行","就这样","就这样干吧","那就这样干吧","好的，就这样干吧",
                "好的，按这个做","按你说的做","继续","继续干吧","继续做吧","好的，继续","好的，继续干吧",
                "太棒了","太棒了，继续干吧","太棒了，继续","ok","okay","yes","sure","goahead","doit","soundsgood"].contains(answer) {
                return .brief
            }
        }
        if ["我认为","我觉得","我的看法","我倾向","我不同意","我的判断","我决定","i think ","i disagree "].contains(where:line.hasPrefix) { return .view }
        if line.hasSuffix("？") || line.hasSuffix("?") ||
            ["为什么","如何","怎么","请问","能否","是否","how ","why ","what "].contains(where:line.hasPrefix) { return .question }
        if ["请帮","帮我","请把","请将","给我","请你","你来","把这个","请按","请做","please "].contains(where:line.hasPrefix) { return .request }
        return nil
    }
}
enum Wording: String, CaseIterable {
    case brief = "简短回应", question = "提问", request = "任务请求", view = "表达观点"
}

struct ReviewPeriod {
    let start: Date
    let end: Date
    let entries: [Entry]
    let previous: [Entry]
    let days: [Date]
    let calendar: Calendar

    init(_ all: [Entry], day: Date, weekly: Bool, zone: TimeZone = .current) {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = zone
        cal.firstWeekday = 2
        let today = cal.startOfDay(for:day)
        let offset = weekly ? (cal.component(.weekday,from:today)+5)%7 : 0
        let first = cal.date(byAdding:.day,value:-offset,to:today)!
        let length = weekly ? 7 : 1
        let next = cal.date(byAdding:.day,value:length,to:first)!
        let prior = cal.date(byAdding:.day,value:-length,to:first)!
        let sorted = all.map { ($0,$0.date) }.filter { $0.1 >= prior && $0.1 < next }.sorted { $0.1 > $1.1 }
        entries = sorted.filter { $0.1 >= first }.map(\.0)
        previous = sorted.filter { $0.1 < first }.map(\.0)
        days = (0..<length).compactMap { cal.date(byAdding:.day,value:$0,to:first) }
        start = first
        end = next
        calendar = cal
    }
    var sources: [String] {
        Set(entries.map(\.source)).sorted { (labels[$0] ?? $0) < (labels[$1] ?? $1) }
    }
    var marked: Int { entries.filter { $0.judgment != .unmarked }.count }
    var approvals: [Entry] { entries.filter(\.isShortApproval) }
    var reasons: [Entry] { entries.filter { !($0.reflection?.note ?? "").isEmpty } }
    func count(_ kind: Judgment) -> Int { entries.filter { $0.judgment == kind }.count }
    // Prefer a source with repeated unreviewed replies. Latest message breaks ties.
    private var briefFocus: Entry? {
        let rows = approvals
        let grouped = Dictionary(grouping:rows,by:\.source)
        guard let top = grouped.values.map(\.count).max() else { return nil }
        return rows.first { grouped[$0.source]?.count == top }
    }
    var focus: Entry? {
        entries.first { $0.judgment == .revisit } ?? briefFocus ?? reasons.first ?? entries.first
    }
    var headline: String {
        let pending = count(.revisit)
        if pending > 0 { return "你留下了 \(pending) 条想再看的记录" }
        if let item = briefFocus {
            let source = item.source
            let rows = entries.filter { $0.source == source }
            let brief = rows.filter { $0.pattern == .brief }.count
            return "你发给 \(labels[source] ?? source) 的 \(rows.count) 条消息里，\(brief) 条是简短回应"
        }
        if !reasons.isEmpty { return "你为 \(reasons.count) 条记录写下了理由" }
        if let first = entries.first {
            if let cue = first.pattern {
                let n = entries.filter { $0.pattern == cue }.count
                switch cue {
                case .question: return "有 \(n) 条记录带有提问的句式"
                case .request: return "有 \(n) 条记录像是在交代任务"
                case .view: return "有 \(n) 条记录写下了你的看法"
                case .brief: break
                }
            }
            return "有 \(entries.count) 条记录可以回看"
        }
        return "哪件事值得记下来？"
    }
    var prompt: String {
        if focus?.judgment == .revisit { return "还需要核实什么，才能作决定？" }
        if focus?.isShortApproval == true { return "当时你同意了什么？依据是什么？" }
        if focus?.judgment == .delegated { return "你打算怎样验收结果？" }
        if !reasons.isEmpty { return "什么新证据会让你改变主意？" }
        switch focus?.pattern {
        case .question: return "看到回答前，你自己的猜测是什么？"
        case .request: return "你打算怎样验收结果？"
        default: return "如果 AI 给出相反的建议，你会怎么选？"
        }
    }
    func tally(_ rows: [Entry]) -> String {
        let counts = Dictionary(grouping:rows.compactMap(\.pattern),by:{ $0 })
        let phrases = Wording.allCases.map { "\($0.rawValue) \(counts[$0]?.count ?? 0)" }
        let notes = rows.filter { !($0.reflection?.note ?? "").isEmpty }.count
        return (["记录 \(rows.count)"] + phrases + ["写了理由 \(notes)","想再看 \(rows.filter { $0.judgment == .revisit }.count)"]).joined(separator:"，")
    }
    var summary: String {
        "所选周（周一至周日，可能未结束）　" + tally(entries) + "\n前一周　" +
        (previous.isEmpty ? "无记录" : tally(previous))
    }
}
