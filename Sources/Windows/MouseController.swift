import AppKit
import ApplicationServices

/// Title bar gestures, as in Windows:
/// - double-click maximizes or restores,
/// - dragging a maximized or snapped window restores its size and keeps dragging,
/// - releasing a window on an edge or corner snaps it.
///
/// The event tap never queries Accessibility itself. Each press is examined on a background
/// queue; by the time the pointer moves or clicks again the answer is ready. If it is not
/// (a busy app), the events go through untouched and the system behaves as usual.
final class MouseController {
    static let shared = MouseController()

    private let engine = WindowEngine.shared
    private lazy var detector = TitleBarDetector(engine: engine)
    private let detectQueue = DispatchQueue(label: "com.macdock.title-bar", qos: .userInteractive)
    private let dragThreshold: CGFloat = 6

    /// State of the current mouse press
    private final class Press {
        let point: CGPoint
        var hit: TitleBarHit?
        /// Size to give back if this window is dragged out of its maximized or snapped place
        var restoreSize: CGSize?
        var dragged = false
        /// Zone under the pointer
        var zone: (SnapZone, ScreenArea)?
        /// MacDock is moving the window and the app no longer receives the drag
        var movingWindow = false
        var grabOffset = CGSize.zero
        var movedSize = CGSize.zero
        var pendingOrigin: CGPoint?
        var lastOrigin = CGPoint.zero
        var writing = false
        var probing = false

        init(point: CGPoint) { self.point = point }
    }

    private let lock = NSLock()
    private var press: Press?
    private var swallowNextUp = false

    private lazy var tap = EventTap(types: [.leftMouseDown, .leftMouseUp, .leftMouseDragged]) { [weak self] type, event in
        self?.handle(type, event) ?? false
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        lock.lock(); defer { lock.unlock() }
        switch type {
        case .leftMouseDown: return mouseDown(event)
        case .leftMouseDragged: return mouseDragged(event.location)
        case .leftMouseUp: return mouseUp(event.location)
        default: return false
        }
    }

    // All three run on the tap thread with the lock held

    private func mouseDown(_ event: CGEvent) -> Bool {
        let point = event.location
        let clicks = event.getIntegerValueField(.mouseEventClickState)
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        swallowNextUp = false
        guard event.flags.intersection(modifiers).isEmpty else { press = nil; return false }

        if clicks == 2, let first = press, !first.dragged, let hit = first.hit,
           abs(first.point.x - point.x) <= 5, abs(first.point.y - point.y) <= 5 {
            press = nil
            if hit.appDecides {
                engine.replaceNativeZoom(hit.window, from: hit.frame)
                return false
            }
            swallowNextUp = true // the app never sees the second click, so it does not zoom
            engine.toggleMaximize(hit.window)
            return true
        }

        let current = Press(point: point)
        press = current
        detectQueue.async { [weak self] in
            guard let self = self, self.isCurrent(current), let hit = self.detector.hit(at: point) else { return }
            let restoreSize = self.restoreSize(for: hit)
            self.lock.lock()
            current.hit = hit
            current.restoreSize = restoreSize
            self.lock.unlock()
        }
        return false
    }

    private func mouseDragged(_ point: CGPoint) -> Bool {
        guard let press = press, let hit = press.hit else { return false }
        let far = hypot(point.x - press.point.x, point.y - press.point.y) >= dragThreshold

        if !press.movingWindow {
            guard far else {
                // Hold back tiny movements of a window we may take over, so the app does not start its own drag
                return press.restoreSize != nil && !hit.appDecides
            }
            let firstFarEvent = !press.dragged
            press.dragged = true
            press.zone = zone(at: point)
            guard let size = press.restoreSize else { return false } // floating window: the system drags it
            if hit.appDecides {
                // Could be a tab: wait until the app really moves the window
                probeMovement(press, hit: hit, size: size)
                return false
            }
            guard firstFarEvent else { return false }
            takeOver(press, hit: hit, size: size, cursor: point)
        }

        press.zone = zone(at: point)
        move(press, to: CGPoint(x: point.x - press.grabOffset.width, y: point.y - press.grabOffset.height))
        return true
    }

