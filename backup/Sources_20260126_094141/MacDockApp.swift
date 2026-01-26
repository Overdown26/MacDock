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
        // Sadece kontrol et, asla prompt gösterme
        let accessEnabled = AXIsProcessTrusted()
        
        print("🔵 MacDock: Accessibility enabled: \(accessEnabled)")
        
        if !accessEnabled {
            print("⚠️ MacDock: Accessibility NOT enabled")
            // Kullanıcıyı sadece bir kez bilgilendir
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let alert = NSAlert()
                alert.messageText = "Erişilebilirlik İzni Gerekli"
                alert.informativeText = "MacDock'un pencereleri yönetebilmesi için Erişilebilirlik izni gereklidir.\n\nSistem Ayarları > Gizlilik ve Güvenlik > Erişilebilirlik bölümünden MacDock.app'i bulup izin verin.\n\nİzin verdikten sonra MacDock'u yeniden başlatın."
                alert.alertStyle = .warning
                alert.addButton(withTitle: "Sistem Ayarlarını Aç")
                alert.addButton(withTitle: "Tamam")
                
                let response = alert.runModal()
                if response == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
        } else {
            print("✅ MacDock: Accessibility is enabled")
        }
    }
}
