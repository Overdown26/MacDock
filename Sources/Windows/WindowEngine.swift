import AppKit
import ApplicationServices

/// Transition used when MacDock places a window.
/// Set with: defaults write com.macdock.app animationProfile instant|fast|smooth
enum AnimationProfile: String {
    case instant, fast, smooth

    var milliseconds: Double {
        switch self {
        case .instant: return 0
        case .fast: return 100
        case .smooth: return 150
        }
    }

    static var current: AnimationProfile {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return .instant }
        let stored = UserDefaults.standard.string(forKey: "animationProfile") ?? ""
        return AnimationProfile(rawValue: stored) ?? .fast
    }
}

/// Maximize, snap and restore through Accessibility, remembering where each window was
final class WindowEngine {
    static let shared = WindowEngine()

    struct Placement {
        /// Frame to go back to
        let restore: CGRect
        /// Frame the window actually took (apps may constrain what was asked)
        let placed: CGRect
        let zone: SnapZone
    }

    /// Serial: window changes never overlap and never block the main thread
    let queue = DispatchQueue(label: "com.macdock.window-engine", qos: .userInteractive)

    private let lock = NSLock()
    private var placements: [CGWindowID: Placement] = [:]
    private var screenList: [ScreenArea] = []
    private let frameInterval = 1.0 / 60.0

    var screens: [ScreenArea] {
        lock.lock(); defer { lock.unlock() }
        return screenList
    }

    /// Call on the main thread at start and when displays change
    func updateScreens(taskbarHeight: CGFloat = 48) {
        guard let primary = NSScreen.screens.first else { return }
        let height = primary.frame.height
        let areas = NSScreen.screens.map {
            WindowGeometry.screenArea(
                frame: WindowGeometry.axRect(fromCocoa: $0.frame, primaryHeight: height),
                visibleFrame: WindowGeometry.axRect(fromCocoa: $0.visibleFrame, primaryHeight: height),
                taskbarHeight: taskbarHeight)
        }
        lock.lock(); screenList = areas; lock.unlock()
    }

    func placement(for id: CGWindowID) -> Placement? {
        lock.lock(); defer { lock.unlock() }
        return placements[id]
    }

    func forget(_ id: CGWindowID) {
        lock.lock(); placements[id] = nil; lock.unlock()
    }

    private func remember(_ placement: Placement, for id: CGWindowID) {
        lock.lock(); placements[id] = placement; lock.unlock()
    }

    // MARK: - Actions

    /// Maximize, or return to the exact previous frame if already maximized
    func toggleMaximize(_ window: AXUIElement, profile: AnimationProfile = .current) {
        queue.async {
            guard self.canResize(window), let current = self.frame(of: window),
                  let screen = WindowGeometry.screen(for: current, in: self.screens) else { return }
            let id = self.id(of: window)
            let previous = self.placement(for: id)
            let isPlacedMaximized = previous.map {
                $0.zone == .maximize && WindowGeometry.matches($0.placed, current)
            } ?? false

            if isPlacedMaximized || WindowGeometry.matches(current, screen.workArea) {
                let target = previous?.restore ?? WindowGeometry.defaultRestoredFrame(in: screen.workArea)
                self.apply(target, to: window, milliseconds: profile.milliseconds)
                self.forget(id)
            } else {
                self.place(window, id: id, from: current, zone: .maximize, on: screen, profile: profile)
            }
        }
    }

    /// For apps whose title bar cannot be read through Accessibility: the click is left to
    /// the app, and only if it starts its own zoom (it will not on a tab) we take over.
    /// `before` is the frame at the moment of the double-click.
    func replaceNativeZoom(_ window: AXUIElement, from before: CGRect, profile: AnimationProfile = .current) {
        queue.async {
            AXUIElementSetMessagingTimeout(window, 0.25)
            let deadline = CACurrentMediaTime() + 0.6 // the frame is reported once the app finishes
            var started = false
            while !started && CACurrentMediaTime() < deadline {
                usleep(4_000)
                if let now = self.frame(of: window) { started = !WindowGeometry.matches(now, before, tolerance: 0) }
            }
            guard started, let screen = WindowGeometry.screen(for: before, in: self.screens) else { return }
            let id = self.id(of: window)
            let previous = self.placement(for: id)
            let wasMaximized = (previous.map { $0.zone == .maximize && WindowGeometry.matches($0.placed, before) } ?? false)
                || WindowGeometry.matches(before, screen.workArea)
            let target = wasMaximized
                ? previous?.restore ?? WindowGeometry.defaultRestoredFrame(in: screen.workArea)
                : WindowGeometry.rect(for: .maximize, in: screen.workArea)
            // No transition of our own: the app's animation is already moving the window
            self.apply(target, to: window, milliseconds: 0)
            // The app's animation may keep writing for a moment
            let settle = CACurrentMediaTime() + 0.45
            while CACurrentMediaTime() < settle {
                usleep(16_000)
                if let now = self.frame(of: window), !WindowGeometry.matches(now, target) {
                    self.apply(target, to: window, milliseconds: 0)
                }
            }
            if wasMaximized {
                self.forget(id)
            } else {
                var restore = before
                if let previous = previous, WindowGeometry.matches(previous.placed, before) { restore = previous.restore }
                self.remember(Placement(restore: restore, placed: self.frame(of: window) ?? target, zone: .maximize), for: id)
            }
        }
    }

