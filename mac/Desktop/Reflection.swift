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
    let entry: Entry
}

extension Entry {
    var judgment: Judgment { Judgment(rawValue:reflection?.kind ?? "") ?? .unmarked }
    // Keep setup checks and legacy manual entries in the archive only.
    var contributesToReview: Bool {
        guard source != "journal" else { return false }
        let line = text.trimmingCharacters(in:.whitespacesAndNewlines)
        return !["原话簿自动接入自检 CX-", "主见本机接入自检 CX-", "主见网页测试 DB-",
                 "主见复测 DS-", "主见网页测试 DS-"].contains(where:line.hasPrefix)
    }
    var pattern: Wording? { contributesToReview ? MessageCues(text).pattern : nil }
}

extension Snapshot {
    // A newly delivered item may predate an imported message or arrive after a retry.
    func latestMessage(for source:String) -> (entry:Entry, received:Date?)? {
        let rows = entries.lazy.filter { $0.source == source && $0.contributesToReview }
        if let receipt = receipts?[source], let item = rows.first(where:{ $0.id == receipt.id }) {
            return (item,receipt.received)
        }
        guard let item = rows.max(by:{ $0.time < $1.time }) else { return nil }
        return (item,nil)
    }
}

// A message has one primary category for the optional aggregate report.
// Evidence of a position and the work handed off can coexist in the local review.
struct MessageCues {
    let line:String
    let choice:Bool
    let execution:Bool

    init(_ text:String) {
        // Skip common quoted examples, code, questions and indirect mentions.
        let plain = text.lowercased().replacingOccurrences(
            of:#"(?ms)^\s*>[^\n]*|\x60{3}.*?\x60{3}|【[^】]*】|“[^”]*”|「[^」]*」|『[^』]*』|"[^"]*"|\x60[^\x60]*\x60"#,
            with:" ",options:.regularExpression)
            .trimmingCharacters(in:.whitespacesAndNewlines)
        line = plain
        let clauses = plain.components(separatedBy:CharacterSet(charactersIn:"，,。；;！!、\n"))
            .map { $0.trimmingCharacters(in:.whitespaces) }
            .filter { !$0.contains("?") && !$0.contains("？") && !$0.hasSuffix("吗") }
        choice = clauses.contains { part in
            ["你来决定","你来定","你替我决定","交给你决定","由你决定","你定吧","你看着办","都听你的",
             "请帮我决定","帮我决定","you decide","your call"].contains(where:part.hasPrefix)
            && !part.hasPrefix("你来定义") && !part.hasPrefix("你来定位")
        }
        execution = clauses.contains { part in
            ["你来执行","交给你执行","请你执行","请执行","帮我执行","你来落实","你可以继续","请继续执行",
             "照此执行","按这个做","按这个执行","就按这个做","按我说的做","按原计划执行"].contains(where:part.hasPrefix)
        }
    }

