import Foundation
import AppKit
import Combine

class PinnedAppsManager: ObservableObject {
    static let shared = PinnedAppsManager()
    
    @Published var pinnedApps: [DockApp] = []
    
    private let kPinnedAppsKey = "UserPinnedApps"
    
    init() {
        print("🔧 PinnedAppsManager init")
        loadPinnedApps()
    }
    
    private func loadPinnedApps() {
        print("🔧 Loading pinned apps...")
        guard let paths = UserDefaults.standard.stringArray(forKey: kPinnedAppsKey) else {
            print("🔧 No pinned apps found in UserDefaults")
            return
        }
        
        var apps: [DockApp] = []
        for path in paths {
            // Check if file exists
            if !FileManager.default.fileExists(atPath: path) {
                print("⚠️ Pinned app not found at path: \(path)")
                continue
            }
            
            if let bundle = Bundle(path: path),
               let info = bundle.infoDictionary,
               let name = info["CFBundleName"] as? String ?? info["CFBundleDisplayName"] as? String {
                
                let icon = NSWorkspace.shared.icon(forFile: path)
                let bundleId = bundle.bundleIdentifier ?? path
                apps.append(DockApp(id: bundleId, name: name, path: path, icon: icon))
            } else {
                // Try to get name from path if bundle fails
                let url = URL(fileURLWithPath: path)
                let name = url.deletingPathExtension().lastPathComponent
                let icon = NSWorkspace.shared.icon(forFile: path)
                apps.append(DockApp(id: path, name: name, path: path, icon: icon))
            }
        }
        
        self.pinnedApps = apps
        print("✅ Loaded \(apps.count) pinned apps")
    }
    
    func isPinned(path: String) -> Bool {
        return pinnedApps.contains(where: { $0.path == path })
    }
    
    func pinApp(path: String) {
        if isPinned(path: path) { return }
        
        // Save path
        var paths = UserDefaults.standard.stringArray(forKey: kPinnedAppsKey) ?? []
        paths.append(path)
        UserDefaults.standard.set(paths, forKey: kPinnedAppsKey)
        
        // Reload
        loadPinnedApps()
    }
    
    func unpinApp(path: String) {
        var paths = UserDefaults.standard.stringArray(forKey: kPinnedAppsKey) ?? []
        paths.removeAll(where: { $0 == path })
        UserDefaults.standard.set(paths, forKey: kPinnedAppsKey)
        
        // Reload
        loadPinnedApps()
    }
}
