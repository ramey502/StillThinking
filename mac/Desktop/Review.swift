import SwiftUI

struct ReviewView: View {
    @ObservedObject var model: Model
    @State private var expanded = false
    @State private var details = false
    @State private var analysis: AnalysisPreview?
    private func shift(_ value:Int) {
        model.day = Calendar.current.date(byAdding:.day,value:value * (model.weekly ? 7 : 1),to:model.day) ?? model.day
    }

    var body: some View {
        let report = ReviewPeriod(model.state.entries,day:model.day,weekly:model.weekly)
        VStack(spacing:0) {
            HStack(spacing:12) {
                Picker("回顾范围",selection:$model.weekly) {
                    Text("日").tag(false)
                    Text("周").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:96)
                Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help("上一期")
                DatePicker("日期",selection:$model.day,displayedComponents:.date).labelsHidden()
                Button { shift(1) } label: { Image(systemName:"chevron.right") }.help("下一期")
                Button(model.weekly ? "本周" : "今天") { model.day = Date() }
                Spacer()
                Button("记下一个决定") { model.editor = ReviewDraft(day:model.day) }.buttonStyle(.borderedProminent)
            }.padding(.horizontal,30).padding(.vertical,18)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    if model.weekly {
                        Text("\(report.start.formatted(.dateTime.month().day())) — \(report.days.last!.formatted(.dateTime.month().day()))")
                            .foregroundStyle(.secondary)
                    }
                    Text(report.headline).font(.system(size:24,weight:.semibold,design:.serif))
                        .fixedSize(horizontal:false,vertical:true)
                    if let entry = report.focus {
                        VStack(alignment:.leading,spacing:10) {
                            Text("\(labels[entry.source] ?? entry.source)　\(entry.date.formatted(.dateTime.month().day().hour().minute()))")
                                .font(.callout).foregroundStyle(.secondary)
                            Text(entry.text).font(.title3).lineSpacing(5).lineLimit(4).textSelection(.enabled)
                            if let note = entry.reflection?.note, !note.isEmpty {
                                Text(note).lineLimit(2).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }.padding(.leading,18).overlay(alignment:.leading) {
                            Rectangle().fill(Color.accentColor.opacity(0.6)).frame(width:3)
                        }
                        HStack(spacing:18) {
                            Text(report.prompt).font(.headline)
                            Spacer()
                            Button("回看这条") { edit(entry) }
                        }
                        Divider()
                        HStack {
                            Button(expanded ? "收起记录" : "查看全部 \(report.entries.count) 条记录") {
                                expanded.toggle()
                            }.buttonStyle(.link)
                            Spacer()
                            if model.weekly {
                                Button(details ? "收起统计" : "查看统计") { details.toggle() }.buttonStyle(.link)
                                Button("请千问复盘…") { analysis = AnalysisPreview(summary:report.summary) }
                            }
                        }
                        if model.weekly && details {
                            VStack(alignment:.leading,spacing:9) {
                                Text(report.summary).lineSpacing(5)
                                Text("按常见句式粗分，无法判断的留空。数字只反映已收录的文字。").font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        if expanded { records(report) }
                    } else {
                        Text("可以先写下一个决定和理由，也可以在设置里选择要收录的工具。").foregroundStyle(.secondary)
                        Button("打开设置") { model.showSettings = true }
                    }
                }.padding(.vertical,32).padding(.horizontal,42)
                .frame(maxWidth:850,alignment:.leading).frame(maxWidth:.infinity)
            }.id(report.start)
        }
        .onChange(of:model.weekly) { _ in reset() }
        .onChange(of:model.day) { _ in reset() }
        .sheet(item:$analysis) { preview in AnalysisSheet(preview:preview) }
    }

    private func reset() {
        model.query = ""
        model.filter = ""
        details = false
    }

    private func edit(_ item:Entry) {
        model.editor = ReviewDraft(item,day:item.date)
    }

    @ViewBuilder private func records(_ report:ReviewPeriod) -> some View {
        let sources = report.sources
        let filter = sources.contains(model.filter) ? model.filter : ""
        let rows = report.entries.filter { item in
            (filter.isEmpty || filter == item.source)
            && (model.query.isEmpty || item.text.localizedCaseInsensitiveContains(model.query)
                || item.reflection?.note.localizedCaseInsensitiveContains(model.query) == true)
        }
        HStack {
            TextField("搜索原话或理由",text:$model.query).textFieldStyle(.roundedBorder)
            if sources.count > 1 {
                Picker("来源",selection:$model.filter) {
                    Text("全部来源").tag("")
                    ForEach(sources,id:\.self) { name in Text(labels[name] ?? name).tag(name) }
                }.labelsHidden().frame(width:175)
            }
        }
        .onChange(of:sources) { updated in
            if !updated.contains(model.filter) { model.filter = "" }
        }
        if rows.isEmpty { Text("没有匹配的记录").foregroundStyle(.secondary) }
        LazyVStack(alignment:.leading,spacing:14) {
            ForEach(rows,id:\.timeKey) { item in
                Divider()
                HStack {
                    Text(item.date.formatted(.dateTime.month().day().hour().minute())).foregroundStyle(.secondary)
                    Text(labels[item.source] ?? item.source)
                    Spacer()
                    Button(item.judgment == .unmarked ? "回看" : item.judgment.title) { edit(item) }
                    Button("删除") { model.removal = item }.buttonStyle(.borderless)
                }
                Text(item.text).textSelection(.enabled).lineSpacing(3)
                if let note = item.reflection?.note, !note.isEmpty {
                    Text(note).foregroundStyle(.secondary).textSelection(.enabled)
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