    var position: Wording? {
        // A general go-ahead is not a stated preference. Preserve any
        // independent constraint or view elsewhere in the same message.
        let line = self.line.replacingOccurrences(
            of:#"(?:我觉得|我认为)(?:可以|能够|能|就)?(?:继续|照做|接着做|这样做|执行)(?:你(?:的)?|原来(?:的)?|之前(?:的)?|这个|原)?(?:规划|计划|方案|建议)?(?:吧|做吧|干吧)?(?=[，,。！!？?\s]|$)"#,
            with:" ",options:.regularExpression)
        if ["我核对了","我核对过","我已核对","我查过","我验证了","我比较了","我试过","验收标准是","必须满足","前提是","条件是","预算不能超过","我的理由是",
            "i checked ","i verified ","acceptance criteria"].contains(where:line.contains)
            || (line.contains("先") && ["再决定","再上线","再发布","再合并"].contains(where:line.contains)) {
            return .check
        }
        if ["我认为","我觉得","我的看法是","我倾向","我不同意","我的判断是","我选择","我更看重","i think ","i disagree "].contains(where:line.contains)
            || (line.contains("我决定") && !["帮我决定","替我决定","让我决定"].contains(where:line.contains))
            || line.hasPrefix("不同意") { return .view }
        return nil
    }
    var pattern: Wording? {
        if choice { return .delegate }
        if let position { return position }
        if line.count <= 32 {
            let answer = line.components(separatedBy:.whitespacesAndNewlines.union(.punctuationCharacters)).joined()
            if !line.contains("？"), !line.contains("?"),
               ["嗯","好","好的","可以","同意","行","就这样","就这样干吧","那就这样干吧","好的就这样干吧",
                "好的按这个做","按你说的做","继续","继续干吧","继续做吧","好的继续","好的继续干吧",
                "太棒了","太棒了继续干吧","太棒了继续","ok","okay","yes","sure","goahead","doit","soundsgood"].contains(answer) {
                return .brief
            }
        }
        if line.hasSuffix("？") || line.hasSuffix("?") ||
            ["为什么","如何","怎么","请问","能否","是否","how ","why ","what "].contains(where:line.hasPrefix) { return .question }
        if execution || ["请帮","帮我","请把","请将","给我","请你","你来","你先","把这个","请按","请做","please "].contains(where:line.hasPrefix) { return .request }
        return nil
    }
}

enum Wording: String, CaseIterable {
    case check = "核对或条件", view = "表达观点", question = "提问", request = "任务请求", delegate = "委托决定", brief = "简短确认"
}

