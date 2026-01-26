import SwiftUI
import AppKit

@main
struct MacDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var multiMonitorManager: MultiMonitorManager?
    var workspaceMonitor: WorkspaceMonitor?
    var trayManager: SystemTrayManager?
    var settingsWindow: SettingsWindow?
    var statusItem: NSStatusItem?
    var dockManager = DockManager.shared
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        print("========================================")
        print("🚀 MacDock BAŞLADI - \(Date())")
        print("========================================")
        NSLog("🚀 MacDock STARTING - This log should appear in Console.app")
        print("🚀 MacDock starting...")
        
        // Hide default dock icon
        NSApp.setActivationPolicy(.accessory)
        print("✅ Set activation policy")
        
        // Request accessibility permissions
        requestAccessibilityPermissions()
        print("✅ Checked accessibility permissions")
        
        // Save and hide macOS Dock
        print("🎯 Managing macOS Dock...")
        dockManager.saveOriginalDockState()
        dockManager.setDockAutoHide(true)
        print("✅ macOS Dock hidden")
        
        // Initialize managers
        print("📦 Initializing managers...")
        trayManager = SystemTrayManager()
        workspaceMonitor = WorkspaceMonitor()
        workspaceMonitor?.setTrayManager(trayManager!)
        print("✅ Managers initialized")
        
        // Create multi-monitor manager
        print("📺 Setting up multi-monitor support...")
        multiMonitorManager = MultiMonitorManager(
            monitor: workspaceMonitor!,
            trayManager: trayManager!
        )
        print("✅ Multi-monitor setup complete")
        
        // Create menu bar icon for settings
        setupMenuBarIcon()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        print("👋 MacDock shutting down...")
        
        // Restore macOS Dock
        dockManager.restoreOriginalDockState()
        
        // Make sure Dock is visible
        dockManager.setDockAutoHide(false)
        
        // Restart Dock to ensure it's visible
        let task = Process()
        task.launchPath = "/usr/bin/killall"
        task.arguments = ["Dock"]
        try? task.run()
        
        print("✅ Original Dock state restored and made visible")
    }
    
    func setupMenuBarIcon() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "MacDock")
        }
        
        let menu = NSMenu()
        menu.delegate = self
        
        // This menu will be populated dynamically in menuNeedsUpdate
        statusItem?.menu = menu
    }
    
    @objc func openSettings() {
        if settingsWindow == nil {
            settingsWindow = SettingsWindow()
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    @objc func toggleMacOSDock() {
        let isHidden = dockManager.toggleDockVisibility()
        
        // Update taskbar positions after dock toggle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.multiMonitorManager?.updateTaskbarPositions()
        }
        
        print(isHidden ? "🙈 macOS Dock hidden" : "👀 macOS Dock visible")
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
    
    // MARK: - NSMenuDelegate
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        
        // Show macOS Dock toggle
        let dockVisible = !dockManager.getDockInfo().isAutoHidden
        let dockItem = NSMenuItem(
            title: "Show macOS Dock",
            action: #selector(toggleMacOSDock),
            keyEquivalent: "d"
        )
        dockItem.state = dockVisible ? .on : .off
        menu.addItem(dockItem)
        
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "MacDock Ayarları...", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Çıkış", action: #selector(quitApp), keyEquivalent: "q"))
    }
    
    func requestAccessibilityPermissions() {
        let accessEnabled = AXIsProcessTrusted()
        
        if !accessEnabled {
            print("⚠️ MacDock: Accessibility NOT enabled - silently continuing")
        } else {
            print("✅ MacDock: Accessibility is enabled")
        }
    }
}
