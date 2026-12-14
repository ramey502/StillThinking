import SwiftUI

struct ReviewView: View {
    @ObservedObject var model: Model
    @State private var showTrend = false
    @State private var measure = TrendMeasure.expressed
    @State private var conversationPicker = false
    @State private var analysis: AnalysisPreview?
    private var archive: Bool { model.section == .entries }

    private func shift(_ value:Int) {
        model.day = Calendar.current.date(byAdding:.day,value:value * (model.weekly ? 7 : 1),to:model.day) ?? model.day
    }

    var body: some View {
        let report = ReviewPeriod(model.state.entries,day:model.day,weekly:model.weekly)
        VStack(spacing:0) {
            if !archive && !model.weekly {
                DayNavigation(day:$model.day,shift:shift)
            } else {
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
            }
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    if archive {
                        records(report)
                    } else if model.weekly {
                        overview(report,review:InputReview(report.entries))
                    } else {
                        DailyReview(model:model,period:report) { conversationPicker = true }
                    }
                }
                .padding(.vertical,30).padding(.horizontal,34)
                .frame(maxWidth:825,alignment:.leading).frame(maxWidth:.infinity)
            }.id(report.start)
        }
        .onChange(of:model.weekly) { _ in reset() }
        .onChange(of:model.day) { _ in reset() }
        .onChange(of:model.section) { _ in reset() }
        .sheet(isPresented:$conversationPicker) {
            ConversationPicker(threads:CodexConversation.active(in:report,all:model.state.entries))
        }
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
            if let example = CheckExample.latest(in:report,all:model.state.entries) {
                DisclosureGroup("查看核对过程") {
                    VStack(alignment:.leading,spacing:10) {
                        Text(example.observation).font(.headline)
                        ForEach(example.examples,id:\.timeKey) { entry in
                            Text(entry.date.formatted(date:.abbreviated,time:.shortened)).foregroundStyle(.secondary)
                            Text(verbatim:entry.text).textSelection(.enabled).lineSpacing(3)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,8)
                }
            }
            Divider()
            HStack {
                Button("查看原话簿") { model.section = .entries }.buttonStyle(.link)
                Spacer()
                if report.entries.contains(where:{ $0.source == "codex" && $0.contributesToReview }) {
                    Button("复盘 Codex 对话…") { conversationPicker = true }
                }
                if model.weekly {
                    Button("千问看统计…") { analysis = AnalysisPreview(summary:report.summary) }
                }
            }
        }
        if model.weekly {
            DisclosureGroup("四周变化",isExpanded:$showTrend) {
                if showTrend { trend(report) }
            }.foregroundStyle(.secondary)
        }
    }

    private func trend(_ report:ReviewPeriod) -> some View {
        let weeks = report.fourWeeks(model.state.entries)
        let now = Date()
        return VStack(alignment:.leading,spacing:12) {
            Picker("查看",selection:$measure) {
                ForEach(TrendMeasure.allCases,id:\.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:360)
            ForEach(weeks) { week in
                let last = report.calendar.date(byAdding:.day,value:-1,to:week.end)!
                let format = Date.FormatStyle().month(.twoDigits).day(.twoDigits)
                let interval = week.start.formatted(format) + " – " + last.formatted(format)
                HStack(spacing:12) {
                    Button(interval) { model.day = week.start }
                        .buttonStyle(.link).monospacedDigit().frame(width:120,alignment:.leading)
                        .help("查看这周的原话")
                    if let ratio = week.ratio(measure) {
                        ProgressView(value:ratio).accessibilityLabel(measure.rawValue)
                        Text("\(measure.count(in:week.review)) / \(week.review.total)")
                            .monospacedDigit().frame(minWidth:85,alignment:.trailing)
                    } else {
                        Spacer()
                        Text(week.start > now ? "未开始" : "无记录")
                    }
                    Text(week.start <= now && now < week.end ? "进行中" : "")
                        .font(.caption).frame(width:44)
                }
            }
            Text("每周符合该描述的原话数 / 当周收录数。选择日期可回看那一周。")
                .font(.caption)
        }.padding(.vertical,10)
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
