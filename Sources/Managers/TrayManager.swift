import Foundation
import AppKit

/// Manages system tray pinned applications
class TrayManager: ObservableObject {
    static let shared = TrayManager()
    
    @Published var trayApps: [TrayApp] = []
    
    private let trayKey = "trayApps"
    
    struct TrayApp: Identifiable, Equatable, Codable {
        let id: String // Bundle identifier
        let name: String
        var isRunning: Bool
        
        var icon: NSImage? {
            if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == id }) {
                return app.icon
            }
            // Try to get icon from bundle
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                return NSWorkspace.shared.icon(forFile: url.path)
            }
            return nil
        }
        
        enum CodingKeys: String, CodingKey {
            case id, name, isRunning
        }
        
        static func == (lhs: TrayApp, rhs: TrayApp) -> Bool {
            return lhs.id == rhs.id
        }
    }
    
    private init() {
        loadTrayApps()
    }
    
    // MARK: - Persistence
    
    private func loadTrayApps() {
        if let data = UserDefaults.standard.data(forKey: trayKey),
           let apps = try? JSONDecoder().decode([TrayApp].self, from: data) {
            trayApps = apps
        }
    }
    
    private func saveTrayApps() {
        if let data = try? JSONEncoder().encode(trayApps) {
            UserDefaults.standard.set(data, forKey: trayKey)
        }
    }
    
    // MARK: - Operations
    
    /// Check if app is in tray
    func isInTray(bundleId: String) -> Bool {
        return trayApps.contains { $0.id == bundleId }
    }
    
    /// Add app to tray
    func addToTray(app: NSRunningApplication) {
        guard let bundleId = app.bundleIdentifier else { return }
        guard !isInTray(bundleId: bundleId) else { return }
        
        let trayApp = TrayApp(
            id: bundleId,
            name: app.localizedName ?? "Unknown",
            isRunning: true
        )
        trayApps.append(trayApp)
        saveTrayApps()
    }
    
    /// Remove app from tray
    func removeFromTray(bundleId: String) {
        trayApps.removeAll { $0.id == bundleId }
        saveTrayApps()
    }
    
    /// Update running status of all tray apps
    func updateRunningStatus(runningApps: [NSRunningApplication]) {
        let runningIds = Set(runningApps.compactMap { $0.bundleIdentifier })
        
        for i in trayApps.indices {
            trayApps[i].isRunning = runningIds.contains(trayApps[i].id)
        }
    }
    
    /// Activate a tray app (unhide and bring to front)
    func activateTrayApp(_ trayApp: TrayApp) {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == trayApp.id }) else {
            // App not running, try to launch it
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: trayApp.id) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
            return
        }
        
        // Unhide and activate
        app.unhide()
        app.activate(options: .activateIgnoringOtherApps)
        
        // Restore minimized windows
        WindowManager.shared.restoreAll(for: app)
    }
}
