import SwiftUI

struct WeeklyReview: View {
    @ObservedObject var model:Model
    let period:ReviewPeriod
    let chooseThread:() -> Void
    let showSummary:() -> Void
    @State private var expanded = Set<Date>()

    var body: some View {
        let threads = CodexConversation.active(in:period,all:model.state.entries)
        let digest = ReviewDigest(period:period,threads:threads)
        if digest.days.isEmpty {
            VStack(alignment:.leading,spacing:12) {
                Text("这一周还没有收到原话").font(.title2.bold())
                Text("接入后，你发给 AI 的文字会自动出现在这里。").foregroundStyle(.secondary)
                Button("收录来源") { model.section = .sources }
                if !period.entries.isEmpty {
                    Button("查看手记和测试记录") { model.section = .entries }.buttonStyle(.link)
                }
            }.padding(.vertical,24)
        } else {
            VStack(alignment:.leading,spacing:10) {
                Text("\(digest.days.count) 天有记录  ·  \(digest.review.total) 条原话")
                    .foregroundStyle(.secondary).font(.callout)
                Text(verbatim:digest.headline)
                    .font(.system(size:26,weight:.semibold,design:.serif))
                    .fixedSize(horizontal:false,vertical:true)
                if !digest.overview.isEmpty {
                    Text(verbatim:digest.overview).lineSpacing(4)
                        .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
                }
            }
            VStack(alignment:.leading,spacing:0) {
                ForEach(digest.days) { day in
                    Divider()
                    HStack(alignment:.top,spacing:18) {
                        Button {
                            model.openDay(day.date,focus:nil)
                        } label: {
                            VStack(alignment:.leading,spacing:4) {
                                Text(day.date.formatted(.dateTime.weekday(.wide))).font(.headline)
                                Text(day.date.formatted(.dateTime.month().day())).font(.callout).foregroundStyle(.secondary)
                            }.frame(minWidth:70,alignment:.leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).help("打开每日回顾")
                        VStack(alignment:.leading,spacing:12) {
                            if day.highlights.isEmpty {
                                Button("查看当天回顾 · \(day.count) 条原话") { model.openDay(day.date,focus:nil) }
                                    .buttonStyle(.link)
                            } else {
                                let open = expanded.contains(day.date)
                                ForEach(day.highlights.prefix(open ? day.highlights.count : 1)) { item in
                                    Button {
                                        model.openDay(day.date,focus:item.id)
                                    } label: {
                                        HStack(spacing:12) {
                                            VStack(alignment:.leading,spacing:5) {
                                                Text(verbatim:item.title).font(.system(size:16,weight:.medium))
                                                    .fixedSize(horizontal:false,vertical:true)
                                                if let row = item.entries.last {
                                                    Text(verbatim:row.text).foregroundStyle(.secondary)
                                                        .lineLimit(1).truncationMode(.tail)
                                                }
                                            }.frame(maxWidth:.infinity,alignment:.leading)
                                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain).help("查看当天的原话和依据")
                                }
                                if day.highlights.count > 1 {
                                    Button(open ? "收起" : "还有 \(day.highlights.count-1) 件事") {
                                        if open { expanded.remove(day.date) } else { expanded.insert(day.date) }
                                    }.font(.callout).buttonStyle(.link)
                                }
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.padding(.vertical,16)
                }
                Divider()
            }
            HStack {
                Button("本周原话") { model.section = .entries }.buttonStyle(.link)
                Spacer()
                if !threads.isEmpty { Button("回顾 Codex 对话…",action:chooseThread) }
                Button("千问看统计…",action:showSummary)
            }
        }
    }
}
