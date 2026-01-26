import Foundation
import AppKit

class DockManager {
    static let shared = DockManager()
    
    private let defaults = UserDefaults.standard
    private let dockDefaults = UserDefaults(suiteName: "com.apple.dock")
    private let originalDockStateKey = "MacDock_OriginalDockState"
    
    enum DockPosition: String {
        case bottom = "bottom"
        case left = "left"
        case right = "right"
        
        var isHorizontal: Bool {
            return self == .bottom
        }
    }
    
    struct DockInfo {
        let position: DockPosition
        let size: CGFloat
        let isAutoHidden: Bool
    }
    
    private init() {}
    
    // MARK: - Get Current Dock Info
    
    func getDockInfo() -> DockInfo {
        let position = getDockPosition()
        let size = getDockSize()
        let isAutoHidden = isDockAutoHidden()
        
        return DockInfo(position: position, size: size, isAutoHidden: isAutoHidden)
    }
    
    private func getDockPosition() -> DockPosition {
        guard let orientation = dockDefaults?.string(forKey: "orientation") else {
            return .bottom
        }
        return DockPosition(rawValue: orientation) ?? .bottom
    }
    
    private func getDockSize() -> CGFloat {
        // Get dock tile size (default is 48)
        let tileSize = dockDefaults?.float(forKey: "tilesize") ?? 48.0
        
        // Dock actual size is roughly tileSize + padding/margins
        // Bottom dock: height = tileSize + 16 (for magnification area and margins)
        // Side dock: width = similar calculation
        let magnification = dockDefaults?.float(forKey: "magnification") ?? 0.0
        let largeTileSize = dockDefaults?.float(forKey: "largesize") ?? tileSize
        
        // Use larger size if magnification is enabled
        let effectiveSize = magnification > 0 ? largeTileSize : tileSize
        
        // Add padding (approximately 16-20px for margins)
        return CGFloat(effectiveSize) + 20
    }
    
    private func isDockAutoHidden() -> Bool {
        return dockDefaults?.bool(forKey: "autohide") ?? false
    }
    
    // MARK: - Save/Restore Original State
    
    func saveOriginalDockState() {
        let currentMinEffect = dockDefaults?.string(forKey: "mineffect") ?? "genie"
        
        let currentState: [String: Any] = [
            "autohide": isDockAutoHidden(),
            "position": getDockPosition().rawValue,
            "mineffect": currentMinEffect,
            "savedAt": Date().timeIntervalSince1970
        ]
        
        // Only save if not already saved
        if defaults.object(forKey: originalDockStateKey) == nil {
            defaults.set(currentState, forKey: originalDockStateKey)
            print("💾 Saved original Dock state: \(currentState)")
        }
        
        // Set minimize effect to scale (much faster)
        setMinimizeEffect("scale")
    }
    
    func restoreOriginalDockState() {
        guard let savedState = defaults.dictionary(forKey: originalDockStateKey),
              let wasAutoHidden = savedState["autohide"] as? Bool,
              let minEffect = savedState["mineffect"] as? String else {
            print("⚠️ No saved Dock state to restore")
            return
        }
        
        setDockAutoHide(wasAutoHidden)
        setMinimizeEffect(minEffect)
        defaults.removeObject(forKey: originalDockStateKey)
        print("♻️ Restored original Dock state (autohide: \(wasAutoHidden), mineffect: \(minEffect))")
    }
    
    // MARK: - Control Dock
    
    func setDockAutoHide(_ enabled: Bool) {
        // Use defaults write command
        let value = enabled ? "TRUE" : "FALSE"
        let task = Process()
        task.launchPath = "/usr/bin/defaults"
        task.arguments = ["write", "com.apple.dock", "autohide", "-bool", value]
        
        do {
            try task.run()
            task.waitUntilExit()
            
            // Restart Dock to apply changes
            restartDock()
            
            print("✅ Set Dock autohide to \(enabled)")
        } catch {
            print("❌ Failed to set Dock autohide: \(error)")
        }
    }
    
    func toggleDockVisibility() -> Bool {
        let currentState = isDockAutoHidden()
        let newState = !currentState
        setDockAutoHide(newState)
        return newState
    }
    
    func setMinimizeEffect(_ effect: String) {
        // effect: "genie" (default, slow) or "scale" (fast)
        let task = Process()
        task.launchPath = "/usr/bin/defaults"
        task.arguments = ["write", "com.apple.dock", "mineffect", "-string", effect]
        
        do {
            try task.run()
            task.waitUntilExit()
            
            // Restart Dock to apply changes
            restartDock()
            
            print("✅ Set minimize effect to \(effect)")
        } catch {
            print("❌ Failed to set minimize effect: \(error)")
        }
    }
    
    private func restartDock() {
        let task = Process()
        task.launchPath = "/usr/bin/killall"
        task.arguments = ["Dock"]
        
        do {
            try task.run()
            print("🔄 Restarting Dock...")
        } catch {
            print("❌ Failed to restart Dock: \(error)")
        }
    }
    
    // MARK: - Calculate Taskbar Position
    
    func calculateTaskbarYPosition(for screen: NSScreen) -> CGFloat {
        let dockInfo = getDockInfo()
        
        // If Dock is auto-hidden, taskbar goes to bottom
        if dockInfo.isAutoHidden {
            return screen.frame.minY
        }
        
        // If Dock is at bottom, taskbar should be above it
        if dockInfo.position == .bottom {
            return screen.frame.minY + dockInfo.size
        }
        
        // If Dock is on left/right, taskbar goes to bottom
        return screen.frame.minY
    }
}
