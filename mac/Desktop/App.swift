import SwiftUI

private let ink = Color(red:0.13,green:0.36,blue:0.28)
private let brand = Color(nsColor:NSColor(name:nil) { appearance in
    appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? .systemMint : NSColor(ink)
})

@main struct OwnReasonApp: App {
    @StateObject private var model = Model()
    @Environment(\.openWindow) private var openWindow
    var body: some Scene {
        Window("OwnReason", id:"journal") {
            Journal(model:model).frame(minWidth:740,minHeight:475)
                .tint(brand)
        }.defaultSize(width:890,height:600)
        MenuBarExtra("OwnReason", systemImage:model.state.paused ? "pause.circle" : "safari") {
            Button("打开 OwnReason") {
                openWindow(id:"journal")
                NSApp.activate(ignoringOtherApps:true)
            }
            Button(model.state.paused ? "恢复收录" : "暂停收录") {
                model.toggle("paused", !model.state.paused)
            }.disabled(!model.ready)
            Divider()
            Button("退出 OwnReason") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
    }
}

struct Journal: View {
    @ObservedObject var model: Model
    private var visible: [Entry] {
        model.state.entries.filter { item in
            Calendar.current.isDate(model.day, inSameDayAs:item.date)
            && (model.filter.isEmpty || model.filter == item.source)
            && (model.query.isEmpty || item.text.localizedCaseInsensitiveContains(model.query))
        }.sorted { $0.time > $1.time }
    }
    var body: some View {
        NavigationSplitView {
            List(selection:$model.section) {
                Label("每日回顾", systemImage:"sun.max").tag("每日回顾")
                Label("每周报告", systemImage:"calendar").tag("每周报告")
                Label("记录", systemImage:"text.alignleft").tag("记录")
                Label("来源", systemImage:"link").tag("来源")
                Label("数据与设置", systemImage:"gearshape").tag("数据与设置")
            }.safeAreaInset(edge:.bottom) {
                VStack(alignment:.leading,spacing:10) {
                    Text("OwnReason · 主见").font(.headline)
                    Label("仅保存在本机",systemImage:"lock").foregroundStyle(.secondary).font(.caption)
                    Button(model.state.paused ? "恢复收录":"暂停收录") {
                        model.toggle("paused", !model.state.paused)
                    }.disabled(!model.ready)
                }.padding()
            }.navigationSplitViewColumnWidth(min:150,ideal:170,max:230)
        } detail: {
            VStack(alignment:.leading,spacing:0) {
                if !model.error.isEmpty {
                    HStack {
                        Text(model.error)
                        Spacer()
                        if model.ready { Button("知道了") { model.error = "" } }
                    }.padding(12).background(Color.orange.opacity(0.12))
                }
                if model.state.paused {
                    Text("已暂停所有来源").foregroundStyle(.secondary).padding(.horizontal,24).padding(.top,8)
                }
                if model.section == "每日回顾" { ReviewView(model:model,weekly:false) }
                else if model.section == "每周报告" { ReviewView(model:model,weekly:true) }
                else if model.section == "来源" { connections }
                else if model.section == "数据与设置" { settings }
                else { timeline }
            }.disabled(!model.ready).navigationTitle(model.section ?? "OwnReason")
        }
        .sheet(item:$model.editor) { draft in ReviewEditor(model:model,draft:draft) }
        .alert("删除这条记录及其理由？",isPresented:Binding(get:{model.removal != nil},set:{if !$0 { model.removal = nil }}),presenting:model.removal) { item in
            Button("删除",role:.destructive) { model.change(["op":"delete","id":item.id,"source":item.source]) }
            Button("取消",role:.cancel) {}
        }
        .alert("撤销这份浏览器授权？",isPresented:Binding(get:{model.revoke != nil},set:{if !$0 { model.revoke = nil }}),presenting:model.revoke) { device in
            Button("撤销",role:.destructive) { model.change(["op":"revoke","pk":device.pk]) }
            Button("取消",role:.cancel) {}
        } message: { _ in Text("已有记录保留。重新连接需要在这台 Mac 上确认。") }
    }

