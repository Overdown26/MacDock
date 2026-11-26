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
        let defaults = UserDefaults(suiteName: "com.apple.dock")
        return defaults?.bool(forKey: "autohide") ?? false
    }
    
    private func currentDelay() -> Double? {
        runShellCommand("defaults read com.apple.dock autohide-delay 2>/dev/null").flatMap(Double.init)
    }
    
    // MARK: - Private
    
    private func setDockDelay(_ delay: Double?) {
        if let delay = delay {
            runShellCommand("defaults write com.apple.dock autohide-delay -float \(delay)")
        } else {
            runShellCommand("defaults delete com.apple.dock autohide-delay 2>/dev/null")
        }
    }
    
    private func setDockAutoHide(_ autoHide: Bool) {
        let script = "defaults write com.apple.dock autohide -bool \(autoHide)"
        runShellCommand(script)
    }
    
    private func restartDock() {
        runShellCommand("killall Dock")
    }
    
    /// Returns the trimmed output, or nil if the command failed
    @discardableResult
    private func runShellCommand(_ command: String) -> String? {
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-c", command]
        task.standardOutput = output
        guard (try? task.run()) != nil else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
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
