import SwiftUI

struct DayNavigation: View {
    @Binding var day: Date
    let shift: (Int) -> Void
    @State private var calendarOpen = false

    var body: some View {
        HStack(spacing:13) {
            Button { calendarOpen.toggle() } label: {
                HStack(spacing:6) {
                    Text(day.formatted(.dateTime.year().month().day().weekday(.wide)))
                        .font(.headline)
                    Image(systemName:"chevron.down").font(.caption2).foregroundStyle(.secondary)
                }
            }.buttonStyle(.plain).help("选择日期")
                .popover(isPresented:$calendarOpen) {
                    DatePicker("选择日期",selection:$day,displayedComponents:.date)
                        .labelsHidden().datePickerStyle(.graphical).padding()
                        .onChange(of:day) { _ in calendarOpen = false }
                }
            Spacer()
            Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help("前一天")
            Button("今天") { day = Date() }.disabled(Calendar.current.isDateInToday(day))
            Button { shift(1) } label: { Image(systemName:"chevron.right") }.help("后一天")
        }.padding(.horizontal,28).padding(.vertical,15)
    }
}

struct DailyReview: View {
    @ObservedObject var model:Model
    let period:ReviewPeriod
    let chooseThread:() -> Void
    @State private var focus:String?
    @State private var showChecks = false

    var body: some View {
        let review = InputReview(period.entries)
        let threads = CodexConversation.active(in:period,all:model.state.entries)
        let moments = DecisionMoment.inPeriod(period,threads:threads)
        if review.total == 0 {
            VStack(alignment:.leading,spacing:12) {
                Text("这一天还没有收到原话").font(.title2.bold())
                Text("在已接入的工具里正常发送消息，回顾会在这里更新。").foregroundStyle(.secondary)
                Button("收录来源") { model.section = .sources }
                if !period.entries.isEmpty {
                    Button("查看手记和测试记录") { model.section = .entries }.buttonStyle(.link)
                }
            }.padding(.vertical,24)
        } else {
            let current = moments.first(where:{ $0.id == focus }) ?? moments.first
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Text("\(review.total) 条原话").foregroundStyle(.secondary)
                    if !threads.isEmpty {
                        Text("·  \(threads.count) 段 Codex 对话可对照").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if moments.count > 1, let current,
                       let index = moments.firstIndex(where:{ $0.id == current.id }) {
                        Button { focus = moments[index-1].id } label: {
                            Image(systemName:"chevron.left")
                        }.disabled(index == 0).help("上一件事")
                        Text("\(index+1) / \(moments.count)").monospacedDigit()
                        Button { focus = moments[index+1].id } label: {
                            Image(systemName:"chevron.right")
                        }.disabled(index+1 == moments.count).help("下一件事")
                    }
                }.font(.callout)
                VStack(alignment:.leading,spacing:9) {
                    Text(verbatim:current?.trace.title ?? review.headline)
                        .font(.system(size:26,weight:.semibold,design:.serif))
                        .fixedSize(horizontal:false,vertical:true)
                    Text(current.map { detail($0) } ?? review.observation)
                        .foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                }
                let samples = current?.entries ?? (review.examples.isEmpty
                    ? Array(period.entries.filter(\.contributesToReview).prefix(1)) : review.examples)
                VStack(alignment:.leading,spacing:0) {
                    ForEach(Array(samples.enumerated()),id:\.element.timeKey) { index, item in
                        DayEvidence(item:item,first:index == 0,last:index+1 == samples.count,
                                    highlighted:current != nil && index+1 == samples.count)
                    }
                }.id(current?.id).padding(.top,3)
                Divider()
                HStack {
                    Button("当天原话") { model.section = .entries }.buttonStyle(.link)
                    Spacer()
                    if period.entries.contains(where:{ $0.source == "codex" && $0.contributesToReview }) {
                        Button("复盘 Codex 对话…",action:chooseThread)
                    }
                }
                if let checks = CheckExample.latest(in:period,all:model.state.entries),
                   checks.examples.map(\.timeKey) != samples.map(\.timeKey) {
                    DisclosureGroup("查看核对过程",isExpanded:$showChecks) {
                        VStack(alignment:.leading,spacing:10) {
                            Text(checks.observation).font(.headline)
                            ForEach(checks.examples,id:\.timeKey) { row in
                                Text(verbatim:row.text).textSelection(.enabled)
                            }
                        }.padding(.top,10).frame(maxWidth:.infinity,alignment:.leading)
                    }
                }
            }
        }
    }

    private func detail(_ current:DecisionMoment) -> String {
        if current.trace.kind == .changed, let line = current.entries.last?.text {
            let clauses = line.components(separatedBy:CharacterSet(charactersIn:"。；！\n"))
            for clause in clauses where clause.localizedCaseInsensitiveContains(current.trace.topic) {
                if let start = clause.range(of:"因为"), !clause.contains("？"), !clause.contains("如果") {
                    let reason = clause[start.upperBound...].trimmingCharacters(in:.whitespaces)
                    if (2...64).contains(reason.count) { return "你写下的理由是「\(reason)」。" }
                }
            }
        }
        switch current.trace.kind {
        case .changed: return "同一段对话里，你先后给出了两个不同的选择。"
        case .scope: return "这次调整涉及当前范围，未必是长期决定。"
        case .kept: return "你重新提出了问题，后来又明确保留了先前的选择。"
        case .reopened: return "你提出了新的疑问，后续原话里还没有明确的新选择。"
        }
    }
}

private struct DayEvidence: View {
    let item:Entry
    let first:Bool
    let last:Bool
    let highlighted:Bool
    @State private var expanded = false
    @State private var textHeight:CGFloat = 0
    @State private var fullHeight:CGFloat = 0

    var body: some View {
        HStack(alignment:.top,spacing:15) {
            VStack(spacing:0) {
                Rectangle().fill(first ? Color.clear : Color.secondary.opacity(0.25)).frame(width:1,height:5)
                Circle().fill(highlighted ? Color(nsColor:.systemTeal) : Color.secondary.opacity(0.43)).frame(width:8,height:8)
                Rectangle().fill(last ? Color.clear : Color.secondary.opacity(0.25)).frame(width:1)
            }.frame(width:12)
            VStack(alignment:.leading,spacing:7) {
                HStack(spacing:10) {
                    Text(item.date.formatted(.dateTime.month().day().hour().minute())).monospacedDigit()
                    Text(labels[item.source] ?? item.source)
                }.font(.callout).foregroundStyle(highlighted ? Color(nsColor:.systemTeal) : Color.secondary)
                quote.lineLimit(expanded ? nil : 3).textSelection(.enabled)
                    .background(GeometryReader { box in
                        Color.clear.onAppear { textHeight = box.size.height }
                            .onChange(of:box.size.height) { textHeight = $0 }
                    })
                    .background(quote.fixedSize(horizontal:false,vertical:true).hidden()
                        .background(GeometryReader { box in
                            Color.clear.onAppear { fullHeight = box.size.height }
                                .onChange(of:box.size.height) { fullHeight = $0 }
                        }))
                if expanded || fullHeight > textHeight + 1 {
                    Button(expanded ? "收起" : "展开原话") { expanded.toggle() }
                        .font(.callout).buttonStyle(.link)
                }
            }.padding(.bottom,last ? 4 : 22).frame(maxWidth:.infinity,alignment:.leading)
        }.fixedSize(horizontal:false,vertical:true)
    }
    private var quote: some View {
        Text(verbatim:item.text).font(.system(size:16)).lineSpacing(5)
            .frame(maxWidth:.infinity,alignment:.leading)
    }
}
