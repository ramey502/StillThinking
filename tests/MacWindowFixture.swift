// A standalone test window. Never inspects any third-party application.
import AppKit
import ApplicationServices

@main
struct WindowFixture {
    @MainActor static func main() throws {
        let dir = URL(fileURLWithPath:"/private/tmp").appendingPathComponent("stillthinking-window-" + UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        _ = try invoke(["op":"start","dir":dir.path,"key":String(repeating:"9a",count:32)])
        _ = try invoke(["op":"native-grant","source":"mac-chatgpt","enabled":true])
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:420,height:190),
                              styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title = "StillThinking · 模拟原生对话测试"
        let editor = NSTextView(frame:NSRect(x:18,y:12,width:384,height:56))
        editor.setAccessibilityIdentifier("chat-composer")
        window.contentView?.addSubview(editor)
        let bubble = NSTextField(labelWithString:"StillThinking原生窗口测试")
        bubble.setAccessibilityIdentifier("user-message")
        bubble.frame = NSRect(x:20,y:118,width:370,height:30)
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
        window.makeFirstResponder(editor)
        let pid = getpid()
        let reader = DesktopReader()
        DispatchQueue.global().async {
            Thread.sleep(forTimeInterval:1.2)
            let baseline = reader.sample(pid:pid,source:"test")
            DispatchQueue.main.sync { editor.string = "StillThinking原生窗口测试" }
            Thread.sleep(forTimeInterval:0.6)
            let draft = reader.sample(pid:pid,source:"test")
            DispatchQueue.main.sync {
                editor.string = ""
                window.contentView?.addSubview(bubble)
            }
            Thread.sleep(forTimeInterval:0.6)
            let sent = reader.sample(pid:pid,source:"test")
            let again = reader.sample(pid:pid,source:"test")
            let saved = [baseline,draft,sent,again].compactMap { $0.1 }
            for text in saved {
                _ = try? invoke(["op":"native","source":"mac-chatgpt","text":text])
            }
            let state = try? invoke(["op":"state"])
            let entries = state?["entries"] as? [Object]
            let dbOK = entries?.count == 1 && entries?.first?["text"] as? String == "StillThinking原生窗口测试" && entries?.first?["source"] as? String == "mac-chatgpt"
            print("Synthetic native entry in isolated encrypted database:",dbOK)
            try? FileManager.default.removeItem(at:dir)
            let result = dbOK && baseline.1 == nil && draft.1 == nil && sent.1 == "StillThinking原生窗口测试" && again.1 == nil
            print("Self-window AX",baseline.0,draft.0,sent.0,again.0,"exactly one:",result)
            fflush(stdout)
            exit(result ? 0 : 1)
        }
        app.run()
    }
}