// These are cues in the submitted words. No inferred mental state or user score.
struct InputReview {
    let total: Int
    private let groups: [Wording:[Entry]]
    private let guidedChoices:[Entry]
    private let guidedTasks:[Entry]
    init(_ rows:[Entry]) {
        let messages = rows.filter(\.contributesToReview)
        total = messages.count
        var groups = [Wording:[Entry]]()
        var choices = [Entry](), tasks = [Entry]()
        for item in messages {
            let cues = MessageCues(item.text)
            if let cue = cues.pattern { groups[cue,default:[]].append(item) }
            if cues.position != nil {
                if cues.choice { choices.append(item) }
                else if cues.execution { tasks.append(item) }
            }
        }
        guidedChoices = choices
        guidedTasks = tasks
        self.groups = groups
    }
    func count(_ cue:Wording) -> Int { groups[cue]?.count ?? 0 }
    var expressed: Int { count(.check) + count(.view) + guidedChoices.count }
    var headline: String {
        if total == 0 { return "还没有收到新的原话" }
        if !guidedChoices.isEmpty && !guidedTasks.isEmpty { return "哪些事你做了判断，哪些事交给 AI 选？" }
        if !guidedChoices.isEmpty { return "有 \(guidedChoices.count) 条消息写明了想法或条件，让 AI 来选" }
        if !guidedTasks.isEmpty { return "有 \(guidedTasks.count) 条消息写明了你的判断，再请 AI 执行" }
        if count(.delegate) > 0 { return "有 \(count(.delegate)) 条消息让 AI 来做选择" }
        if count(.brief) > 0 && count(.brief) * 2 >= total {
            return "\(total) 条消息里，\(count(.brief)) 条是简短确认"
        }
        if expressed > 0 { return "你在 \(expressed) 条消息里表达了看法或条件" }
        if count(.question) > 0 { return "有 \(count(.question)) 条消息在提问" }
        if count(.request) > 0 { return "有 \(count(.request)) 条消息在交代任务" }
        return "已收录 \(total) 条原话"
    }
    var observation: String {
        if !guidedChoices.isEmpty && !guidedTasks.isEmpty {
            return "\(total) 条原话里，\(guidedTasks.count) 条写明了你的判断并请 AI 执行，\(guidedChoices.count) 条给出看法或条件后请 AI 选择。"
        }
        if !guidedChoices.isEmpty { return "共 \(total) 条原话，其中 \(count(.delegate)) 条明确请 AI 做选择。" }
        if !guidedTasks.isEmpty {
            if count(.delegate) > 0 { return "另有 \(count(.delegate)) 条明确请 AI 做选择。" }
            if count(.brief) > 0 { return "还有 \(count(.brief)) 条简短确认。单看这些回复，无法判断你是否核对过。" }
            return "这 \(total) 条消息中，有 \(expressed) 条提到了你的看法、核对过程或条件。"
        }
        if count(.delegate) > 0 {
            return expressed > 0 ? "另有 \(expressed) 条写出了你的看法或条件。" : "这些委托中，暂未识别出你的选择标准。"
        }
        if count(.brief) > 0 {
            if expressed > 0 {
                return count(.brief) * 2 >= total
                    ? "另有 \(expressed) 条写出了你的看法或条件。"
                    : "还有 \(count(.brief)) 条简短确认，单看这些文字无法判断你是否核对过。"
            }
            return "简短确认没有写出接受建议的理由，也可能是你已经在别处核对过。"
        }
        if count(.check) > 0 { return "其中 \(count(.check)) 条提到了核对过程或作决定的条件。" }
        if expressed > 0 { return "在 \(total) 条原话中，这些表述直接说出了你的立场。" }
        if count(.request) + count(.question) > 0 { return "这些文字里还看不出你会怎样判断回答是否可用。" }
        return "暂时没有足够的文字线索判断你如何取舍。"
    }
    var examples: [Entry] {
        var picks = [Entry]()
        if let task = guidedTasks.first { picks.append(task) }
        if let choice = guidedChoices.first { picks.append(choice) }
        if picks.isEmpty, let example = groups[.check]?.first ?? groups[.view]?.first { picks.append(example) }
        if guidedChoices.isEmpty, let delegated = groups[.delegate]?.first { picks.append(delegated) }
        else if picks.count < 2, let brief = groups[.brief]?.first { picks.append(brief) }
        if picks.isEmpty, let example = groups[.question]?.first ?? groups[.request]?.first { picks.append(example) }
        return picks
    }
    var tally: String {
        (["原话 \(total)"] + Wording.allCases.map { "\($0.rawValue) \(count($0))" }).joined(separator:"，")
    }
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
    var summary: String {
        let prior = InputReview(previous)
        return "所选周（周一至周日，可能未结束）　" + InputReview(entries).tally + "\n前一周　" +
        (prior.total == 0 ? "无记录" : prior.tally)
    }
}

// The four-week view is local. It does not extend the two-week model payload.
enum TrendMeasure: String, CaseIterable {
    case expressed = "看法或条件", delegated = "委托选择", brief = "简短确认"
    func count(in review:InputReview) -> Int {
        switch self {
        case .expressed: return review.expressed
        case .delegated: return review.count(.delegate)
        case .brief: return review.count(.brief)
        }
    }
}

struct ReviewWeek: Identifiable {
    let start: Date
    let end: Date
    let review: InputReview
    var id: Date { start }
    func ratio(_ measure:TrendMeasure) -> Double? {
        guard review.total > 0 else { return nil }
        return Double(measure.count(in:review)) / Double(review.total)
    }
}

extension ReviewPeriod {
    func fourWeeks(_ all:[Entry]) -> [ReviewWeek] {
        // Use local calendar boundaries even in weeks with a daylight-saving change.
        let boundaries = (-3...1).map { calendar.date(byAdding:.day,value:$0 * 7,to:start)! }
        var buckets = Array(repeating:[Entry](),count:4)
        for item in all {
            let date = item.date
            guard date >= boundaries[0], date < boundaries[4] else { continue }
            if let index = (0..<4).first(where:{ date < boundaries[$0+1] }) {
                buckets[index].append(item)
            }
        }
        return buckets.indices.map { index in
            ReviewWeek(start:boundaries[index],end:boundaries[index+1],review:InputReview(buckets[index]))
        }
    }
}
