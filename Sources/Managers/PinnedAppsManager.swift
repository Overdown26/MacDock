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
        removeFinderPinOnce()
    }
    
    /// Finder used to be pinned by force. It now appears only while it has windows; it can be
    /// pinned again from its menu.
    private func removeFinderPinOnce() {
        let done = "finderPinRemoved"
        guard !UserDefaults.standard.bool(forKey: done) else { return }
        UserDefaults.standard.set(true, forKey: done)
        guard isPinned(bundleId: "com.apple.finder") else { return }
        pinnedApps.removeAll { $0.id == "com.apple.finder" }
        savePinnedApps()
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
