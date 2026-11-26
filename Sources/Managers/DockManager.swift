import Foundation
import AppKit

/// Manages macOS Dock visibility and settings
class DockManager {
    static let shared = DockManager()
    
    /// The user's own Dock settings, saved to disk before changing them so that they can be
    /// restored even after MacDock was force quit
    private enum Saved {
        static let autoHide = "originalDockAutoHide"
        /// Absent means the system default delay
        static let delay = "originalDockAutoHideDelay"
    }
    
    /// Long enough for the Dock never to appear when the pointer reaches the screen edge
    private let hiddenDelay: Double = 1000
    
    private init() {}
    
    // MARK: - Dock Control
    
    /// Save original dock state before modifying
    func saveOriginalState() {
        let store = UserDefaults.standard
        // An earlier value still stored means the last run did not restore: keep that one
        guard store.object(forKey: Saved.autoHide) == nil else { return }
        store.set(isDockAutoHidden(), forKey: Saved.autoHide)
        if let delay = currentDelay(), delay != hiddenDelay {
            store.set(delay, forKey: Saved.delay)
        }
    }
    
    /// Restore original dock state
    func restoreOriginalState() {
        let store = UserDefaults.standard
        guard store.object(forKey: Saved.autoHide) != nil else { return }
        let autoHide = store.bool(forKey: Saved.autoHide)
        let delay = store.object(forKey: Saved.delay) as? Double
        if isDockAutoHidden() != autoHide || currentDelay() != delay {
            setDockAutoHide(autoHide)
            setDockDelay(delay)
            restartDock()
        }
        store.removeObject(forKey: Saved.autoHide)
        store.removeObject(forKey: Saved.delay)
    }
    
    /// Hide the macOS Dock, also when the pointer touches the bottom of the screen
    func hideDock() {
        guard !isDockAutoHidden() || currentDelay() != hiddenDelay else { return }
        setDockAutoHide(true)
        setDockDelay(hiddenDelay)
        restartDock()
    }
    
    // MARK: - Dock State
    
    /// Check if dock is set to auto-hide
    func isDockAutoHidden() -> Bool {
        (dockValue("autohide") as? Bool) ?? false
    }
    
    private func currentDelay() -> Double? {
        (dockValue("autohide-delay") as? NSNumber)?.doubleValue
    }
    
    // MARK: - Private
    
    // Preferences are read and written directly: waiting for a shell command on the main
    // thread could hang MacDock while it was starting
    private let dockDomain = "com.apple.dock" as CFString
    
    private func dockValue(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(dockDomain)
        return CFPreferencesCopyAppValue(key as CFString, dockDomain)
    }
    
    /// A nil value removes the key, which restores the system default
    private func setDockValue(_ value: CFPropertyList?, forKey key: String) {
        CFPreferencesSetAppValue(key as CFString, value, dockDomain)
        CFPreferencesAppSynchronize(dockDomain)
    }
    
    private func setDockDelay(_ delay: Double?) {
        setDockValue(delay.map { $0 as CFNumber }, forKey: "autohide-delay")
    }
    
    private func setDockAutoHide(_ autoHide: Bool) {
        setDockValue(autoHide as CFBoolean, forKey: "autohide")
    }
    
    /// The command keeps running even if MacDock exits right after starting it
    private func restartDock() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        task.arguments = ["Dock"]
        try? task.run()
    }
    
    // MARK: - Pinned Apps
    
    /// Get pinned apps from macOS Dock
    func getPinnedApps() -> [DockApp] {
        var pinnedApps: [DockApp] = []
        
        guard let persistentApps = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")?["persistent-apps"] as? [[String: Any]] else {
            return pinnedApps
        }
        
        for appInfo in persistentApps {
            if let tileData = appInfo["tile-data"] as? [String: Any],
               let fileData = tileData["file-data"] as? [String: Any],
               let pathString = fileData["_CFURLString"] as? String {
                
                let cleanPath = pathString
                    .replacingOccurrences(of: "file://", with: "")
                    .removingPercentEncoding ?? pathString
                
                let url = URL(fileURLWithPath: cleanPath)
                
                if let bundle = Bundle(url: url) {
                    let bundleId = bundle.bundleIdentifier ?? url.lastPathComponent
                    let name = (bundle.infoDictionary?["CFBundleName"] as? String) 
                        ?? (bundle.infoDictionary?["CFBundleDisplayName"] as? String)
                        ?? url.deletingPathExtension().lastPathComponent
                    
                    let icon = NSWorkspace.shared.icon(forFile: url.path)
                    
                    pinnedApps.append(DockApp(
                        id: bundleId,
                        name: name,
                        path: cleanPath,
                        icon: icon,
                        isRunning: false
                    ))
                }
            }
        }
        
        return pinnedApps
    }
}
