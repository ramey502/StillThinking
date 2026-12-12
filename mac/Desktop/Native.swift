import AppKit
import ApplicationServices
import Foundation
import UniformTypeIdentifiers

// Text is requested only for a new, explicitly user-authored accessibility node.
// The editor contributes a length, never its AXValue. No keyboard or clipboard APIs.
struct SentTransition {
    private var before: Set<Int>?
    private var size = 0
    private var until = Date.distantPast
    mutating func update(length: Int, bubbles: [Int], now: Date = .now) -> Int? {
        guard length >= 0, length <= 40000 else { self = Self(); return nil }
        if length > 0 {
            before = Set(bubbles)
            size = length
            until = now.addingTimeInterval(4)
            return nil
        }
        guard let initial = before, now < until else { self = Self(); return nil }
        let new = bubbles.filter { !initial.contains($0) }
        guard new.count == 1, new.last == bubbles.last, initial.isSubset(of:Set(bubbles)) else { return nil }
        before = nil
        return size
    }
}
struct DesktopGrant: Codable {
    let bundleID: String
    let path: String
}
private func ax<T>(_ e: AXUIElement, _ key: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(e,key as CFString,&value) == .success else { return nil }
    return value as? T
}
private func identity(_ e: AXUIElement) -> String {
    let identifier: String = ax(e,"AXIdentifier") ?? ""
    let dom: String = ax(e,"AXDOMIdentifier") ?? ""
    let classes: [String] = ax(e,"AXDOMClassList") ?? []
    return ([identifier,dom] + classes).joined(separator:" ").lowercased()
}
private func ownMessage(_ node: AXUIElement) -> Bool {
    let allowed = ["user-message","user_message","usermessage","message-user","user-message-item__text-content","user-message-text","chat-message-user","message-outgoing"]
    if identity(node).split(separator:" ").contains(where:{allowed.contains(String($0))}) { return true }
    let description: String = ax(node,"AXRoleDescription") ?? ""
    return ["你的消息","你发送的消息","用户消息","your message","user message"].contains(description.lowercased())
}
private func bubbleText(_ node: AXUIElement, depth: Int = 0) -> String? {
    guard depth <= 5 else { return nil }
    let role: String = ax(node,"AXRole") ?? ""
    if role == "AXStaticText" { return ax(node,"AXValue") }
    guard ["AXGroup","AXCell","AXRow","AXGenericElement"].contains(role) else { return nil }
    let nodes:[AXUIElement] = ax(node,"AXChildren") ?? []
    guard nodes.count <= 30 else { return nil }
    let parts = nodes.compactMap { bubbleText($0,depth:depth+1) }
    return parts.count == 1 ? parts[0] : nil
}
private func bubbles(_ root: AXUIElement) -> [AXUIElement]? {
    var stack = [root], items:[AXUIElement] = []
    let deadline = Date.now.addingTimeInterval(0.14)
    var visited = 0
    while let node = stack.popLast() {
        visited += 1
        if visited > 650 || Date.now > deadline { return nil }
        let role:String = ax(node,"AXRole") ?? ""
        if ["AXToolbar","AXButton","AXSheet","AXMenu","AXTextArea","AXTextField","AXSearchField","AXLink","AXOutline"].contains(role) { continue }
        if ownMessage(node) { items.append(node); continue }
        let children: [AXUIElement] = ax(node,"AXChildren") ?? []
        stack.append(contentsOf:children.reversed())
    }
    return items
}

// Owned exclusively by DesktopSources' serial utility queue.
private final class DesktopReader: @unchecked Sendable {
    private var transition = SentTransition()
    private var context = ""
    private var armed = false

    func reset() {
        transition = SentTransition()
        context = ""
        armed = false
    }
    func sample(pid: pid_t, source: String) -> (String,String?) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.12)
        guard let window: AXUIElement = ax(app,"AXFocusedWindow"),
              let field: AXUIElement = ax(app,"AXFocusedUIElement") else {
            reset(); return ("等待对话输入框",nil)
        }
        let key = "\(pid):\(CFHash(window)):\(CFHash(field)):\(source)"
        if key != context { reset(); context = key }
        let role: String = ax(field,"AXRole") ?? ""
        let subrole: String = ax(field,"AXSubrole") ?? ""
        let meta = identity(field)
        guard role == "AXTextArea", !subrole.lowercased().contains("secure"),
              !["search","login","password","feedback","title","rename"].contains(where:meta.contains),
              let n: Int = ax(field,"AXNumberOfCharacters") else {
            reset(); return ("等待可识别的对话输入框",nil)
        }
        if n == 0 && !armed { return ("等待发送",nil) }
        guard let list = bubbles(window) else { reset(); return ("消息区域暂不可识别",nil) }
        if n > 0 { armed = true }
        guard let length = transition.update(length:n,bubbles:list.map { Int(bitPattern:CFHash($0)) }) else {
            return (n > 0 ? "等待发送" : "等待明确的用户消息标记",nil)
        }
        armed = false
        guard let last = list.last, let text = bubbleText(last),
              !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, text.utf16.count == length else {
            return ("无法确认发送，已跳过",nil)
        }
        return ("已确认发送",text)
    }
}

