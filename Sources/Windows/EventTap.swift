import AppKit

/// A session event tap on its own thread. The handler returns true to swallow the event.
/// Handlers must return immediately: macOS delays all input while they run.
final class EventTap {
    private let types: [CGEventType]
    private let handler: (CGEventType, CGEvent) -> Bool
    private var port: CFMachPort?

    init(types: [CGEventType], handler: @escaping (CGEventType, CGEvent) -> Bool) {
        self.types = types
        self.handler = handler
    }

    /// False while Accessibility permission is missing
    @discardableResult
    func start() -> Bool {
        if port != nil { return true }
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let tap = Unmanaged<EventTap>.fromOpaque(info!).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let port = tap.port { CGEvent.tapEnable(tap: port, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            return tap.handler(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.port = port
        let thread = Thread {
            let source = CFMachPortCreateRunLoopSource(nil, port, 0)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            CFRunLoopRun()
        }
        thread.name = "com.macdock.event-tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }
}
