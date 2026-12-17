import SwiftUI
import Security
import LocalAuthentication
import ServiceManagement
import CryptoKit

typealias Object = [String:Any]

@_silgen_name("zd_call") private func call(_ request: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>
@_silgen_name("zd_free") private func releaseReply(_ reply: UnsafeMutablePointer<CChar>)

enum Failure: Error { case unavailable }

func invoke(_ request: Object) throws -> Object {
    let data = try JSONSerialization.data(withJSONObject: request)
    let raw = String(decoding: data, as: UTF8.self).withCString { call($0) }
    defer { releaseReply(raw) }
    guard let response = try JSONSerialization.jsonObject(with: Data(String(cString: raw).utf8)) as? Object,
          response["error"] == nil else { throw Failure.unavailable }
    return response
}

private func databaseKey(create: Bool) throws -> String {
    let query: Object = [kSecClass as String:kSecClassGenericPassword,
                         kSecAttrService as String:"com.zhiduo.desktop",
                         kSecAttrAccount as String:"journal-v1"]
    var read = query
    read[kSecReturnData as String] = true
    var value: CFTypeRef?
    let status = SecItemCopyMatching(read as CFDictionary, &value)
    var data: Data
    if status == errSecSuccess, let existing = value as? Data {
        data = existing
    } else if status == errSecItemNotFound && create {
        data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.unavailable }
    } else { throw Failure.unavailable }
    guard data.count == 32 else { throw Failure.unavailable }
    return data.map { String(format:"%02x",$0) }.joined()
}

let webIDs = ["deepseek","doubao","chatgpt","claude","zhipu","kimi","qianwen","yuanbao","zai"]
let webLabels = ["deepseek":"DeepSeek","doubao":"豆包","chatgpt":"ChatGPT","claude":"Claude","zhipu":"智谱清言","kimi":"Kimi","qianwen":"千问","yuanbao":"腾讯元宝","zai":"Z.ai", "codex":"Codex", "journal":"手记"]
// Keep stored IDs stable. An app uses its own name, a browser record adds the channel.
let labels: [String:String] = {
    var names = webLabels
    for app in SubmissionApp.allCases { names[app.rawValue] = app.title }
    for id in webIDs {
        let name = webLabels[id] ?? id
        names["mac-" + id] = name
        names[id] = name + " 网页版"
    }
    return names
}()
let bridgePath = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/bridge").path
let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
let manifest = support.appendingPathComponent("Microsoft Edge/NativeMessagingHosts/com.zhiduo.edge.json")
let origin = "chrome-extension://cdeeigkfegjiipbcgdccgemcfbhbejop/"

struct Reflection: Decodable {
    let kind: String
    let note: String
}
struct Entry: Identifiable, Decodable {
    let id, source, time, text: String
    var timeKey: String { source + ":" + id }
    let reflection: Reflection?
    var conversation: String? = nil
    var date: Date { Self.format.date(from: time) ?? .distantPast }
    private static let format: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}
struct Device: Decodable {
    let pk: String
    let scope: [String]
    let last: TimeInterval
}
enum SubmissionApp: String, CaseIterable {
    case codex, workbuddy, harness = "deepseek-harness"

    var title: String {
        switch self {
        case .codex: return "Codex"
        case .workbuddy: return "WorkBuddy"
        case .harness: return "DeepSeek Harness"
        }
    }
    func enabled(_ state: Snapshot) -> Bool {
        switch self {
        case .codex: return state.codex
        case .workbuddy: return state.workbuddy
        case .harness: return state.harness
        }
    }
    var instructions: String {
        switch self {
        case .codex: return "合并到 ~/.codex/hooks.json，在 Codex 中审查并信任这条命令。"
        case .workbuddy: return "合并到 ~/.workbuddy/settings.json，保留其他设置，重启 WorkBuddy。"
        case .harness: return "需要支持本地插件的版本。将配置追加到桌面配置的 cordis.patch.yml，再重启 Harness。"
        }
    }
    func config(bridge: String = bridgePath) -> String {
        if self == .harness {
            let file = URL(fileURLWithPath:bridge).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Resources/deepseek-harness.mjs").path
            let path = file.replacingOccurrences(of:"'",with:"''")
            return "- insert:\n    - id: stillthinking\n      name: '\(path)'\n"
        }
        let command = "'" + bridge.replacingOccurrences(of:"'",with:"'\\''") + "' --" + rawValue
        let config: Object = ["hooks":["UserPromptSubmit":[["hooks":[["type":"command","command":command,"timeout":3]]]]]]
        return (try? String(decoding:JSONSerialization.data(withJSONObject:config,options:.withoutEscapingSlashes),as:UTF8.self)) ?? ""
    }
}

