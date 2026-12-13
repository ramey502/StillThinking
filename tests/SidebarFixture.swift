import SwiftUI

// Exercise the visible toolbar item, never call the split controller directly.
// Events are posted only to this fixture's NSApplication and window.
@MainActor enum SidebarFixture {
    static func run() {
        Task {
            let window: NSWindow = await waitFor("window toolbar") {
                NSApp.windows.first { $0.toolbar?.visibleItems?.isEmpty == false }
            }
            let split: NSSplitView = await waitFor("two columns") {
                guard let root = window.contentView else { return nil }
                return splitView(root)
            }
            let sidebar = split.arrangedSubviews[0]
            precondition(!split.isSubviewCollapsed(sidebar), "The sidebar must start open")
            for collapsed in [true, false] {
                let button: NSView = await waitFor("visible sidebar button") {
                    let item = window.toolbar?.visibleItems?.first {
                        $0.itemIdentifier == .toggleSidebar || $0.itemIdentifier.rawValue.hasSuffix(".toggleSidebar")
                    }
                    guard item?.isEnabled == true, let view = item?.view,
                          !view.bounds.isEmpty, view.window == window else { return nil }
                    return view
                }
                click(button, in:window)
                let _: Bool = await waitFor(collapsed ? "collapse" : "restore") {
                    split.isSubviewCollapsed(sidebar) == collapsed ? true : nil
                }
                // Let the system toolbar relocate before the next click.
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
            precondition(!split.isSubviewCollapsed(sidebar) && sidebar.frame.width > 0)
            print("Toolbar click collapsed and restored the sidebar")
            exit(0)
        }
    }

    private static func waitFor<T>(_ label:String, check:() -> T?) async -> T {
        for _ in 0..<80 {
            if let result = check() { return result }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        fatalError("Timed out waiting for " + label)
    }

    private static func splitView(_ view:NSView) -> NSSplitView? {
        if let split = view as? NSSplitView, split.arrangedSubviews.count == 2 { return split }
        for child in view.subviews {
            if let found = splitView(child) { return found }
        }
        return nil
    }

    private static func click(_ view:NSView, in window:NSWindow) {
        let center = NSPoint(x:view.bounds.midX, y:view.bounds.midY)
        let point = view.convert(center, to:nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with:type, location:point, modifierFlags:[],
                timestamp:ProcessInfo.processInfo.systemUptime, windowNumber:window.windowNumber,
                context:nil, eventNumber:1, clickCount:1, pressure:1)!
            NSApp.postEvent(event, atStart:false)
        }
    }
}
