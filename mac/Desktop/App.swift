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
    @State private var pane = 0
    var body: some View {
        VStack(spacing:0) {
            if !model.error.isEmpty && !model.showSettings { message }
            ReviewView(model:model).disabled(!model.ready)
        }
        .navigationTitle("OwnReason")
        .toolbar {
            ToolbarItemGroup(placement:.primaryAction) {
                Button(model.state.paused ? "恢复收录" : "暂停收录") {
                    model.toggle("paused", !model.state.paused)
                }.disabled(!model.ready)
                Button("设置") { model.showSettings = true }.keyboardShortcut(",").disabled(!model.ready)
            }
        }
        .sheet(isPresented:$model.showSettings) {
            VStack(spacing:0) {
                HStack {
                    Picker("设置",selection:$pane) {
                        Text("收录来源").tag(0)
                        Text("数据与启动").tag(1)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:240)
                    Spacer()
                    Button("完成") { model.showSettings = false }.keyboardShortcut(.cancelAction)
                }.padding(18)
                if !model.error.isEmpty { message }
                if pane == 0 { connections } else { settings }
            }.frame(width:610,height:510)
            .alert("撤销这份浏览器授权？",isPresented:Binding(get:{model.revoke != nil},set:{if !$0 { model.revoke = nil }}),presenting:model.revoke) { device in
                Button("撤销",role:.destructive) { model.change(["op":"revoke","pk":device.pk]) }
                Button("取消",role:.cancel) {}
            } message: { _ in Text("已有记录保留。重新连接需要在这台 Mac 上确认。") }
        }
        .sheet(item:$model.editor) { draft in ReviewEditor(model:model,draft:draft) }
        .alert("删除这条记录及其理由？",isPresented:Binding(get:{model.removal != nil},set:{if !$0 { model.removal = nil }}),presenting:model.removal) { item in
            Button("删除",role:.destructive) { model.change(["op":"delete","id":item.id,"source":item.source]) }
            Button("取消",role:.cancel) {}
        }
    }

    private var message: some View {
        HStack {
            Text(model.error)
            Spacer()
            if model.ready { Button("知道了") { model.error = "" } }
        }.padding(12).background(Color.orange.opacity(0.12))
    }

    private var connections: some View {
        Form {
            Section("Edge 网页") {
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
            if !model.state.devices.isEmpty {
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
            }
            Section("Codex") {
                Toggle("只接收我提交的文字",isOn:Binding(get:{model.state.codex},set:{model.toggle("codex",$0)}))
                if model.state.codex {
                    Text("需要在 Codex 中启用 UserPromptSubmit Hook，并审查其权限。以下配置可合并到现有 hooks.json。").foregroundStyle(.secondary)
                    Text(hook).font(.system(.caption,design:.monospaced)).textSelection(.enabled)
                    Button("复制配置") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(hook,forType:.string)
                    }
                }
            }
            NativeSettings(native:model.native)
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
        Section("Mac 客户端（试验功能）") {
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