struct DeliveryReceipt: Decodable {
    let id: String
    let received: Date
    init(from decoder:Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        id = try pair.decode(String.self)
        received = Date(timeIntervalSince1970:try pair.decode(TimeInterval.self))
    }
}

struct Snapshot: Decodable {
    var receipts: [String:DeliveryReceipt]?
    var paused = false, codex = false, workbuddy = false, harness = false
    var version = 0
    var blocked: [String] = []
    var devices: [Device] = []
    var approvedSites: [String] {
        let scopes = Set(devices.flatMap(\.scope))
        return webIDs.filter(scopes.contains)
    }
    var entries: [Entry] = []
}

enum JournalSection: String, Hashable {
    case day = "每日回顾", week = "每周回顾", entries = "原话簿"
    case sources = "收录来源", data = "数据与启动"
}

@MainActor final class Model: ObservableObject {
    let native = DesktopSources()
    @Published var state = Snapshot()
    @Published var error = ""
    @Published var hostInstalled = false
    @Published var startup = SMAppService.mainApp.status == .enabled
    @Published var ready = false
    @Published var day = Date() {
        didSet { if !Calendar.current.isDate(day,inSameDayAs:oldValue) { dailyFocusID = nil } }
    }
    @Published var dailyFocusID:String?
    func openDay(_ date:Date, focus:String?) {
        day = date
        section = .day
        dailyFocusID = focus
    }
    @Published var filter = ""
    @Published var section: JournalSection? = .day {
        didSet {
            if section == .week { weekly = true }
            if section == .day { weekly = false }
        }
    }
    @Published var weekly = false
    private var lastDay = Date()
    @Published var reason = ""
    @Published var reviewError = ""
    @Published var judgment: Judgment = .unmarked
    @Published var editor: ReviewDraft? {
        didSet {
            reviewError = ""
            reason = editor?.entry.reflection?.note ?? ""
            judgment = editor?.entry.judgment ?? .unmarked
        }
    }
    @Published var query = ""
    @Published var removal: Entry?
    @Published var revoke: Device?
    var busy = false
    private var timer: Timer?

    #if SIDEBAR_TEST
    // Do not open the real journal or start any connectors in a UI fixture.
    init() { ready = true }
    #else
    init() {
        do {
            let dir = support.appendingPathComponent("Zhiduo")
            let fm = FileManager.default
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
            try fm.setAttributes([.posixPermissions:0o700], ofItemAtPath: dir.path)
            let key = try databaseKey(create: !fm.fileExists(atPath: dir.appendingPathComponent("journal.sqlite").path))
            _ = try invoke(["op":"start","dir":dir.path,"key":key])
            ready = true
            native.start(self)
            hostInstalled = (try? JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? Object)?["path"] as? String == bridgePath
            reload()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch { self.error = "无法打开加密记录库。请检查钥匙串权限，或确认 StillThinking 没有重复运行。" }
    }

    #endif

    func reload() {
        do {
            let data = try JSONSerialization.data(withJSONObject: invoke(["op":"state"]))
            state = try JSONDecoder().decode(Snapshot.self, from: data)
        } catch { self.error = "未能读取记录，请重新打开 StillThinking。" }
    }

    func tick() {
        let now = Date()
        if !Calendar.current.isDate(lastDay,inSameDayAs:now) {
            if Calendar.current.isDate(day,inSameDayAs:lastDay) { day = now }
            lastDay = now
        }
        guard !busy, let update = try? invoke(["op":"tick"]) else { return }
        if update["version"] as? Int != state.version { reload() }
        guard let pending = update["pending"] as? Object, let scope = pending["scope"] as? [String],
              let number = pending["code"] as? String, let id = pending["request"] as? String else { return }
        busy = true
        Task {
            defer { busy = false }
            let alert = NSAlert()
            alert.messageText = "允许 Edge 把已发送的文字存入 StillThinking？"
            let sites = scope.compactMap { webLabels[$0] }.joined(separator:"、")
            alert.informativeText = "核对号  \(number)\n\n请确认扩展显示相同号码。只接收来自 \(sites) 的文字。若不是你发起的连接，请取消。"
            alert.addButton(withTitle: "核对无误，继续")
            alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            var allow = false
            if alert.runModal() == .alertFirstButtonReturn {
                allow = (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication,
                        localizedReason:"允许当前 Edge 个人资料将已发送的文字存入 StillThinking")) == true
            }
            change(["op":"answer","request":id,"allow":allow])
        }
    }

