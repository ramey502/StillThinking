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
            Journal(model:model).frame(minWidth:780,minHeight:475)
                .tint(brand)
                #if SIDEBAR_TEST
                .onAppear { SidebarFixture.run() }
                #endif
        }.defaultSize(width:960,height:640)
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
    @State private var columns = NavigationSplitViewVisibility.all
    var body: some View {
        NavigationSplitView(columnVisibility:$columns) {
            VStack(alignment:.leading,spacing:4) {
                destination(.day,"sun.max")
                destination(.week,"calendar")
                destination(.entries,"text.alignleft")
                Divider().padding(.vertical,8)
                destination(.sources,"link")
                destination(.data,"externaldrive")
                Spacer()
            }
            .padding(.horizontal,10).padding(.top,14)
            .frame(maxWidth:.infinity,alignment:.leading)
            .safeAreaInset(edge:.bottom) {
                VStack(alignment:.leading,spacing:11) {
                    Divider()
                    VStack(alignment:.leading,spacing:2) {
                        Text("OwnReason").font(.headline)
                        Text("AI 协作复盘").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(model.state.paused ? "恢复收录" : "暂停收录") {
                        model.toggle("paused", !model.state.paused)
                    }.disabled(!model.ready)
                }.padding(16).frame(maxWidth:.infinity,alignment:.leading)
            }
            .navigationSplitViewColumnWidth(min:155,ideal:184,max:235)
        } detail: {
            VStack(spacing:0) {
                if !model.error.isEmpty { message }
                if model.state.paused {
                    HStack {
                        Text("已暂停自动收录")
                        Spacer()
                        Button("恢复收录") { model.toggle("paused",false) }
                    }.padding(12).background(Color.orange.opacity(0.1))
                }
                Group {
                    switch model.section ?? .day {
                    case .sources: connections
                    case .data: settings
                    case .day, .week, .entries: ReviewView(model:model)
                    }
                }.disabled(!model.ready)
            }
            .navigationTitle((model.section ?? .day).rawValue)
        }
        .navigationSplitViewStyle(.balanced)
        .alert("撤销这份浏览器授权？",isPresented:Binding(get:{model.revoke != nil},set:{if !$0 { model.revoke = nil }}),presenting:model.revoke) { device in
            Button("撤销",role:.destructive) { model.change(["op":"revoke","pk":device.pk]) }
            Button("取消",role:.cancel) {}
        } message: { _ in Text("已有记录保留。重新连接时需要再次确认。") }
        .sheet(item:$model.editor) { draft in ReviewEditor(model:model,draft:draft) }
        .alert("删除这条记录及其理由？",isPresented:Binding(get:{model.removal != nil},set:{if !$0 { model.removal = nil }}),presenting:model.removal) { item in
            Button("删除",role:.destructive) { model.change(["op":"delete","id":item.id,"source":item.source]) }
            Button("取消",role:.cancel) {}
        }
    }

    private func destination(_ section:JournalSection,_ icon:String) -> some View {
        let selected = (model.section ?? .day) == section
        return Button {
            model.section = section
        } label: {
            HStack(spacing:9) {
                Image(systemName:icon).frame(width:18)
                Text(section.rawValue).fontWeight(selected ? .semibold : .regular)
            }
            .padding(.horizontal,10).frame(maxWidth:.infinity,minHeight:34,alignment:.leading)
            .foregroundStyle(selected ? brand : Color.primary)
            .background(selected ? brand.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
            Section("提交给 AI 的文字") {
                ForEach(SubmissionApp.allCases,id:\.rawValue) { app in
                    SubmissionSettings(model:model,app:app)
                }
            }
            WebSettings(model:model)
            NativeSettings(native:model.native,state:model.state)
        }.formStyle(.grouped)
    }

    private var settings: some View {
        Form {
            Section("后台运行") {
                Toggle("登录时启动 OwnReason",isOn:Binding(get:{model.startup},set:{model.login($0)}))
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

private struct RecentMessage: View {
    let state: Snapshot
    let source: String
    @State private var showing: String?

    var body: some View {
        if let latest = state.latestMessage(for:source) {
            let date = latest.received ?? latest.entry.date
            HStack(spacing:10) {
                Text(latest.received == nil ? "历史记录" : "自动收到")
                Text(date.formatted(.dateTime.month().day().hour().minute().second()))
                    .monospacedDigit()
                Button("核对原话") { showing = latest.entry.id }
                    .buttonStyle(.link)
                    .popover(isPresented:Binding(get:{ showing != nil },set:{ if !$0 { showing = nil } })) {
                        VStack(alignment:.leading,spacing:12) {
                            HStack {
                                Text(labels[source] ?? source).font(.headline)
                                Spacer()
                                Button("关闭") { showing = nil }.keyboardShortcut(.cancelAction)
                            }
                            if let item = state.entries.first(where:{ $0.source == source && $0.id == showing }) {
                                Text(item.date.formatted(.dateTime.year().month().day().hour().minute().second()))
                                    .foregroundStyle(.secondary)
                                ScrollView {
                                    Text(item.text).textSelection(.enabled).lineSpacing(4)
                                        .frame(maxWidth:.infinity,alignment:.leading)
                                }.frame(maxHeight:220)
                            } else { Text("这条原话已删除") }
                        }.padding(18).frame(width:390)
                    }
            }.font(.callout).foregroundStyle(.secondary)
        } else {
            Text("等待第一条消息").font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct SubmissionSettings: View {
    @ObservedObject var model: Model
    let app: SubmissionApp
    @State private var expanded = false
    @State private var copied = false

    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Toggle(app.title,isOn:Binding(get:{ app.enabled(model.state) },set:{ on in
                model.toggle(app.rawValue,on)
                expanded = on
                copied = false
            }))
            if app.enabled(model.state) {
                RecentMessage(state:model.state,source:app.rawValue)
                DisclosureGroup(isExpanded:$expanded) {
                    VStack(alignment:.leading,spacing:8) {
                        Text(app.instructions).fixedSize(horizontal:false,vertical:true)
                        Text(app.config()).font(.system(.caption,design:.monospaced))
                            .textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                        Button(copied ? "已复制" : "复制配置") {
                            NSPasteboard.general.clearContents()
                            copied = NSPasteboard.general.setString(app.config(),forType:.string)
                        }
                    }.padding(.vertical,6).frame(maxWidth:.infinity,alignment:.leading)
                } label: {
                    Text("接入步骤")
                }.font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

private struct NativeSettings: View {
    @ObservedObject var native:DesktopSources
    let state:Snapshot
    var body: some View {
        Section("其他应用") {
            Text("仅收录所选应用在前台发送的文字。识别仍在试验中，可能漏记。").foregroundStyle(.secondary)
            if !native.access {
                Button("打开系统辅助功能设置") { native.requestAccess() }
                Text("收录应用消息需要辅助功能权限。").font(.caption)
            }
            ForEach(webIDs,id:\.self) { id in
                Toggle(isOn:Binding(get:{ native.apps[id] != nil }, set:{ native.select(id,enabled:$0) })) {
                    Text(webLabels[id] ?? id)
                    if let grant = native.apps[id] {
                        Text(native.access ? grant.path : "等待辅助功能授权").font(.caption)
                    }
                }
                if native.apps[id] != nil { RecentMessage(state:state,source:"mac-" + id) }
            }
            if !native.note.isEmpty { Text(native.note).foregroundStyle(.secondary) }
        }
    }
}

private struct WebSettings: View {
    @ObservedObject var model: Model
    @State private var expanded = false

    var body: some View {
        Section {
            DisclosureGroup(isExpanded:$expanded) {
                VStack(alignment:.leading,spacing:12) {
                    if !model.hostInstalled || model.state.devices.isEmpty {
                        Text("需要 Edge 扩展。安装连接器后，在扩展中选择网站并连接 OwnReason。")
                            .foregroundStyle(.secondary)
                    }
                    Button(model.hostInstalled ? "重新安装 Edge 连接器" : "安装 Edge 连接器") {
                        model.register()
                    }
                    ForEach(model.state.devices,id:\.pk) { device in
                        HStack {
                            VStack(alignment:.leading,spacing:4) {
                                Text("Edge　\(device.pk.suffix(8))")
                                Text(device.scope.compactMap { webLabels[$0] }.joined(separator:"、"))
                                Text("最近连接 \(Date(timeIntervalSince1970:device.last).formatted())")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("撤销") { model.revoke = device }
                        }
                    }
                    if !model.state.devices.isEmpty {
                        Divider()
                        ForEach(model.state.approvedSites,id:\.self) { source in
                            Toggle(isOn:Binding(
                                get:{ !model.state.blocked.contains(source) },
                                set:{ model.change(["op":"site","source":source,"enabled":$0]) }
                            )) {
                                Text(webLabels[source] ?? source)
                            }.toggleStyle(.switch)
                            if !model.state.blocked.contains(source) {
                                RecentMessage(state:model.state,source:source)
                            }
                        }
                        Text("在扩展里添加网站。关闭网站会停止接收所有已配对浏览器中该站的消息。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.vertical,8).frame(maxWidth:.infinity,alignment:.leading)
            } label: {
                HStack {
                    Text("网页收录")
                    Spacer()
                    if model.state.devices.isEmpty {
                        Text(model.hostInstalled ? "等待 Edge 配对" : "未安装连接器").foregroundStyle(.secondary)
                    } else {
                        Text("已授权 \(model.state.approvedSites.count) 个网站").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