@MainActor final class DesktopSources: ObservableObject {
    @Published var apps: [String:DesktopGrant] = [:]
    @Published var access = AXIsProcessTrusted()
    @Published var note = ""
    private let reader = DesktopReader()
    private let queue = DispatchQueue(label:"com.zhiduo.native",qos:.utility)
    private var inFlight = false
    private var generation = 0
    private var observing: String?
    private var timer:Timer?
    private let storage = "selectedNativeApps"
    private let names = ["chatgpt":["chatgpt"],"claude":["claude"],"deepseek":["deepseek","深度求索"],"doubao":["豆包","doubao"],"kimi":["kimi","月之暗面"],"qianwen":["千问","通义","qianwen","qwen"],"yuanbao":["腾讯元宝","元宝","yuanbao"],"zhipu":["智谱清言","chatglm","agentmore"],"zai":["z.ai","zai"]]
    private weak var parent:Model?

    func start(_ parent: Model) {
        self.parent = parent
        if let data=UserDefaults.standard.data(forKey:storage),
           let saved=try? JSONDecoder().decode([String:DesktopGrant].self,from:data) {
            apps = saved.filter { webIDs.contains($0.key) }
        }
        timer = Timer.scheduledTimer(withTimeInterval:0.45,repeats:true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    func requestAccess() {
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    func select(_ id:String, enabled:Bool) {
        var chosen: DesktopGrant?
        if enabled {
            let panel = NSOpenPanel()
            panel.directoryURL = URL(fileURLWithPath:"/Applications")
            panel.allowedContentTypes = [.application]
            panel.title = "请选择 \(labels[id] ?? "") 的 Mac 应用"
            panel.message = "仅在此前台应用中检查对话框字符数和新出现的本人消息。无法确认发送时跳过。"
            guard panel.runModal() == .OK, let url=panel.url?.resolvingSymlinksInPath(), let bundle=Bundle(url:url),
                  let identifier=bundle.bundleIdentifier else { return }
            let name=url.deletingPathExtension().lastPathComponent.lowercased()
            guard names[id]?.contains(name)==true,
                  !apps.values.contains(where:{$0.bundleID==identifier}) else { note="应用名称不匹配或已选择过。";return }
            chosen = DesktopGrant(bundleID:identifier,path:url.path)
        }
        do {
            _ = try invoke(["op":"native-grant","source":"mac-"+id,"enabled":enabled])
            apps[id] = chosen
            UserDefaults.standard.set(try JSONEncoder().encode(apps),forKey:storage)
            invalidate()
            note = enabled ? "请切换到已选客户端，正常输入并发送文字。" : "已关闭此客户端。"
        } catch { note = "未能更改授权。" }
    }
    func invalidate() {
        generation += 1
        observing = nil
        queue.async { [reader] in reader.reset() }
    }
    func tick() {
        guard !inFlight else { return }
        access = AXIsProcessTrusted()
        guard access, !apps.isEmpty, parent?.ready==true,parent?.state.paused==false,
              let app=NSWorkspace.shared.frontmostApplication, let path=app.bundleURL?.resolvingSymlinksInPath().path,
              let source=apps.first(where:{$0.value.bundleID==app.bundleIdentifier && $0.value.path==path})?.key else {
            if observing != nil { invalidate() }
            return
        }
        let pid=app.processIdentifier, epoch=generation
        observing=source
        inFlight=true
        queue.async { [reader, weak self] in
            let (state,text)=reader.sample(pid:pid,source:source)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inFlight=false
                guard self.generation==epoch, self.apps[source]?.path==path, self.parent?.state.paused==false,
                      NSWorkspace.shared.frontmostApplication?.processIdentifier==pid, AXIsProcessTrusted() else { self.invalidate();return }
                self.note=(labels[source] ?? source)+" · "+state
                if let text { self.parent?.change(["op":"native","source":"mac-"+source,"text":text]) }
            }
        }
    }
}
