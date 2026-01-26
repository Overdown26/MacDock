import Foundation
import AppKit

/// Reads pinned apps from macOS Dock
class DockReader {
    static func getPinnedApps() -> [DockApp] {
        print("📌 Reading pinned apps from macOS Dock...")
        var pinnedApps: [DockApp] = []
        
        // Read from macOS Dock preferences
        do {
            guard let persistentApps = UserDefaults.standard.persistentDomain(forName: "com.apple.dock")?["persistent-apps"] as? [[String: Any]] else {
                print("⚠️ Could not read dock preferences")
                return pinnedApps
            }
            
            print("📌 Found \(persistentApps.count) items in dock")
            
            for (index, appInfo) in persistentApps.enumerated() {
                if let tileData = appInfo["tile-data"] as? [String: Any],
                   let fileData = tileData["file-data"] as? [String: Any],
                   let pathString = fileData["_CFURLString"] as? String {
                    
                    let cleanPath = pathString.replacingOccurrences(of: "file://", with: "").removingPercentEncoding ?? pathString
                    let url = URL(fileURLWithPath: cleanPath)
                    
                    print("  [\(index)] Processing: \(url.path)")
                    
                    // Get app bundle
                    if let bundle = Bundle(url: url) {
                        let name = bundle.infoDictionary?["CFBundleName"] as? String ?? url.deletingPathExtension().lastPathComponent
                        let bundleId = bundle.bundleIdentifier ?? UUID().uuidString
                        let icon = NSWorkspace.shared.icon(forFile: url.path)
                        
                        pinnedApps.append(DockApp(
                            id: bundleId,
                            name: name,
                            path: url.path,
                            icon: icon
                        ))
                        print("  ✅ Added: \(name)")
                    } else {
                        print("  ⚠️ Could not load bundle for: \(url.path)")
                    }
                }
            }
        }
        
        print("📌 Successfully read \(pinnedApps.count) pinned apps from macOS Dock")
        return pinnedApps
    }
}

struct DockApp: Identifiable {
    let id: String
    let name: String
    let path: String
    let icon: NSImage
}
