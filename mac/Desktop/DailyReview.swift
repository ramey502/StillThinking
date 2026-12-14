import SwiftUI

struct ReviewNavigation: View {
    @Binding var day: Date
    let period:ReviewPeriod
    let shift: (Int) -> Void
    @State private var calendarOpen = false

    private var weekly:Bool { period.days.count == 7 }
    private var title:String {
        if weekly, let last = period.days.last {
            let start = period.start.formatted(.dateTime.year().month().day())
            let end = last.formatted(.dateTime.month().day())
            return start + " — " + end
        }
        return day.formatted(.dateTime.year().month().day().weekday(.wide))
    }

    var body: some View {
        HStack(spacing:13) {
            Button { calendarOpen.toggle() } label: {
                HStack(spacing:6) {
                    Text(title)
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
            Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help(weekly ? "上一周" : "前一天")
            Button(weekly ? "本周" : "今天") { day = Date() }
                .disabled(period.start <= Date() && Date() < period.end)
            Button { shift(1) } label: { Image(systemName:"chevron.right") }.help(weekly ? "下一周" : "后一天")
        }.padding(.horizontal,28).padding(.vertical,15)
    }
}

struct DailyReview: View {
    @ObservedObject var model:Model
    let period:ReviewPeriod
    let chooseThread:() -> Void
    @State private var showChecks = false

    var body: some View {
        let threads = CodexConversation.active(in:period,all:model.state.entries)
        let digest = ReviewDigest(period:period,threads:threads)
        let review = digest.review
        let moments = digest.highlights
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
            let current = moments.first(where:{ $0.id == model.dailyFocusID }) ?? moments.first
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Text("当天 \(review.total) 条原话").foregroundStyle(.secondary)
                    if let first = current?.entries.first, first.date < period.start {
                        Text("·  含更早的对照").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if moments.count > 1, let current,
                       let index = moments.firstIndex(where:{ $0.id == current.id }) {
                        Button { model.dailyFocusID = moments[index-1].id } label: {
                            Image(systemName:"chevron.left")
                        }.disabled(index == 0).help("上一件事")
                        Text("\(index+1) / \(moments.count)").monospacedDigit()
                        Button { model.dailyFocusID = moments[index+1].id } label: {
                            Image(systemName:"chevron.right")
                        }.disabled(index+1 == moments.count).help("下一件事")
                    }
                }.font(.callout)
                if !digest.overview.isEmpty && !moments.isEmpty && review.total > 1 {
                    Text(digest.overview).font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal:false,vertical:true)
                }
                VStack(alignment:.leading,spacing:9) {
                    Text(verbatim:current?.title ?? review.headline)
                        .font(.system(size:26,weight:.semibold,design:.serif))
                        .fixedSize(horizontal:false,vertical:true)
                    Text(verbatim:current?.detail ?? review.observation)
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
                HStack(spacing:18) {
                    Button("当天原话") { model.section = .entries }.buttonStyle(.link)
                    Button("看这一周") { model.section = .week }.buttonStyle(.link)
                    Spacer()
                    if !threads.isEmpty {
                        Button("回顾 Codex 对话…",action:chooseThread)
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
