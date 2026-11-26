import AppKit
import ApplicationServices
import os

/// Quits an app when the user closes its last window, as on Windows.
///
/// Only an action of the user starts it: the red button, Command+W, closing from MacDock, or a
/// click in a top corner of a window (apps without a frame draw their own close button there).
/// In every case nothing happens unless the app is left without windows.
/// The app is asked to quit normally, so it can still ask to save or refuse.
final class QuitOnClose {
    static let shared = QuitOnClose()

    private static let enabledKey = "quitOnLastWindowClose"
    private static let keepKey = "keepRunningApps"

    /// Never quit. Finder cannot be; Claude would interrupt work in progress
    static let alwaysKept: Set<String> = ["com.apple.finder", "com.apple.dock", "com.anthropic.claudefordesktop"]

    private let log = Logger(subsystem: "com.macdock.app", category: "quit")
    private let queue = DispatchQueue(label: "com.macdock.quit-on-close", qos: .userInitiated)
    private lazy var detector = TitleBarDetector(engine: WindowEngine.shared)

    private let lock = NSLock()
    /// Where a press on a close button started
    private var press: (number: Int, point: CGPoint, pid: pid_t?)?
    private var presses = 0

    private lazy var tap = EventTap(types: [.leftMouseDown, .leftMouseUp, .keyDown]) { [weak self] type, event in
        self?.observe(type, event)
        return false // only watches
    }

    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    /// Apps the user chose to keep running without windows
    var keptByUser: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.keepKey) ?? [])
    }

    func setKeepRunning(_ keep: Bool, bundleId: String) {
        var apps = keptByUser
        if keep { apps.insert(bundleId) } else { apps.remove(bundleId) }
        UserDefaults.standard.set(apps.sorted(), forKey: Self.keepKey)
    }

    static func mayQuit(_ bundleId: String?, isRegular: Bool, isOwn: Bool, kept: Set<String>) -> Bool {
        guard let bundleId = bundleId, isRegular, !isOwn else { return false }
        return !alwaysKept.contains(bundleId) && !kept.contains(bundleId)
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func observe(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .keyDown:
            // Command+W, with or without Shift
            guard event.getIntegerValueField(.keyboardEventKeycode) == 13, event.flags.contains(.maskCommand),
                  !event.flags.contains(.maskControl), !event.flags.contains(.maskAlternate),
                  event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            DispatchQueue.main.async {
                if let app = NSWorkspace.shared.frontmostApplication { self.userClosed(app.processIdentifier) }
            }
        case .leftMouseDown:
            let point = event.location
            lock.lock(); presses += 1; let number = presses; press = (number, point, nil); lock.unlock()
            queue.async {
                guard let pid = self.closeButtonOwner(at: point) ?? self.cornerOwner(at: point) else { return }
                self.lock.lock()
                if self.press?.number == number { self.press?.pid = pid }
                self.lock.unlock()
            }
        case .leftMouseUp:
            let point = event.location
            queue.async { // after the question asked on the way down
                self.lock.lock(); let press = self.press; self.press = nil; self.lock.unlock()
                guard let press = press, let pid = press.pid,
                      hypot(point.x - press.point.x, point.y - press.point.y) < 8 else { return }
                DispatchQueue.main.async { self.userClosed(pid) }
            }
        default:
            break
        }
    }

    private func closeButtonOwner(at point: CGPoint) -> pid_t? {
        // Asking about a point on our own windows would crash (see TitleBarDetector)
        guard !detector.isOnOwnWindow(point) else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &found) == .success,
              let element = found else { return nil }
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard (subrole as? String) == (kAXCloseButtonSubrole as String) else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    /// Where a close button can be: at either end of the top strip of a window
    static func isCloseCorner(_ point: CGPoint, of window: CGRect) -> Bool {
        window.contains(point) && point.y - window.minY < 60
            && (point.x - window.minX < 90 || window.maxX - point.x < 90)
    }

    /// The app whose frontmost window was pressed in one of its top corners
    private func cornerOwner(at point: CGPoint) -> pid_t? {
        guard !detector.isOnOwnWindow(point) else { return nil }
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary), bounds.contains(point) else { continue }
            // Only the window on top counts
            return Self.isCloseCorner(point, of: bounds) ? info[kCGWindowOwnerPID as String] as? pid_t : nil
        }
        return nil
    }

    /// Call on the main thread when the user closes a window of this app
    func userClosed(_ pid: pid_t) {
        guard isEnabled, let app = NSRunningApplication(processIdentifier: pid), mayQuit(app) else { return }
        // Two looks, a moment apart: closing animates, and some apps replace one window with another
        queue.asyncAfter(deadline: .now() + 0.8) {
            guard LastWindow.isGone(for: pid) else { return }
            self.queue.asyncAfter(deadline: .now() + 0.8) {
                guard LastWindow.isGone(for: pid) else { return }
                DispatchQueue.main.async {
                    guard !app.isTerminated, self.isEnabled, self.mayQuit(app) else { return }
                    self.log.notice("quitting \(app.bundleIdentifier ?? "?", privacy: .public): its last window was closed")
                    app.terminate()
                }
            }
        }
    }

    private func mayQuit(_ app: NSRunningApplication) -> Bool {
        Self.mayQuit(app.bundleIdentifier, isRegular: app.activationPolicy == .regular,
                     isOwn: app.processIdentifier == ProcessInfo.processInfo.processIdentifier, kept: keptByUser)
    }
}