    /// Snap to a zone. `restoreFrame` is where the window was before the drag that snapped it.
    func snap(_ window: AXUIElement, to zone: SnapZone, on screen: ScreenArea,
              restoreFrame: CGRect? = nil, profile: AnimationProfile = .current) {
        queue.async {
            guard self.canResize(window), let current = self.frame(of: window) else { return }
            self.place(window, id: self.id(of: window), from: restoreFrame ?? current,
                       zone: zone, on: screen, profile: profile)
        }
    }

    private func place(_ window: AXUIElement, id: CGWindowID, from start: CGRect, zone: SnapZone,
                       on screen: ScreenArea, profile: AnimationProfile) {
        // Going from one snapped state to another keeps the original floating frame
        var restore = start
        if let previous = placement(for: id), WindowGeometry.matches(previous.placed, start) {
            restore = previous.restore
        }
        let target = WindowGeometry.rect(for: zone, in: screen.workArea)
        apply(target, to: window, milliseconds: profile.milliseconds)
        remember(Placement(restore: restore, placed: frame(of: window) ?? target, zone: zone), for: id)
    }

    // MARK: - Accessibility

    func id(of window: AXUIElement) -> CGWindowID {
        var id: CGWindowID = 0
        _ = _AXUIElementGetWindow(window, &id)
        return id
    }

    func frame(of window: AXUIElement) -> CGRect? {
        var position = CGPoint.zero, size = CGSize.zero
        guard let p = attribute(window, kAXPositionAttribute), let s = attribute(window, kAXSizeAttribute),
              AXValueGetValue(p as! AXValue, .cgPoint, &position),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: position, size: size)
    }

    func setPosition(_ point: CGPoint, of window: AXUIElement) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
    }

    func setSize(_ size: CGSize, of window: AXUIElement) {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
    }

    /// False for full screen and fixed-size windows
    func canResize(_ window: AXUIElement) -> Bool {
        if (attribute(window, "AXFullScreen") as? Bool) == true { return false }
        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &settable)
        return settable.boolValue
    }

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    /// Runs `body` with AXEnhancedUserInterface off: while it is on, some apps
    /// (Chromium, Electron) animate every frame change and take far longer
    func withoutEnhancedUI(_ window: AXUIElement, _ body: () -> Void) {
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        let name = "AXEnhancedUserInterface"
        let enabled = (attribute(app, name) as? Bool) == true
        if enabled { AXUIElementSetAttributeValue(app, name as CFString, kCFBooleanFalse) }
        body()
        if enabled { AXUIElementSetAttributeValue(app, name as CFString, kCFBooleanTrue) }
    }

    /// Must run on `queue`
    private func apply(_ target: CGRect, to window: AXUIElement, milliseconds: Double) {
        AXUIElementSetMessagingTimeout(window, 0.25) // a hung app must not stall the queue
        withoutEnhancedUI(window) {
            if milliseconds > 0, let start = frame(of: window) {
                let began = CACurrentMediaTime()
                while true {
                    let tick = CACurrentMediaTime()
                    let progress = (tick - began + frameInterval) * 1000 / milliseconds
                    if progress >= 1 { break }
                    let eased = CGFloat(1 - pow(1 - progress, 3))
                    let step = WindowGeometry.interpolate(start, target, eased)
                    setPosition(step.origin, of: window)
                    setSize(step.size, of: window)
                    let spent = CACurrentMediaTime() - tick
                    if spent < frameInterval { usleep(useconds_t((frameInterval - spent) * 1_000_000)) }
                }
            }
            setPosition(target.origin, of: window)
            setSize(target.size, of: window)
            // macOS may have limited one write because of the other
            if let result = frame(of: window), !WindowGeometry.matches(result, target) {
                setPosition(target.origin, of: window)
                setSize(target.size, of: window)
            }
        }
    }
}
