import SwiftUI

struct ConversationPicker: View {
    let threads: [CodexConversation]
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: CodexConversation?

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("复盘 Codex 对话").font(.title2.bold())
                Spacer()
                Button("关闭") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if threads.isEmpty {
                Text("还没有两条能关联的原话").font(.headline)
                Text("0.8 版开始按会话关联。在同一个 Codex 对话里再发送几条消息即可。旧记录仍在原话簿中。")
                    .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            } else if let chosen {
                ConversationPreview(thread:chosen) { self.chosen = nil }.id(chosen.id)
            } else {
                Text("选择一段对话。只看你发出的文字，可包含所选日期之前的原话。")
                    .foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:12) {
                        ForEach(threads) { thread in
                            if let last = thread.entries.last {
                                Button { chosen = thread } label: {
                                    VStack(alignment:.leading,spacing:7) {
                                        Text("\(last.date.formatted(date:.abbreviated,time:.shortened))　\(thread.entries.count) 条原话")
                                            .font(.callout).foregroundStyle(.secondary)
                                        Text(verbatim:last.text).lineLimit(2)
                                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                }
            }
        }.padding(24).frame(width:600,height:threads.isEmpty ? 210 : 560)
    }
}

private struct ConversationPreview: View {
    let thread: CodexConversation
    let back: () -> Void
    @State private var excluded = Set<String>()
    @State private var local = true
    @State private var key = ""
    @State private var error = ""
    @State private var running: Task<Void,Never>?
    @State private var report: SemanticReport?
    @State private var analyzed = [String]()
    private var selected: [Entry] { thread.recent.filter { !excluded.contains($0.id) } }

    var body: some View {
        HStack {
            Button("换一段对话",action:back).buttonStyle(.link).disabled(running != nil)
            Spacer()
            if report == nil {
                Text("最近 \(thread.recent.count) / \(thread.entries.count) 条，已选 \(selected.count) 条")
            } else {
                Text(local ? "本机分析" : "千问分析")
            }
        }.foregroundStyle(.secondary)
        if let report {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    ForEach(report.findings.indices,id:\.self) { i in
                        let finding = report.findings[i]
                        Text(verbatim:finding.observation).font(.headline).lineSpacing(4)
                        ForEach(finding.evidence,id:\.self) { n in
                            DisclosureGroup("原话 \(n)　" + String(analyzed[n-1].prefix(22))) {
                                Text(verbatim:analyzed[n-1]).textSelection(.enabled)
                                    .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
                            }
                        }
                        Divider()
                    }
                    Text("仅凭这些原话还无法确定").font(.headline)
                    Text(verbatim:report.unknown).lineSpacing(4)
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            Text("请展开原话核对模型的解读。关闭后不保存本次分析。").foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    ForEach(thread.recent) { row in
                        Toggle(isOn:Binding(get:{ !excluded.contains(row.id) },set:{ checked in
                            if checked { excluded.remove(row.id) } else { excluded.insert(row.id) }
                        })) {
                            VStack(alignment:.leading,spacing:5) {
                                Text(row.date.formatted(date:.abbreviated,time:.standard)).foregroundStyle(.secondary)
                                Text(verbatim:row.text).lineSpacing(3).textSelection(.enabled)
                                    .fixedSize(horizontal:false,vertical:true)
                            }
                        }.toggleStyle(.checkbox)
                        Divider()
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.disabled(running != nil)
            Picker("分析方式",selection:$local) {
                Text("本机模型").tag(true)
                Text("千问云端").tag(false)
            }.pickerStyle(.segmented).disabled(running != nil)
            .onChange(of:local) { _ in key = ""; error = "" }
            if local {
                Text(SemanticInput.onDevice ? "只在本机分析勾选的原话。" : "这台设备的系统语言模型不可用。你可以单独选择千问，应用不会自动切换。")
            } else {
                Text("将勾选的原话、序号和分析指令发送至阿里云百炼北京地域的 qwen-plus。请先取消勾选敏感内容。使用你的账户额度。")
                if running == nil { SecureField("百炼 API Key，仅本次使用",text:$key) }
            }
            let input = try? SemanticInput(thread,excluding:excluded)
            if input == nil { Text("请选择至少两条原话，总计不超过 6000 字。").foregroundStyle(.secondary) }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            HStack {
                Spacer()
                if running != nil { ProgressView().controlSize(.small) }
                Button(local ? "在本机分析" : "发送 \(selected.count) 条原话并分析") {
                    if let input { submit(input) }
                }.buttonStyle(.borderedProminent)
                    .disabled(input == nil || running != nil || (local ? !SemanticInput.onDevice : key.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
            }
        }
    }

    private func submit(_ input:SemanticInput) {
        let token = key
        key = ""
        error = ""
        running = Task { @MainActor in
            defer { running = nil }
            do {
                let result = try await input.analyze(locally:local,key:token)
                try Task.checkCancellation()
                analyzed = input.lines
                report = result
            } catch {
                if !Task.isCancelled { self.error = "未取得可核对的结果。请减少所选文字或检查模型设置。" }
            }
        }
    }
}
