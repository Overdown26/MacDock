import AppKit
import ApplicationServices

// Read-only questions to the window server (not public API): which Spaces hold a window,
// and which Spaces are showing.
@_silgen_name("CGSMainConnectionID") private func CGSMainConnectionID() -> Int32
@_silgen_name("CGSCopySpacesForWindows")
private func CGSCopySpacesForWindows(_ connection: Int32, _ mask: Int32, _ windows: CFArray) -> Unmanaged<CFArray>?

@_silgen_name("CGSCopyManagedDisplaySpaces")
private func CGSCopyManagedDisplaySpaces(_ connection: Int32) -> Unmanaged<CFArray>?

/// Whether an app has no window left anywhere: visible, minimized, hidden or on another Space.
/// When in doubt (the app does not answer) the answer is no.
enum LastWindow {
    static func isGone(for pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var list: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &list) == .success,
              let windows = list as? [AXUIElement] else { return false }
        // Sheets, save dialogs and panels count: anything the app still shows keeps it open
        guard windows.isEmpty else { return false }
        return !hasWindowOnAnySpace(pid)
    }

    /// Accessibility only lists the windows of the Spaces being shown, so a window may be
    /// waiting on another one. Closed windows kept in memory stay assigned to the Space they
    /// were on: on a showing Space, off screen and unknown to Accessibility means closed.
    private static func hasWindowOnAnySpace(_ pid: pid_t) -> Bool {
        let connection = CGSMainConnectionID()
        let showing = currentSpaces(connection)
        guard !showing.isEmpty else { return true } // cannot tell: keep the app
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.contains { info in
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.width >= 200, bounds.height >= 150 else { return false }
            if (info[kCGWindowIsOnscreen as String] as? Bool) == true { return true }
            let allSpaces: Int32 = 7
            let spaces = CGSCopySpacesForWindows(connection, allSpaces, [id] as CFArray)?
                .takeRetainedValue() as? [Int] ?? []
            return isElsewhere(spaces, showing: showing)
        }
    }

    /// On a Space, and none of its Spaces is showing
    static func isElsewhere(_ spaces: [Int], showing: Set<Int>) -> Bool {
        !spaces.isEmpty && showing.isDisjoint(with: spaces)
    }

    /// The Space showing on each display
    private static func currentSpaces(_ connection: Int32) -> Set<Int> {
        Set(displaySpaces(connection).compactMap { ($0["Current Space"] as? [String: Any])?["ManagedSpaceID"] as? Int })
    }

    private static func displaySpaces(_ connection: Int32) -> [[String: Any]] {
        CGSCopyManagedDisplaySpaces(connection)?.takeRetainedValue() as? [[String: Any]] ?? []
    }

    /// Whether the display is showing a full screen Space (an app, a video, a Split View)
    static func showsFullScreenSpace(_ display: CGDirectDisplayID) -> Bool {
        let uuid = CGDisplayCreateUUIDFromDisplayID(display).map {
            CFUUIDCreateString(nil, $0.takeRetainedValue()) as String
        }
        return isFullScreenSpace(displaySpaces(CGSMainConnectionID()), display: uuid)
    }

    static func isFullScreenSpace(_ displays: [[String: Any]], display uuid: String?) -> Bool {
        // With "Displays have separate Spaces" off there is a single entry named Main
        let entry = displays.first { ($0["Display Identifier"] as? String) == uuid }
            ?? (displays.count == 1 ? displays.first : nil)
        let fullScreenType = 4
        return ((entry?["Current Space"] as? [String: Any])?["type"] as? Int) == fullScreenType
    }
}
