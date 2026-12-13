import SwiftUI

struct ReviewView: View {
    @ObservedObject var model: Model
    @State private var analysis: AnalysisPreview?
    private var archive: Bool { model.section == .entries }

    private func shift(_ value:Int) {
        model.day = Calendar.current.date(byAdding:.day,value:value * (model.weekly ? 7 : 1),to:model.day) ?? model.day
    }

    var body: some View {
        let report = ReviewPeriod(model.state.entries,day:model.day,weekly:model.weekly)
        VStack(spacing:0) {
            HStack(spacing:12) {
                Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help("上一期")
                DatePicker("日期",selection:$model.day,displayedComponents:.date).labelsHidden()
                Button { shift(1) } label: { Image(systemName:"chevron.right") }.help("下一期")
                Button(model.weekly ? "本周" : "今天") { model.day = Date() }
                Spacer()
                if archive {
                    Picker("范围",selection:$model.weekly) {
                        Text("日").tag(false)
                        Text("周").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:90)
                } else if model.weekly {
                    Text("\(report.start.formatted(.dateTime.month().day())) — \(report.days.last!.formatted(.dateTime.month().day()))")
                        .foregroundStyle(.secondary)
                }
            }.padding(.horizontal,26).padding(.vertical,16)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    if archive {
                        records(report)
                    } else {
                        overview(report,review:InputReview(report.entries))
                    }
                }
                .padding(.vertical,30).padding(.horizontal,34)
                .frame(maxWidth:825,alignment:.leading).frame(maxWidth:.infinity)
            }.id(report.start)
        }
        .onChange(of:model.weekly) { _ in reset() }
        .onChange(of:model.day) { _ in reset() }
        .onChange(of:model.section) { _ in reset() }
        .sheet(item:$analysis) { preview in AnalysisSheet(preview:preview) }
    }

    @ViewBuilder private func overview(_ report:ReviewPeriod,review:InputReview) -> some View {
        if review.total == 0 {
            VStack(alignment:.leading,spacing:13) {
                Text(model.weekly ? "这一周还没有收录的对话" : "这一天还没有收录的对话")
                    .font(.title2.weight(.medium))
                Text("接入后，你发给 AI 的文字会自动出现在这里。")
                    .foregroundStyle(.secondary)
                Button("查看收录来源") { model.section = .sources }
                if !report.entries.isEmpty {
                    Button("查看手记和测试记录") { model.section = .entries }.buttonStyle(.link)
                }
            }.padding(.vertical,24)
        } else {
            VStack(alignment:.leading,spacing:12) {
                Text(review.headline).font(.system(size:24,weight:.semibold,design:.serif))
                    .fixedSize(horizontal:false,vertical:true)
                Text(review.observation).foregroundStyle(.secondary).lineSpacing(4)
            }
            let examples = review.examples
            ForEach(examples.isEmpty ? Array(report.entries.filter(\.contributesToReview).prefix(1)) : examples,id:\.timeKey) { item in
                VStack(alignment:.leading,spacing:8) {
                    Text("\(labels[item.source] ?? item.source)　\(item.date.formatted(.dateTime.month().day().hour().minute()))")
                        .font(.callout).foregroundStyle(.secondary)
                    Text(item.text).font(.title3).lineSpacing(4).lineLimit(4).textSelection(.enabled)
                }.padding(.leading,16).overlay(alignment:.leading) {
                    Rectangle().fill(Color.accentColor.opacity(0.65)).frame(width:2)
                }
            }
            Divider()
            HStack {
                Button("查看原话记录") { model.section = .entries }.buttonStyle(.link)
                Spacer()
                if model.weekly {
                    Button("请千问复盘…") { analysis = AnalysisPreview(summary:report.summary) }
                }
            }
            if model.weekly {
                DisclosureGroup("本周与上周") {
                    Text(report.summary).lineSpacing(5).frame(maxWidth:.infinity,alignment:.leading).padding(.top,8)
                }.foregroundStyle(.secondary)
            }
        }
    }

    private func reset() {
        model.query = ""
        model.filter = ""
    }

    private func edit(_ item:Entry) {
        model.editor = ReviewDraft(entry:item)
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
                    Button(item.judgment == .unmarked ? "备注" : item.judgment.title) { edit(item) }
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
            Text("原话备注").font(.title2).bold()
            Text(draft.entry.date.formatted(date:.long,time:.omitted)).foregroundStyle(.secondary)
            ScrollView { Text(draft.entry.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                .frame(maxHeight:108)
            Picker("当时的判断",selection:$model.judgment) {
                ForEach(Judgment.allCases,id:\.self) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            TextField("可选备注",text:$model.reason,axis:.vertical).lineLimit(3...8)
            if !model.reviewError.isEmpty { Text(model.reviewError).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("取消") { model.editor=nil }.keyboardShortcut(.cancelAction)
                Button("保存") { save() }.keyboardShortcut(.defaultAction)
                    .disabled(model.reason.count > 4000)
            }
        }.padding(24).frame(width:510)
    }
    private func save() {
        let payload:Object = ["op":"reflect","source":draft.entry.source,"id":draft.entry.id,
                              "reflection":["kind":model.judgment.rawValue,"note":model.reason]]
        if model.change(payload) { model.editor=nil }
        else { model.reviewError="保存失败，请确认记录仍然存在。" }
    }
}
