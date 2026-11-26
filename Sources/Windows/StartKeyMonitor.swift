import AppKit

/// Pressing and releasing Command on its own opens the Start menu, like the Windows key.
/// Any other key, click or scroll while it is held means it was part of a shortcut.
final class StartKeyMonitor {
    static let shared = StartKeyMonitor()

    /// A longer hold is someone thinking about a shortcut, not a tap
    private let maximumHold: CFTimeInterval = 0.5
    /// Only read and written on the tap thread
    private var pressedAt: CFTimeInterval?

    private lazy var tap = EventTap(types: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown,
                                            .otherMouseDown, .scrollWheel]) { [weak self] type, event in
        self?.observe(type, event)
        return false // never swallows anything: shortcuts keep working
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    private func observe(_ type: CGEventType, _ event: CGEvent) {
        guard type == .flagsChanged else {
            pressedAt = nil
            return
        }
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let isCommandKey = code == 55 || code == 54 // left and right
        let flags = event.flags
        let others: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskSecondaryFn]

        if isCommandKey && flags.contains(.maskCommand) && flags.intersection(others).isEmpty {
            pressedAt = CACurrentMediaTime()
        } else if isCommandKey && !flags.contains(.maskCommand) {
            let started = pressedAt
            pressedAt = nil
            if let started = started, CACurrentMediaTime() - started < maximumHold {
                DispatchQueue.main.async { StartMenuController.shared.toggleAtPointer() }
            }
        } else {
            pressedAt = nil
        }
    }
}
