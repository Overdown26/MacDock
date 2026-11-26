import AppKit
import ApplicationServices

/// The yellow button, without animation: when the window is the only one the app is showing,
/// the click is turned into hiding the app. With more windows showing, the system minimizes
/// that one as usual.
///
/// Command+M is left alone: several applications use it for something else.
final class MinimizeButtonWatcher {
    static let shared = MinimizeButtonWatcher()

    private let queue = DispatchQueue(label: "com.macdock.minimize-button", qos: .userInteractive)
    private lazy var detector = TitleBarDetector(engine: WindowEngine.shared)

    private let lock = NSLock()
    private var press: (number: Int, point: CGPoint, app: NSRunningApplication?)?
    private var presses = 0

    private lazy var tap = EventTap(types: [.leftMouseDown, .leftMouseUp]) { [weak self] type, event in
        self?.observe(type, event)
        return false
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func observe(_ type: CGEventType, _ event: CGEvent) {
        let point = event.location
        lock.lock(); defer { lock.unlock() }
        if type == .leftMouseDown {
            presses += 1
            let number = presses
            press = (number, point, nil)
            guard WindowManager.instantMinimize else { return }
            queue.async { // the tap never waits for Accessibility
                guard let app = self.appToHide(at: point) else { return }
                self.lock.lock()
                if self.press?.number == number { self.press?.app = app }
                self.lock.unlock()
            }
        } else if let current = press {
            press = nil
            guard let app = current.app, hypot(point.x - current.point.x, point.y - current.point.y) < 8 else { return }
            // Released away from the button, so the app cancels its own minimize
            event.location = CGPoint(x: point.x, y: point.y + 60)
            DispatchQueue.main.async { app.hide() }
        }
    }

    /// The app whose minimize button is under the point, if hiding it equals minimizing
    private func appToHide(at point: CGPoint) -> NSRunningApplication? {
        guard !detector.isOnOwnWindow(point) else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.2)
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &found) == .success,
              let element = found else { return nil }
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard (subrole as? String) == (kAXMinimizeButtonSubrole as String) else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
              WindowManager.shared.showingWindows(of: app) == 1 else { return nil }
        return app
    }
}
