import Foundation
import AppKit
import Combine

/// Manages system tray icons (like Windows system tray)
class SystemTrayManager: ObservableObject {
    @Published var trayApps: [TrayApp] = []
    
    private let userDefaultsKey = "MacDock_TrayApps"
    
    struct TrayApp: Codable, Identifiable {
        let id: String // Bundle identifier
        let name: String
        
        var isRunning: Bool = false
        var icon: NSImage?
        
        enum CodingKeys: String, CodingKey {
            case id, name
        }
    }
    
    init() {
        loadTrayApps()
    }
    
    func addToTray(app: NSRunningApplication) {
        guard let bundleIdentifier = app.bundleIdentifier else {
            print("⚠️ Cannot add app without bundle identifier")
            return
        }
        
        // Check if already in tray
        if trayApps.contains(where: { $0.id == bundleIdentifier }) {
            print("ℹ️ App already in tray: \(app.localizedName ?? "Unknown")")
            return
        }
        
        var trayApp = TrayApp(
            id: bundleIdentifier,
            name: app.localizedName ?? "Unknown"
        )
        trayApp.isRunning = true
        trayApp.icon = app.icon
        
        trayApps.append(trayApp)
        saveTrayApps()
        
        print("✅ Added to tray: \(trayApp.name)")
    }
    
    func removeFromTray(bundleIdentifier: String) {
        trayApps.removeAll { $0.id == bundleIdentifier }
        saveTrayApps()
        
        print("✅ Removed from tray: \(bundleIdentifier)")
    }
    
    func isInTray(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier = bundleIdentifier else { return false }
        return trayApps.contains { $0.id == bundleIdentifier }
    }
    
    func updateRunningStatus(runningApps: [NSRunningApplication]) {
        for i in trayApps.indices {
            let bundleId = trayApps[i].id
            if let runningApp = runningApps.first(where: { $0.bundleIdentifier == bundleId }) {
                trayApps[i].isRunning = true
                trayApps[i].icon = runningApp.icon
            } else {
                trayApps[i].isRunning = false
            }
        }
    }
    
    private func saveTrayApps() {
        let toSave = trayApps.map { TrayApp(id: $0.id, name: $0.name) }
        if let encoded = try? JSONEncoder().encode(toSave) {
            UserDefaults.standard.set(encoded, forKey: userDefaultsKey)
            print("💾 Saved \(trayApps.count) tray apps")
        }
    }
    
    private func loadTrayApps() {
        if let data = UserDefaults.standard.data(forKey: userDefaultsKey),
           var decoded = try? JSONDecoder().decode([TrayApp].self, from: data) {
            
            // Load icons
            let workspace = NSWorkspace.shared
            for i in decoded.indices {
                let bundleId = decoded[i].id
                if let app = workspace.runningApplications.first(where: { $0.bundleIdentifier == bundleId }) {
                    decoded[i].isRunning = true
                    decoded[i].icon = app.icon
                }
            }
            
            trayApps = decoded
            print("📂 Loaded \(trayApps.count) tray apps")
        } else {
            print("📂 No tray apps found")
        }
    }
}
