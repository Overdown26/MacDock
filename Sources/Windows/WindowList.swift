import AppKit
import ApplicationServices

/// A window offered by the switcher
struct SwitchableWindow: Identifiable {
    let id: CGWindowID
    let title: String
    let element: AXUIElement
    let app: NSRunningApplication
    let isMinimized: Bool
}

enum WindowList {
    /// Every window of every regular app, most recently used first: the on-screen stacking
    /// order, then minimized and hidden windows. Apps are queried in parallel with a short
    /// timeout so that a busy app cannot delay the switcher.
    static func current() -> [SwitchableWindow] {
        let ownPid = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ownPid
        }
        let lock = NSLock()
        var found: [SwitchableWindow] = []
        DispatchQueue.concurrentPerform(iterations: apps.count) { index in
            let windows = windows(of: apps[index])
            lock.lock(); found.append(contentsOf: windows); lock.unlock()
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let onScreen = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        var rank: [CGWindowID: Int] = [:]
        for (position, info) in onScreen.enumerated() {
            if let id = info[kCGWindowNumber as String] as? CGWindowID { rank[id] = position }
        }
        return found.sorted {
            let a = rank[$0.id] ?? Int.max, b = rank[$1.id] ?? Int.max
            return a != b ? a < b : $0.id > $1.id
        }
    }

    private static func windows(of app: NSRunningApplication) -> [SwitchableWindow] {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.15)
        guard let list = value(element, kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        return list.compactMap { window in
            AXUIElementSetMessagingTimeout(window, 0.15)
            let subrole = value(window, kAXSubroleAttribute) as? String
            let minimized = (value(window, kAXMinimizedAttribute) as? Bool) ?? false
            // Minimized windows sometimes report a dialog subrole
            guard minimized || subrole == kAXStandardWindowSubrole as String
                    || subrole == kAXDialogSubrole as String else { return nil }
            var id: CGWindowID = 0
            _ = _AXUIElementGetWindow(window, &id)
            guard id != 0 else { return nil }
            let title = (value(window, kAXTitleAttribute) as? String) ?? ""
            return SwitchableWindow(id: id, title: title.isEmpty ? (app.localizedName ?? "") : title,
                                    element: window, app: app, isMinimized: minimized)
        }
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }
}