    private func mouseUp(_ point: CGPoint) -> Bool {
        if swallowNextUp { swallowNextUp = false; return true }
        guard let press = press, press.dragged, let hit = press.hit else { return false }
        self.press = nil
        let target = zone(at: point)

        if press.movingWindow {
            let final = CGRect(origin: press.lastOrigin, size: press.movedSize)
            // The app may put the window back where its own drag left it: place it again afterwards
            engine.queue.asyncAfter(deadline: .now() + 0.05) { [engine] in
                engine.withoutEnhancedUI(hit.window) {
                    engine.setPosition(final.origin, of: hit.window)
                    engine.setSize(final.size, of: hit.window)
                }
                engine.forget(hit.id)
                if let (zone, screen) = target {
                    engine.snap(hit.window, to: zone, on: screen, restoreFrame: final)
                }
            }
        } else if let (zone, screen) = target {
            engine.queue.asyncAfter(deadline: .now() + 0.03) { [engine] in
                // Only if the window itself was dragged (not a tab or a file)
                guard let now = engine.frame(of: hit.window), now.origin != hit.frame.origin,
                      abs(now.width - hit.frame.width) <= 2, abs(now.height - hit.frame.height) <= 2 else { return }
                engine.snap(hit.window, to: zone, on: screen, restoreFrame: hit.frame)
            }
        }
        return false
    }

    // MARK: - Helpers

    private func isCurrent(_ candidate: Press) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return press === candidate
    }

    private func zone(at point: CGPoint) -> (SnapZone, ScreenArea)? {
        // The pointer stops one point short of the far edges
        guard let screen = WindowGeometry.screen(at: point, in: engine.screens),
              let zone = WindowGeometry.zone(at: point, in: screen.frame) else { return nil }
        return (zone, screen)
    }

    /// Non-nil when the window is maximized or snapped and still where it was put
    private func restoreSize(for hit: TitleBarHit) -> CGSize? {
        if let placement = engine.placement(for: hit.id), WindowGeometry.matches(placement.placed, hit.frame) {
            return placement.restore.size
        }
        if let screen = WindowGeometry.screen(for: hit.frame, in: engine.screens),
           WindowGeometry.matches(hit.frame, screen.workArea) {
            return WindowGeometry.defaultRestoredFrame(in: screen.workArea).size
        }
        return nil
    }

    private func takeOver(_ press: Press, hit: TitleBarHit, size: CGSize, cursor: CGPoint) {
        let frame = WindowGeometry.draggedFrame(restoring: size, from: hit.frame, grab: press.point, cursor: cursor)
        press.movingWindow = true
        press.movedSize = size
        press.grabOffset = CGSize(width: cursor.x - frame.minX, height: cursor.y - frame.minY)
        press.lastOrigin = frame.origin
        engine.queue.async { [engine] in
            engine.withoutEnhancedUI(hit.window) {
                engine.setPosition(frame.origin, of: hit.window)
                engine.setSize(size, of: hit.window)
                engine.setPosition(frame.origin, of: hit.window)
            }
        }
    }

    private func probeMovement(_ press: Press, hit: TitleBarHit, size: CGSize) {
        guard !press.probing else { return }
        press.probing = true
        detectQueue.async { [weak self] in
            guard let self = self else { return }
            let moved = self.engine.frame(of: hit.window).map { $0.origin != hit.frame.origin } ?? false
            self.lock.lock(); defer { self.lock.unlock() }
            press.probing = false
            if moved && self.press === press && !press.movingWindow {
                let cursor = CGEvent(source: nil)?.location ?? press.point
                self.takeOver(press, hit: hit, size: size, cursor: cursor)
            }
        }
    }

    /// Writes only the newest position, so a slow app cannot build up lag
    private func move(_ press: Press, to origin: CGPoint) {
        guard let window = press.hit?.window else { return }
        press.lastOrigin = origin
        press.pendingOrigin = origin
        guard !press.writing else { return }
        press.writing = true
        engine.queue.async { [weak self] in
            while let self = self {
                self.lock.lock()
                guard let next = press.pendingOrigin else { press.writing = false; self.lock.unlock(); return }
                press.pendingOrigin = nil
                let size = press.movedSize
                self.lock.unlock()
                self.engine.setPosition(next, of: window)
                // macOS trims a size that would not fit where the window was; ask again as it moves
                if let now = self.engine.frame(of: window)?.size,
                   abs(now.width - size.width) > 1 || abs(now.height - size.height) > 1 {
                    self.engine.setSize(size, of: window)
                }
            }
        }
    }
}
