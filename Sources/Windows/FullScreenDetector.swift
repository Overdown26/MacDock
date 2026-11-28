import AppKit
import ApplicationServices

/// Whether a display is showing an app in full screen, so the taskbar must get out of the way
enum FullScreenDetector {
    /// A window on screen, in Accessibility coordinates
    struct Window {
        let id: CGWindowID
        let pid: pid_t
        let bounds: CGRect
    }

    /// Covers the whole display, menu bar area included (games, some video players)
    static func coversDisplay(_ window: CGRect, _ screen: CGRect) -> Bool {
        WindowGeometry.matches(window, screen, tolerance: 1)
    }

    /// Tall and reaching the bottom edge, where the taskbar would be: it may be a full screen
    /// window (also one half of a Split View) or just a large one, which Accessibility tells apart
    static func mayBeFullScreen(_ window: CGRect, _ screen: CGRect) -> Bool {
        let visible = window.intersection(screen)
        return !visible.isNull && visible.maxY >= screen.maxY - 1 && visible.height >= screen.height * 0.8
            && visible.width >= screen.width * 0.25
    }

    /// Safe to call off the main thread. `screen` is in Accessibility coordinates.
    static func isFullScreen(_ screen: CGRect, display: CGDirectDisplayID) -> Bool {
        // What macOS itself says comes first; the windows cover what it does not count
        // (games and players that fill the screen without a Space of their own)
        if LastWindow.showsFullScreenSpace(display) { return true }
        let candidates = onScreenWindows().filter { mayBeFullScreen($0.bounds, screen) }
        if candidates.contains(where: { coversDisplay($0.bounds, screen) }) { return true }
        return Dictionary(grouping: candidates, by: \.pid).contains { pid, windows in
            let ids = Set(windows.map(\.id))
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.2)
            var list: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success,
                  let elements = list as? [AXUIElement] else { return false }
            return elements.contains { element in
                var id: CGWindowID = 0
                _ = _AXUIElementGetWindow(element, &id)
                var value: CFTypeRef?
                AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &value)
                return ids.contains(id) && (value as? Bool) == true
            }
        }
    }

    /// Normal windows of regular apps, never MacDock's own
    private static func onScreenWindows() -> [Window] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        let ownPid = ProcessInfo.processInfo.processIdentifier
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPid,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
            else { return nil }
            return Window(id: id, pid: pid, bounds: bounds)
        }
    }
}
