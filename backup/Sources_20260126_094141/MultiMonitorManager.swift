import AppKit
import Foundation

class MultiMonitorManager {
    var taskbarWindows: [NSScreen: TaskbarWindow] = [:]
    let monitor: WorkspaceMonitor
    let trayManager: SystemTrayManager
    
    init(monitor: WorkspaceMonitor, trayManager: SystemTrayManager) {
        self.monitor = monitor
        self.trayManager = trayManager
        
        setupTaskbars()
        
        // Listen for screen changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }
    
    func setupTaskbars() {
        // Remove old taskbars
        taskbarWindows.values.forEach { $0.close() }
        taskbarWindows.removeAll()
        
        // Create taskbar for each screen
        for screen in NSScreen.screens {
            let taskbar = TaskbarWindow(
                monitor: monitor,
                trayManager: trayManager,
                screen: screen
            )
            taskbar.makeKeyAndOrderFront(nil)
            taskbarWindows[screen] = taskbar
        }
        
        print("📺 Created taskbars for \(NSScreen.screens.count) screens")
    }
    
    @objc func screensDidChange() {
        print("📺 Screen configuration changed")
        setupTaskbars()
    }
    
    func updateTaskbarPositions() {
        print("🔄 Updating taskbar positions...")
        for (_, taskbar) in taskbarWindows {
            taskbar.updatePosition()
        }
        print("✅ Taskbar positions updated")
    }
    
    func getScreenForApp(_ app: NSRunningApplication) -> NSScreen? {
        // Get app's main window position using Accessibility API
        let pid = app.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        guard result == .success,
              let windows = windowsRef as? [AXUIElement],
              let firstWindow = windows.first else {
            return NSScreen.main // Default to main screen
        }
        
        // Get window position
        var positionRef: CFTypeRef?
        let posResult = AXUIElementCopyAttributeValue(firstWindow, kAXPositionAttribute as CFString, &positionRef)
        
        guard posResult == .success,
              let position = positionRef else {
            return NSScreen.main
        }
        
        var point = CGPoint.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &point)
        
        // Find which screen contains this point
        for screen in NSScreen.screens {
            if screen.frame.contains(point) {
                return screen
            }
        }
        
        return NSScreen.main
    }
}
