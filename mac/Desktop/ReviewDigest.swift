import Foundation

// The weekly view groups by LOCAL day. Only DecisionMoment can join messages,
// within a linked Codex conversation. All other observations use one submission.
struct ReviewDigest {
    struct Day: Identifiable {
        let date: Date
        let count: Int
        let highlights: [DailyFocus]
        var id: Date { date }
    }

    let days: [Day]
    let highlights: [DailyFocus]
    let review: InputReview
    let headline: String
    let overview: String
    let changes: Int
    let adjustments: Int
    let guided: Int
    let reported: Int

    init(period:ReviewPeriod, threads:[CodexConversation]) {
        let rows = period.entries.filter(\.contributesToReview)
        let review = InputReview(rows)
        self.review = review
        let moments = DecisionMoment.inPeriod(period,threads:threads)
        let changes = moments.filter { $0.trace.kind == .changed }.count
        let adjustments = moments.filter { $0.trace.kind == .scope }.count
        self.changes = changes
        self.adjustments = adjustments
        let bases = DailyFocus.all(in:period,moments:moments)
        var observations = [(priority:Int, item:DailyFocus)]()
        let represented = Set(bases.compactMap { $0.entries.last?.timeKey })
        let reopened = Set(moments.filter { $0.trace.kind == .reopened }.compactMap { $0.entries.last?.timeKey })
        var guided = 0, reported = 0, delegated = 0, positions = 0
        for row in rows {
            let cues = MessageCues(row.text)
            let line = cues.line
            let question = line.hasSuffix("？") || line.hasSuffix("?") || line.hasSuffix("吗")
            let signal = CheckSignal.detect(in:line)
            let hasChoice = cues.choice
            let named = !question && !DecisionTrace.explicitTopics(in:line).isEmpty
            let position = !question && (named || (cues.position != nil && signal == nil)
                || (represented.contains(row.timeKey) && !reopened.contains(row.timeKey)))
            if hasChoice {
                delegated += 1
                if position { guided += 1 }
            }
            if signal == .reported { reported += 1 }
            if position { positions += 1 }
            guard !represented.contains(row.timeKey) else { continue }

            let title:String
            let detail:String
            if hasChoice {
                title = position ? "你提出了要求，也把选择交给了 AI" : "你请 AI 做选择"
                detail = "这条原话把决定交给了 AI。是否采纳了它的建议，还要看后续表态。"
            } else if signal == .reported {
                title = "你提到自己做过核对"
                detail = "核对的范围和结果，以你写下的内容为准。"
            } else if position && cues.execution {
                title = "你给出判断，请 AI 执行"
                detail = "你说明了自己的看法或条件，也交代了执行工作。"
            } else if signal == .plan {
                title = "你打算亲自核对"
                detail = "这条原话记录的是计划。"
            } else if signal == .request {
                title = "你请 AI 核对"
                detail = "这条原话提出了核对要求，结果仍待确认。"
            } else if position {
                title = named ? "你提出了自己的选择" : "你表达了看法或条件"
                detail = "这条原话记录了你当时的判断。"
            } else {
                continue
            }
            let priority = signal == .reported ? 0 : (hasChoice || named ? 1 : (position ? 2 : 3))
            let item = DailyFocus(id:"message:" + row.timeKey,title:title,detail:detail,entries:[row])
            observations.append((priority,item))
        }
        self.guided = guided
        self.reported = reported
        // Stable sort retains recency within a category. A report of a check
        // takes precedence over another request to check something.
        let items = bases + observations.sorted { $0.priority < $1.priority }.map(\.item)
        highlights = items
        let calendar = period.calendar
        let grouped = Dictionary(grouping:rows) { calendar.startOfDay(for:$0.date) }
        var focuses = [Date:[DailyFocus]]()
        for item in items {
            if let last = item.entries.last { focuses[calendar.startOfDay(for:last.date),default:[]].append(item) }
        }
        days = period.days.compactMap { date in
            guard let records = grouped[date] else { return nil }
            return Day(date:date,count:records.count,highlights:focuses[date] ?? [])
        }

        if guided > 0 {
            headline = "你说了自己的想法，也请 AI 做选择"
        } else if changes > 0 {
            headline = "你明确改选了 \(changes) 次"
        } else if adjustments > 0 {
            headline = "你调整了 \(adjustments) 处工作范围或优先级"
        } else if let trace = moments.first?.trace {
            headline = trace.title
        } else if reported > 0 {
            headline = "你提到了自己做过的核对"
        } else if delegated > 0 {
            headline = "你把选择交给了 AI"
        } else if positions > 0 {
            headline = "你写下了自己的看法或条件"
        } else {
            headline = review.headline
        }
        var parts = [String]()
        if delegated > 0 {
            if guided == 0 { parts.append("\(delegated) 条原话请 AI 做选择") }
            else if guided < delegated { parts.append("\(delegated) 条委托中有 \(guided) 条写明了看法或条件") }
            else if delegated > 1 { parts.append("\(delegated) 条委托都写明了看法或条件") }
        }
        if changes > 0 && guided > 0 { parts.append("\(changes) 次明确改选") }
        if adjustments > 0 && (guided > 0 || changes > 0) { parts.append("\(adjustments) 处范围调整") }
        if reported > 0 && (guided > 0 || changes + adjustments > 0 || reported > 1) {
            parts.append("\(reported) 条原话提到亲自核对")
        }
        overview = parts.isEmpty ? (items.isEmpty ? review.observation : "") : parts.joined(separator:"，") + "。"
    }
}
