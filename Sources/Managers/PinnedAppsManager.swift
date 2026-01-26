import Foundation
import AppKit

/// Manages apps pinned to the taskbar
class PinnedAppsManager: ObservableObject {
    static let shared = PinnedAppsManager()
    
    @Published var pinnedApps: [PinnedApp] = []
    
    private let userDefaultsKey = "pinnedTaskbarApps"
    
    struct PinnedApp: Identifiable, Equatable, Codable {
        let id: String // bundle identifier
        let name: String
        let path: String
        
        var icon: NSImage? {
            return NSWorkspace.shared.icon(forFile: path)
        }
        
        // Codable conformance (icon is not codable)
        enum CodingKeys: String, CodingKey {
            case id, name, path
        }
    }
    
    private init() {
        loadPinnedApps()
        ensureFinderPinned()
    }
    
    /// Ensure Finder is always pinned at the first position
    private func ensureFinderPinned() {
        let finderBundleId = "com.apple.finder"
        
        // If Finder is not pinned, add it
        if !isPinned(bundleId: finderBundleId) {
            let finderApp = PinnedApp(
                id: finderBundleId,
                name: "Finder",
                path: "/System/Library/CoreServices/Finder.app"
            )
            pinnedApps.insert(finderApp, at: 0)
            savePinnedApps()
        } else {
            // Move Finder to first position if it exists but isn't first
            if let index = pinnedApps.firstIndex(where: { $0.id == finderBundleId }), index != 0 {
                let finder = pinnedApps.remove(at: index)
                pinnedApps.insert(finder, at: 0)
                savePinnedApps()
            }
        }
    }
    
    // MARK: - Persistence
    
    private func loadPinnedApps() {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey),
              let apps = try? JSONDecoder().decode([PinnedApp].self, from: data) else {
            return
        }
        pinnedApps = apps
    }
    
    private func savePinnedApps() {
        if let data = try? JSONEncoder().encode(pinnedApps) {
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
        }
    }
    
    // MARK: - Actions
    
    func isPinned(bundleId: String) -> Bool {
        return pinnedApps.contains { $0.id == bundleId }
    }
    
    func pin(bundleId: String, name: String, path: String) {
        guard !isPinned(bundleId: bundleId) else { return }
        
        let app = PinnedApp(id: bundleId, name: name, path: path)
        pinnedApps.append(app)
        savePinnedApps()
    }
    
    func pinFromRunningApp(_ app: NSRunningApplication) {
        guard let bundleId = app.bundleIdentifier,
              let bundleURL = app.bundleURL else { return }
        
        let name = app.localizedName ?? "Unknown"
        pin(bundleId: bundleId, name: name, path: bundleURL.path)
    }
    
    func unpin(bundleId: String) {
        pinnedApps.removeAll { $0.id == bundleId }
        savePinnedApps()
    }
    
    func movePinnedApp(from source: IndexSet, to destination: Int) {
        pinnedApps.move(fromOffsets: source, toOffset: destination)
        savePinnedApps()
    }
}
