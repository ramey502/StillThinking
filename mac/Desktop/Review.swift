import SwiftUI

struct ReviewView: View {
    @ObservedObject var model: Model
    let weekly: Bool
    private func shift(_ value:Int) {
        model.day = Calendar.current.date(byAdding:.day,value:value * (weekly ? 7 : 1),to:model.day) ?? model.day
    }
    var body: some View {
        let report = ReviewPeriod(model.state.entries,day:model.day,weekly:weekly)
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help("上一期")
                DatePicker("日期",selection:$model.day,displayedComponents:.date).labelsHidden()
                Button { shift(1) } label: { Image(systemName:"chevron.right") }.help("下一期")
                Button(weekly ? "本周" : "今天") { model.day = Date() }
                Spacer()
                Button { model.editor = ReviewDraft(day:model.day) } label: {
                    Label("记下一个决定",systemImage:"square.and.pencil")
                }.buttonStyle(.borderedProminent)
            }.padding(20)
            Divider()
            ScrollView {
                LazyVStack(alignment:.leading,spacing:18) {
                    if weekly {
                        Text("\(report.start.formatted(.dateTime.month().day())) — \(report.days.last!.formatted(.dateTime.month().day()))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text(weekly ? "这一周，哪些决定值得再看？" : report.prompt)
                        .font(.system(size:21,weight:.semibold,design:.serif)).lineSpacing(4)
                    if report.entries.isEmpty {
                        Text(weekly ? "这一周还没有记录。选择其他日期，或从一条手记开始。" : "可以直接写下选择和理由。想自动收录时，再去「来源」选择工具。")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("共 \(report.entries.count) 条　已标记 \(report.marked) 条　写下理由 \(report.reasons.count) 条")
                            .foregroundStyle(.secondary)
                        HStack(spacing:12) {
                            ForEach(Array(Judgment.allCases.dropFirst()),id:\.self) { kind in
                                VStack(alignment:.leading,spacing:6) {
                                    Text(kind.title).font(.callout)
                                    Text("\(report.count(kind))").font(.system(size:25,weight:.medium,design:.rounded)).monospacedDigit()
                                }.frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }.padding(16).background(Color.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
                        Text("这些分类由你亲自标记。短回复只能提示回看，不能说明当时是否思考。")
                            .font(.caption).foregroundStyle(.secondary)
                        if weekly { week(report) }
                        if report.count(.revisit) > 0 {
                            group("还想再看",report.entries.filter { $0.judgment == .revisit })
                        }
                        if !report.approvals.isEmpty {
                            group("简短确认 · 还没标记",report.approvals)
                        }
                        let other = report.entries.filter { $0.judgment != .revisit && !$0.isShortApproval }
                        if !other.isEmpty {
                            group(weekly ? "这一周的其他记录" : "当天的其他记录",other)
                        }
                    }
                }.padding(24).frame(maxWidth:.infinity,alignment:.leading)
            }
        }
    }
    @ViewBuilder private func week(_ report: ReviewPeriod) -> some View {
        HStack(alignment:.top) {
            ForEach(report.days,id:\.self) { day in
                let rows=report.entries.filter { report.calendar.isDate($0.date,inSameDayAs:day) }
                Button {
                    model.day=day
                    model.section="每日回顾"
                } label: {
                    VStack(spacing:7) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption)
                        Text("\(rows.count)").font(.headline)
                        Text("已标 \(rows.filter { $0.judgment != .unmarked }.count)").font(.caption2)
                    }.frame(maxWidth:.infinity)
                }.buttonStyle(.plain).help("查看当天")
            }
        }.padding(.vertical,4)
        let last = report.previous.filter { !($0.reflection?.note ?? "").isEmpty }.count
        Text(report.previous.isEmpty ? "上一周没有记录。" : "上一周共 \(report.previous.count) 条，其中 \(last) 条写下了理由。")
            .font(.callout).foregroundStyle(.secondary)
    }
    @ViewBuilder private func group(_ title:String,_ rows:[Entry]) -> some View {
        Text(title).font(.headline).padding(.top,5)
        ForEach(rows,id:\.timeKey) { item in
            VStack(alignment:.leading,spacing:8) {
                Divider()
                HStack {
                    Text(item.date.formatted(.dateTime.month().day().hour().minute())).foregroundStyle(.secondary)
                    Text(labels[item.source] ?? item.source).fontWeight(.medium)
                    Spacer()
                    Button(item.judgment == .unmarked ? "回看" : item.judgment.title) {
                        model.editor=ReviewDraft(item,day:item.date)
                    }
                }.font(.callout)
                Text(item.text).lineLimit(4).lineSpacing(3).textSelection(.enabled)
                if let note=item.reflection?.note, !note.isEmpty {
                    Text("我的理由　\(note)").foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }
}

struct ReviewEditor: View {
    @ObservedObject var model: Model
    let draft: ReviewDraft
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text(draft.entry == nil ? "记下一个决定" : "当时我是怎么想的？").font(.title2).bold()
            Text(draft.day.formatted(date:.long,time:.omitted)).foregroundStyle(.secondary)
            if let entry=draft.entry {
                ScrollView { Text(entry.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                    .frame(maxHeight:108)
            } else {
                TextField("我决定……",text:$model.decision,axis:.vertical).lineLimit(2...6)
            }
            Picker("当时的判断",selection:$model.judgment) {
                ForEach(Judgment.allCases,id:\.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            Text("我为什么这样决定？还有什么需要核实？").font(.headline)
            TextField("选填，可以只写一句",text:$model.reason,axis:.vertical).lineLimit(3...8)
            if !model.reviewError.isEmpty { Text(model.reviewError).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("取消") { model.editor=nil }.keyboardShortcut(.cancelAction)
                Button("保存") { save() }.keyboardShortcut(.defaultAction)
                    .disabled(model.reason.count > 4000 || (draft.entry == nil && (model.decision.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || model.decision.count > 20000)))
            }
        }.padding(24).frame(width:510)
    }
    private func save() {
        var payload:Object=["reflection":["kind":model.judgment.rawValue,"note":model.reason]]
        if let entry=draft.entry {
            payload["op"]="reflect"
            payload["source"]=entry.source
            payload["id"]=entry.id
        } else {
            let date = Calendar.current.isDateInToday(draft.day) ? Date.now : draft.day
            payload["op"]="journal"
            payload["time"]=ISO8601DateFormatter().string(from:date)
            payload["text"]=model.decision
        }
        if model.change(payload) { model.editor=nil }
        else { model.reviewError="保存失败，请确认记录仍然存在。" }
    }
}
