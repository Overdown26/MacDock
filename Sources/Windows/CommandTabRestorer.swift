import AppKit

/// macOS' Command+Tab activates an app but leaves its windows minimized. When the chosen app
/// has nothing else to show, MacDock brings a minimized window back.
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
        } else if sequence.flagsChanged(command: command) {
            // Give macOS a moment to activate the chosen app
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.restoreIfNothingShows() }
        }
    }

    private func restoreIfNothingShows() {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let windows = WindowManager.shared.getWindows(for: app)
        guard !windows.isEmpty, windows.allSatisfy({ $0.isMinimized }), let window = windows.first else { return }
        WindowManager.shared.restore(window: window.axElement, app: app)
    }
}
