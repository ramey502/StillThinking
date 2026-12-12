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
        guard source != "journal", judgment == .unmarked, text.count < 26 else { return false }
        let tail = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:"。.!！,，"))
        let answer = text.lowercased().trimmingCharacters(in:tail)
        return ["嗯","好","好的","可以","同意","行","就这样","就这样干吧","那就这样干吧","好的，就这样干吧","好的，按这个做","按你说的做","继续","ok","okay","yes","sure","go ahead","do it","sounds good"].contains(answer)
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
    var marked: Int { entries.filter { $0.judgment != .unmarked }.count }
    var approvals: [Entry] { entries.filter(\.isShortApproval) }
    var reasons: [Entry] { entries.filter { !($0.reflection?.note ?? "").isEmpty } }
    func count(_ kind: Judgment) -> Int { entries.filter { $0.judgment == kind }.count }
    var prompt: String {
        if entries.isEmpty { return "今天哪件事值得记下来？" }
        if count(.revisit) > 0 { return "哪项决定，还缺一条能说服你的证据？" }
        if !approvals.isEmpty { return "当时你已经想清楚了，还是想以后再核对？" }
        return "如果换一个工具给出相反的建议，你会依据什么做决定？"
    }
}