    @discardableResult func change(_ request: Object) -> Bool {
        do { _ = try invoke(request); reload(); error = ""; return true }
        catch { self.error = "操作失败，请检查内容和连接状态。"; return false }
    }

    func toggle(_ name: String, _ value: Bool) {
        if name == "paused" { native.invalidate() }
        change(["op":"flag", "name":name, "on":value])
    }
    func register() {
        do {
            try FileManager.default.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories:true)
            var origins = [origin]
            #if LOCAL_EDGE
            origins.append("chrome-extension://gnghbpajnlhbhfpimkpnlmcldnkinlhc/")
            #endif
            let value: Object = ["name":"com.zhiduo.edge","description":"StillThinking 本机连接器","path":bridgePath,
                                 "type":"stdio","allowed_origins":origins]
            try JSONSerialization.data(withJSONObject:value,options:.prettyPrinted).write(to:manifest,options:.atomic)
            hostInstalled = true
            error = ""
        } catch { self.error = "无法安装 Edge 连接器，请检查当前应用所在位置及目录权限。" }
    }

    func login(_ enable: Bool) {
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            startup = SMAppService.mainApp.status == .enabled
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { self.error = "请在系统设置中检查登录项权限。" }
    }

    func backup() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "StillThinking-\(Date.now.formatted(.iso8601.year().month().day())).zd"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let result = try invoke(["op":"backup"])
            guard let key = result["key"] as? String, let archive = result["archive"] as? String else { throw Failure.unavailable }
            let alert = NSAlert()
            alert.messageText = "请单独保存这份备份的恢复密钥"
            alert.informativeText = "每份备份都有独立密钥。请将它保存在密码管理器里，丢失后无法恢复备份。"
            let field = NSTextField(string:key)
            field.isEditable = false
            field.isSelectable = true
            field.frame = NSRect(x:0,y:0,width:530,height:26)
            field.font = .monospacedSystemFont(ofSize:12,weight:.regular)
            alert.accessoryView = field
            alert.addButton(withTitle:"已保存密钥，写入备份")
            alert.addButton(withTitle:"取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            try Data(archive.utf8).write(to:url,options:.atomic)
            self.error = "加密备份已保存。"
        } catch { self.error = "备份未保存。" }
    }

    func restore(legacy: Bool) {
        let panel = NSOpenPanel()
        panel.showsHiddenFiles = legacy
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let alert = NSAlert()
            alert.messageText = legacy ? "从旧工作台导入文字？" : "合并备份中的文字？"
            alert.informativeText = "不会覆盖已有记录或导入设备权限。" + (legacy ? "旧文件会保留，请妥善保管。" : "请填写这份备份的恢复密钥。")
            let field = NSSecureTextField(frame:NSRect(x:0,y:0,width:320,height:24))
            if !legacy { alert.accessoryView = field }
            alert.addButton(withTitle:"导入")
            alert.addButton(withTitle:"取消")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            let data = try Data(contentsOf:url)
            let result: Object
            if legacy {
                guard let old = try JSONSerialization.jsonObject(with:data) as? Object, let rows = old["entries"] as? [Object] else { throw Failure.unavailable }
                result = try invoke(["op":"import","entries":rows])
            } else {
                result = try invoke(["op":"restore","archive":String(decoding:data,as:UTF8.self),"key":field.stringValue])
            }
            self.error = "已新增 \(result["count"] as? Int ?? 0) 条记录。"
            reload()
        } catch { self.error = "未导入，请核对文件与密钥。" }
    }
}
