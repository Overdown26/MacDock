import AppKit
import os

/// macOS' Command+Tab activates an app but leaves its windows minimized. When the chosen app
/// has nothing else to show, MacDock brings a minimized window back.
///
/// A switch is recognised when Command is released and either Tab was pressed meanwhile or a
/// different app ended up in front (the system switcher may keep Tab to itself).
final class CommandTabRestorer {
    static let shared = CommandTabRestorer()

    /// Follows the keys of one use of the system switcher
    struct Sequence {
        private var tabbed = false

        private enum Key {
            static let tab: Int64 = 48, escape: Int64 = 53, quit: Int64 = 12, hide: Int64 = 4
        }

        mutating func keyDown(_ code: Int64, command: Bool) {
            guard command else { tabbed = false; return }
            if code == Key.tab {
                tabbed = true
            } else if code == Key.escape || code == Key.quit || code == Key.hide {
                tabbed = false // cancelled, or the app was quit or hidden from the switcher
            }
        }

        /// True once, when Command is released after switching
        mutating func flagsChanged(command: Bool) -> Bool {
            guard !command else { return false }
            defer { tabbed = false }
            return tabbed
        }
    }

    /// Only used on the tap thread
    private var sequence = Sequence()
    private var commandHeld = false
    /// Only used on the main thread
    private var frontBefore: pid_t = 0
    private let log = Logger(subsystem: "com.macdock.app", category: "cmdtab")

    private lazy var tap = EventTap(types: [.keyDown, .flagsChanged]) { [weak self] type, event in
        self?.observe(type, event)
        return false // the system switcher keeps working as usual
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func observe(_ type: CGEventType, _ event: CGEvent) {
        let command = event.flags.contains(.maskCommand)
        if type == .keyDown {
            sequence.keyDown(event.getIntegerValueField(.keyboardEventKeycode), command: command)
            return
        }
        let tabbed = sequence.flagsChanged(command: command)
        if command && !commandHeld {
            commandHeld = true
            DispatchQueue.main.async {
                self.frontBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            }
        } else if !command && commandHeld {
            commandHeld = false
            // Give macOS a moment to activate the chosen app, and look again if it is slow
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.check(tabbed: tabbed, retry: true) }
        }
    }

    private func check(tabbed: Bool, retry: Bool) {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let changed = app.processIdentifier != frontBefore
        if tabbed || changed {
            let minimized = WindowManager.shared.getWindows(for: app).filter { $0.isMinimized }
            let showing = Self.hasWindowOnScreen(app.processIdentifier)
            // Read with: /usr/bin/log show --last 10m --predicate 'subsystem == "com.macdock.app"'
            log.notice("switch to \(app.bundleIdentifier ?? "?", privacy: .public): tab \(tabbed), changed \(changed), on screen \(showing), minimized \(minimized.count)")
            if !showing, let window = minimized.first {
                WindowManager.shared.restore(window: window.axElement, app: app)
                return
            }
        }
        if retry {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { self.check(tabbed: tabbed, retry: false) }
        }
    }

    /// Asked of the window server: some apps keep invisible windows in their Accessibility list
    private static func hasWindowOnScreen(_ pid: pid_t) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { info in
            guard (info[kCGWindowOwnerPID as String] as? pid_t) == pid,
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary) else { return false }
            return bounds.width >= 200 && bounds.height >= 150
        }
    }
}