    private var timeline: some View {
        let rows = visible
        return VStack(alignment:.leading,spacing:16) {
            HStack {
                DatePicker("日期",selection:$model.day,displayedComponents:.date).labelsHidden()
                Button("今天") { model.day = Date() }
                Spacer()
                Picker("来源",selection:$model.filter) {
                    Text("全部来源").tag("")
                    ForEach(labels.keys.sorted(),id:\.self) { name in Text(labels[name] ?? "").tag(name) }
                }.labelsHidden().frame(width:120)
            }
            TextField("搜索当天的文字",text:$model.query).textFieldStyle(.roundedBorder)
            if rows.isEmpty {
                Spacer()
                VStack(spacing:12) {
                    Image(systemName:"text.line.first.and.arrowtriangle.forward").font(.system(size:28)).foregroundStyle(brand)
                    Text(model.query.isEmpty ? "这一天还没有记录" : "没有匹配的文字").font(.title3)
                    if model.state.devices.isEmpty && !model.state.codex {
                        Text("在「来源」里选择要收录的应用，之后发送的文字会出现在这里。").foregroundStyle(.secondary)
                        Button("设置收录来源") { model.section = "来源" }.buttonStyle(.borderedProminent)
                    }
                }.frame(maxWidth:.infinity)
                Spacer()
            } else {
                Text("\(rows.count) 条记录").font(.caption).foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:14) {
                        ForEach(rows,id:\.timeKey) { item in
                            Divider()
                            HStack(alignment:.firstTextBaseline,spacing:16) {
                                Text(item.date,style:.time).monospacedDigit().foregroundStyle(.secondary)
                                VStack(alignment:.leading,spacing:6) {
                                    Text(labels[item.source] ?? "").font(.headline).foregroundStyle(brand)
                                    Text(item.text).textSelection(.enabled).lineSpacing(4).fixedSize(horizontal:false,vertical:true)
                                }
                                Spacer()
                                Button { model.removal = item } label:{Image(systemName:"trash")}.buttonStyle(.borderless).help("删除")
                            }
                        }
                    }
                }
            }
        }.padding(24)
    }

    private var connections: some View {
        Form {
            NativeSettings(native:model.native)
            Section("网页连接器 · 可选") {
                Text("只有收录 Edge 标签页时才需要扩展。在扩展中选好网站后，点「连接这台 Mac」并核对号码。")
                Button(model.connected ? "重新安装 Edge 连接器" : "安装 Edge 连接器") { model.register() }
                ForEach(model.state.devices,id:\.pk) { device in
                    HStack {
                        VStack(alignment:.leading,spacing:5) {
                            Text("Edge · \(device.pk.suffix(8))")
                            Text(device.scope.compactMap { labels[$0] }.joined(separator:"、")).foregroundStyle(.secondary)
                            Text("最近连接 \(Date(timeIntervalSince1970:device.last).formatted())").font(.caption)
                        }
                        Spacer()
                        Button("撤销") { model.revoke = device }
                    }
                }
            }
            Section {
                ForEach(webIDs, id: \.self) { source in
                    let approved = model.state.devices.contains { $0.scope.contains(source) }
                    let blocked = model.state.blocked.contains(source)
                    HStack {
                        Text(labels[source] ?? source)
                        Spacer()
                        Text(!approved ? "请在扩展授权" : blocked ? "已在 Mac 关闭" : "已允许")
                            .font(.caption).foregroundStyle(.secondary)
                        Toggle(labels[source] ?? source, isOn:Binding(
                            get:{ approved && !blocked },
                            set:{ model.change(["op":"site", "source":source, "enabled":$0]) }
                        )).labelsHidden().toggleStyle(.switch).disabled(!approved)
                    }
                }
            } header: { Text("网页应用") }
            footer: { Text("先在 Edge 里选择网站并连接。这里可以单独停止接收某个网站的文字，适用于这台 Mac 上所有已连接的浏览器。") }
            Section("Codex") {
                Toggle("只接收我提交的文字",isOn:Binding(get:{model.state.codex},set:{model.toggle("codex",$0)}))
                Text("需要在 Codex 中启用 UserPromptSubmit Hook，并审查其权限。以下配置可合并到现有 hooks.json。").foregroundStyle(.secondary)
                Text(hook).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                Button("复制配置") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(hook,forType:.string)
                }
            }
        }.formStyle(.grouped)
    }

    private var hook: String {
        let command = "'" + bridgePath.replacingOccurrences(of:"'",with:"'\\''") + "' --codex"
        let config: Object = ["hooks":["UserPromptSubmit":[["hooks":[["type":"command","command":command,"timeout":3]]]]]]
        return (try? String(decoding:JSONSerialization.data(withJSONObject:config,options:.withoutEscapingSlashes),as:UTF8.self)) ?? ""
    }

    private var settings: some View {
        Form {
            Section("后台运行") {
                Toggle("登录 Mac 时启动 OwnReason",isOn:Binding(get:{model.startup},set:{model.login($0)}))
                Text("关闭窗口后仍会接收已授权的文字。完全退出后停止收录。").foregroundStyle(.secondary)
            }
            Section("本机记录库") {
                Text("记录在本机加密保存。备份只包含记录，不包含浏览器授权。请将恢复密钥与备份分开保管。")
                HStack {
                    Button("创建加密备份") { model.backup() }
                    Button("从备份恢复") { model.restore(legacy:false) }
                }
            }
            Section("旧版记录") {
                Text("浏览器历史请在扩展的「查看记录」中导入。旧桌面工作台的记录可选择 .data/review.json 导入。")
                Button("选择旧工作台文件") { model.restore(legacy:true) }
            }
        }.formStyle(.grouped)
    }
}
extension Entry { var timeKey: String { source + ":" + id } }

private struct NativeSettings: View {
    @ObservedObject var native:DesktopSources
    var body: some View {
        Section("独立 Mac 客户端 · 试用") {
            Text("只检查所选应用的前台对话。须能辨认发送后的本人消息，无法确认时跳过。各客户端版本需要分别验证。").foregroundStyle(.secondary)
            if !native.access {
                Button("打开系统辅助功能设置") { native.requestAccess() }
                Text("请只为 OwnReason 开启辅助功能。没有此权限时客户端不收录，网页和 Codex 不受影响。").font(.caption)
            }
            ForEach(webIDs,id:\.self) { id in
                Toggle(isOn:Binding(get:{ native.apps[id] != nil }, set:{ native.select(id,enabled:$0) })) {
                    Text(webLabels[id] ?? id)
                    if let grant = native.apps[id] {
                        Text(native.access ? grant.path : "等待辅助功能授权").font(.caption)
                    }
                }
            }
            if !native.note.isEmpty { Text(native.note).foregroundStyle(.secondary) }
        }
    }
}
