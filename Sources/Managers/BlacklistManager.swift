import Foundation

/// Manages blacklisted applications that should be hidden from taskbar
class BlacklistManager: ObservableObject {
    static let shared = BlacklistManager()
    
    @Published var blacklistedApps: Set<String> = []
    
    private let blacklistKey = "blacklistedApps"
    
    private init() {
        loadBlacklist()
    }
    
    // MARK: - Persistence
    
    private func loadBlacklist() {
        if let array = UserDefaults.standard.array(forKey: blacklistKey) as? [String] {
            blacklistedApps = Set(array)
        }
    }
    
    private func saveBlacklist() {
        UserDefaults.standard.set(Array(blacklistedApps), forKey: blacklistKey)
    }
    
    // MARK: - Operations
    
    /// Check if an app is blacklisted
    func isBlacklisted(bundleId: String) -> Bool {
        return blacklistedApps.contains(bundleId)
    }
    
    /// Add app to blacklist
    func addToBlacklist(bundleId: String) {
        blacklistedApps.insert(bundleId)
        saveBlacklist()
    }
    
    /// Remove app from blacklist
    func removeFromBlacklist(bundleId: String) {
        blacklistedApps.remove(bundleId)
        saveBlacklist()
    }
    
    /// Toggle blacklist status
    func toggleBlacklist(bundleId: String) {
        if isBlacklisted(bundleId: bundleId) {
            removeFromBlacklist(bundleId: bundleId)
        } else {
            addToBlacklist(bundleId: bundleId)
        }
    }
    
    /// Clear all blacklisted apps
    func clearBlacklist() {
        blacklistedApps.removeAll()
        saveBlacklist()
    }
}
