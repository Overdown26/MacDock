import AppKit
import ApplicationServices

/// Title bar gestures: double-click maximizes or restores.
///
/// The event tap never queries Accessibility itself. Each press is examined on a background
/// queue; by the time the second click of a double-click arrives the answer is ready. If it
/// is not (a busy app), the click goes through untouched.
final class MouseController {
    static let shared = MouseController()

    private let engine = WindowEngine.shared
    private lazy var detector = TitleBarDetector(engine: engine)
    private let detectQueue = DispatchQueue(label: "com.macdock.title-bar", qos: .userInteractive)

    private struct Press {
        let number: Int
        let point: CGPoint
        var hit: TitleBarHit?
    }

    private let lock = NSLock()
    private var press: Press?
    private var pressCount = 0
    private var swallowNextUp = false

    private lazy var tap = EventTap(types: [.leftMouseDown, .leftMouseUp]) { [weak self] type, event in
        self?.handle(type, event) ?? false
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown: return mouseDown(event)
        case .leftMouseUp: return mouseUp()
        default: return false
        }
    }

    private func mouseDown(_ event: CGEvent) -> Bool {
        let point = event.location
        let clicks = event.getIntegerValueField(.mouseEventClickState)
        let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
        lock.lock(); defer { lock.unlock() }
        swallowNextUp = false
        guard event.flags.intersection(modifiers).isEmpty else { press = nil; return false }

        if clicks == 2, let first = press, let hit = first.hit,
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
        guard clicks == 1 else { press = nil; return false }

        pressCount += 1
        let number = pressCount
        press = Press(number: number, point: point, hit: nil)
        detectQueue.async { [weak self] in
            guard let self = self, self.isCurrent(number) else { return }
            let hit = self.detector.hit(at: point)
            self.lock.lock()
            if self.press?.number == number { self.press?.hit = hit }
            self.lock.unlock()
        }
        return false
    }

    private func mouseUp() -> Bool {
        lock.lock(); defer { lock.unlock() }
        let swallow = swallowNextUp
        swallowNextUp = false
        return swallow
    }

    private func isCurrent(_ number: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return press?.number == number
    }
}
