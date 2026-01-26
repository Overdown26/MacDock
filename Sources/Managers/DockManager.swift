import Foundation
import AppKit

/// Manages macOS Dock visibility and settings
class DockManager {
    static let shared = DockManager()
    
    private var originalAutoHide: Bool = false
    private var wasAutoHideSet: Bool = false
    
    private init() {}
    
    // MARK: - Dock Control
    
    /// Save original dock state before modifying
    func saveOriginalState() {
        originalAutoHide = isDockAutoHidden()
        wasAutoHideSet = true
    }
    
    /// Restore original dock state
    func restoreOriginalState() {
        if wasAutoHideSet {
            setDockAutoHide(originalAutoHide)
            restartDock()
        }
    }
    
    /// Hide the macOS Dock
    func hideDock() {
        setDockAutoHide(true)
        restartDock()
    }
    
    /// Show the macOS Dock
    func showDock() {
        setDockAutoHide(false)
        restartDock()
    }
    
    /// Toggle dock visibility
    func toggleDock() {
        let isHidden = isDockAutoHidden()
        setDockAutoHide(!isHidden)
        restartDock()
    }
    
    // MARK: - Dock State
    
    /// Check if dock is set to auto-hide
    func isDockAutoHidden() -> Bool {
        let defaults = UserDefaults(suiteName: "com.apple.dock")
        return defaults?.bool(forKey: "autohide") ?? false
    }
    
    // MARK: - Private
    
    private func setDockAutoHide(_ autoHide: Bool) {
        let script = "defaults write com.apple.dock autohide -bool \(autoHide)"
        runShellCommand(script)
    }
    
    private func restartDock() {
        runShellCommand("killall Dock")
    }
    
    private func runShellCommand(_ command: String) {
        let task = Process()
        task.launchPath = "/bin/bash"
        task.arguments = ["-c", command]
        try? task.run()
        task.waitUntilExit()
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
