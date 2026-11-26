import AppKit
import SwiftUI
import ServiceManagement

/// Application delegate for MacDock
class AppDelegate: NSObject, NSApplicationDelegate {
    private var multiMonitorManager: MultiMonitorManager?
    private var appMonitor: AppMonitor?
    private let dockManager = DockManager.shared
    private let hotkeyManager = HotkeyManager.shared
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("========================================")
        NSLog("MacDock 2.0 Starting...")
        NSLog("========================================")
        
        // Check accessibility permissions
        let hasPermission = WindowManager.hasAccessibilityPermission()
        NSLog("Accessibility Permission: %@", hasPermission ? "✅ GRANTED" : "❌ NOT GRANTED")
        
        if !hasPermission {
            NSLog("⚠️  MacDock needs Accessibility permission to work!")
            
            // Show alert to user
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "Accessibility Permission Required"
                alert.informativeText = "MacDock needs Accessibility permission to manage windows.\n\nAdd MacDock and turn it on in System Settings → Privacy & Security → Accessibility."
                alert.alertStyle = .warning
                alert.addButton(withTitle: "Open Settings")
                alert.addButton(withTitle: "Later")
                
                if alert.runModal() == .alertFirstButtonReturn {
                    // Open accessibility settings
                    let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                    NSWorkspace.shared.open(url)
                }
            }
            
            WindowManager.requestAccessibilityPermission()
        } else {
            NSLog("✅ Accessibility permission OK - minimize/restore will work")
        }
        
        // Initialize app monitor
        let monitor = AppMonitor()
        self.appMonitor = monitor
        
        // Save original dock state
        dockManager.saveOriginalState()
        
        // Hide dock if enabled
        if SettingsManager.shared.hideDockWhileRunning {
            dockManager.hideDock()
        }
        
        // Window placement needs the current work area of every display
        WindowEngine.shared.updateScreens()
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in WindowEngine.shared.updateScreens() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            WindowEngine.shared.updateScreens() // after the system Dock has hidden
        }
        
        // Title bar gestures (disable with: defaults write com.macdock.app windowGestures -bool NO)
        if UserDefaults.standard.object(forKey: "windowGestures") as? Bool ?? true {
            startWhenPermitted { MouseController.shared.start() }
            startWhenPermitted { SwitcherController.shared.start() }
            startWhenPermitted { CommandTabRestorer.shared.start() }
        }
        // Closing the last window quits the app (switch in Settings > Behavior)
        startWhenPermitted { QuitOnClose.shared.start() }
        startWhenPermitted { MinimizeButtonWatcher.shared.start() }
        
        // Command on its own opens Start (disable with: defaults write com.macdock.app commandOpensStart -bool NO)
        if UserDefaults.standard.object(forKey: "commandOpensStart") as? Bool ?? true {
            startWhenPermitted { StartKeyMonitor.shared.start() }
        }
        
        // The login item remembers where the app was when it was registered: point it at the
        // installed copy
        if SettingsManager.shared.launchAtLogin && Bundle.main.bundlePath.hasPrefix("/Applications/") {
            try? SMAppService.mainApp.register()
        }
        
        // Create taskbars
        multiMonitorManager = MultiMonitorManager(appMonitor: monitor)
        
        // Start middle-click monitoring
        if SettingsManager.shared.middleClickCloses {
            MiddleClickMonitor.shared.startMonitoring()
        }
        
        print("MacDock started successfully")
    }
    
    /// Event taps need Accessibility permission, which may be granted after launch
    private func startWhenPermitted(_ start: @escaping () -> Bool) {
        guard !start() else { return }
        Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { timer in
            if start() { timer.invalidate() }
        }
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        print("MacDock terminating...")
        
        // Restore original dock state
        dockManager.restoreOriginalState()
        
        print("MacDock terminated")
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }
}
