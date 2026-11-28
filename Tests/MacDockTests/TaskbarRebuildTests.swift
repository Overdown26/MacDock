import XCTest
import AppKit
@testable import MacDock

final class TaskbarRebuildTests: XCTestCase {
    /// Connecting or removing a display rebuilds the taskbars while a visibility check may be
    /// under way: no old taskbar may come back
    func testScreenChangesLeaveOneTaskbarPerDisplay() {
        _ = NSApplication.shared
        func showing() -> Int { NSApp.windows.filter { $0 is TaskbarWindow && $0.isVisible }.count }
        let before = showing()
        var manager: MultiMonitorManager? = MultiMonitorManager(appMonitor: AppMonitor())
        for _ in 0..<5 {
            NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        }
        XCTAssertLessThanOrEqual(showing() - before, NSScreen.screens.count)
        XCTAssertNotNil(manager)
        manager = nil
    }
}
