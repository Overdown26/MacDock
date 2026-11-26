import Foundation
import AppKit
import ApplicationServices

/// Manages notification badges for applications
class BadgeManager: ObservableObject {
    static let shared = BadgeManager()
    
    /// App badges dictionary (bundleId -> badge count or -1 for dot)
    @Published var badges: [String: Int] = [:]
    
    private var updateTimer: Timer?
    private var dockElement: AXUIElement?
    
    private init() {
        setupDockAccessibility()
        startObserving()
    }
    
    deinit {
        stopObserving()
    }
    
    // MARK: - Badge Queries
    
    /// Get badge count for an app (0 = no badge, -1 = dot only, >0 = count)
    func getBadge(for bundleId: String) -> Int {
        return badges[bundleId] ?? 0
    }
    
    /// Check if app has any badge
    func hasBadge(for bundleId: String) -> Bool {
        return getBadge(for: bundleId) != 0
    }
    
    // MARK: - Dock Accessibility Setup
    
    private func setupDockAccessibility() {
        // Find the Dock application
        guard let dockApp = NSWorkspace.shared.runningApplications.first(where: { 
            $0.bundleIdentifier == "com.apple.dock" 
        }) else {
            NSLog("⚠️ BadgeManager: Dock not found")
            return
        }
        
        dockElement = AXUIElementCreateApplication(dockApp.processIdentifier)
        NSLog("✅ BadgeManager: Dock accessibility element created")
    }
    
    // MARK: - Observation
    
    private func startObserving() {
        // Update immediately
        updateBadges()
        
        // Then update periodically
        updateTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.updateBadges()
        }
    }
    
    private func stopObserving() {
        updateTimer?.invalidate()
        updateTimer = nil
    }
    
    // MARK: - Badge Updates
    
    private func updateBadges() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            
            var newBadges: [String: Int] = [:]
            
            // 1. Query apps with known AppleScript support
            self.updateAppleScriptBadges(&newBadges)
            
            // 2. Try to read badges from Dock's accessibility tree
            self.updateDockBadges(&newBadges)
            
            // Compare and publish on the main thread: reading `badges` here while it is
            // being replaced there is a data race that can crash
            DispatchQueue.main.async {
                if newBadges != self.badges {
                    self.badges = newBadges
                }
            }
        }
    }
    
    // MARK: - AppleScript Badge Queries
    
    private func updateAppleScriptBadges(_ badges: inout [String: Int]) {
        // Mail.app - Get unread count
        if let mailCount = getMailUnreadCount(), mailCount > 0 {
            badges["com.apple.mail"] = mailCount
        }
        
        // Messages.app - Get unread count
        if let messagesCount = getMessagesUnreadCount(), messagesCount > 0 {
            badges["com.apple.MobileSMS"] = messagesCount
        }
        
        // Reminders.app - Get incomplete count
        if let remindersCount = getRemindersCount(), remindersCount > 0 {
            badges["com.apple.reminders"] = remindersCount
        }
        
        // Notes.app doesn't have a good AppleScript interface for counts
        
        // Slack - Try AppleScript (may not work for all versions)
        if let slackCount = getSlackUnreadCount(), slackCount > 0 {
            badges["com.tinyspeck.slackmacgap"] = slackCount
        }
    }
    
    private func getMailUnreadCount() -> Int? {
        // Only query if Mail is running
        guard isAppRunning("com.apple.mail") else { return nil }
        
        let script = """
        tell application "Mail"
            set unreadCount to unread count of inbox
            return unreadCount
        end tell
        """
        return runAppleScript(script)
    }
    
    private func getMessagesUnreadCount() -> Int? {
        // Only query if Messages is running
        guard isAppRunning("com.apple.MobileSMS") else { return nil }
        
        let script = """
        tell application "Messages"
            set unreadCount to 0
            repeat with aChat in chats
                if unread of aChat then
                    set unreadCount to unreadCount + 1
                end if
            end repeat
            return unreadCount
        end tell
        """
        return runAppleScript(script)
    }
    
    private func getRemindersCount() -> Int? {
        // Only query if Reminders is running
        guard isAppRunning("com.apple.reminders") else { return nil }
        
        let script = """
        tell application "Reminders"
            set incompleteCount to 0
            repeat with aReminder in (every reminder whose completed is false)
                set incompleteCount to incompleteCount + 1
            end repeat
            return incompleteCount
        end tell
        """
        return runAppleScript(script)
    }
    
    private func getSlackUnreadCount() -> Int? {
        // Slack doesn't have great AppleScript support
        // This is a best-effort attempt
        guard isAppRunning("com.tinyspeck.slackmacgap") else { return nil }
        return nil // Slack badge will be read from Dock instead
    }
    
    private func runAppleScript(_ source: String) -> Int? {
        guard let script = NSAppleScript(source: source) else { return nil }
        
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        
        if error != nil {
            return nil
        }
        
        return Int(result.int32Value)
    }
    
    private func isAppRunning(_ bundleId: String) -> Bool {
        return NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleId }
    }
    
    // MARK: - Dock Accessibility Badge Reading
    
    private func updateDockBadges(_ badges: inout [String: Int]) {
        guard let dockElement = dockElement else { return }
        
        // Get the Dock's children (list of dock items)
        var childrenRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(dockElement, kAXChildrenAttribute as CFString, &childrenRef)
        
        guard result == .success, let children = childrenRef as? [AXUIElement] else { return }
        
        // Find the main dock list (usually first child is the dock list)
        for child in children {
            var roleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(child, kAXRoleAttribute as CFString, &roleRef)
            
            if let role = roleRef as? String, role == "AXList" {
                // This is the dock item list
                readBadgesFromDockList(child, badges: &badges)
            }
        }
    }
    
    private func readBadgesFromDockList(_ dockList: AXUIElement, badges: inout [String: Int]) {
        var itemsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(dockList, kAXChildrenAttribute as CFString, &itemsRef)
        
        guard result == .success, let items = itemsRef as? [AXUIElement] else { return }
        
        for item in items {
            // Get the dock item's title (app name)
            var titleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleRef)
            let title = titleRef as? String ?? ""
            
            // Try to get the URL to identify the app
            var urlRef: CFTypeRef?
            AXUIElementCopyAttributeValue(item, kAXURLAttribute as CFString, &urlRef)
            
            var bundleId: String?
            if let url = urlRef as? URL ?? (urlRef as? String).flatMap({ URL(string: $0) }) {
                // Get bundle identifier from the app URL
                if let bundle = Bundle(url: url) {
                    bundleId = bundle.bundleIdentifier
                }
            }
            
            // If we couldn't get bundle ID from URL, try to find it by name
            if bundleId == nil && !title.isEmpty {
                bundleId = findBundleIdByName(title)
            }
            
            guard let appBundleId = bundleId else { continue }
            
            // Skip if we already have a badge from AppleScript
            if badges[appBundleId] != nil { continue }
            
            // Try to read the badge/status description
            var descRef: CFTypeRef?
            
            // Try "AXStatusLabel" attribute (dock badges)
            AXUIElementCopyAttributeValue(item, "AXStatusLabel" as CFString, &descRef)
            
            if let statusLabel = descRef as? String, !statusLabel.isEmpty {
                // Parse badge from status label
                if let badgeCount = parseBadgeFromLabel(statusLabel) {
                    badges[appBundleId] = badgeCount
                    continue
                }
            }
            
            // Try description attribute as fallback
            AXUIElementCopyAttributeValue(item, kAXDescriptionAttribute as CFString, &descRef)
            
            if let desc = descRef as? String {
                // Look for patterns like "3 new items" or just numbers
                if let badgeCount = parseBadgeFromDescription(desc) {
                    badges[appBundleId] = badgeCount
                }
            }
        }
    }
    
    private func findBundleIdByName(_ appName: String) -> String? {
        // Try to find running app by name
        if let app = NSWorkspace.shared.runningApplications.first(where: { 
            $0.localizedName?.lowercased() == appName.lowercased() 
        }) {
            return app.bundleIdentifier
        }
        
        // Try to find in Applications folder
        let appsPath = "/Applications/\(appName).app"
        if let bundle = Bundle(path: appsPath) {
            return bundle.bundleIdentifier
        }
        
        return nil
    }
    
    private func parseBadgeFromLabel(_ label: String) -> Int? {
        // Status labels might be like "3" or "99+"
        let trimmed = label.trimmingCharacters(in: .whitespaces)
        
        if trimmed == "•" || trimmed == "●" {
            return -1 // Dot badge
        }
        
        if let num = Int(trimmed.replacingOccurrences(of: "+", with: "")) {
            return num
        }
        
        return nil
    }
    
    private func parseBadgeFromDescription(_ description: String) -> Int? {
        // Look for numbers in the description
        // Common patterns: "3 new items", "5 notifications", "1 message"
        
        let patterns = [
            #"(\d+)\s*(new|yeni|okunmamış|unread)"#,
            #"(\d+)\s*(notification|bildirim|message|mesaj|item|öğe)"#,
            #"^(\d+)$"#  // Just a number
        ]
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
               let match = regex.firstMatch(in: description, range: NSRange(description.startIndex..., in: description)),
               let numRange = Range(match.range(at: 1), in: description),
               let num = Int(description[numRange]) {
                return num
            }
        }
        
        // Check for dot indicators
        if description.contains("•") || description.contains("●") || 
           description.lowercased().contains("alert") || description.lowercased().contains("uyarı") {
            return -1 // Dot badge
        }
        
        return nil
    }
}

// MARK: - Badge View

import SwiftUI

/// Badge indicator view for taskbar items
struct BadgeView: View {
    let count: Int // 0 = hidden, -1 = dot, >0 = count
    
    var body: some View {
        if count != 0 {
            ZStack {
                if count < 0 {
                    // Dot badge
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                } else {
                    // Count badge
                    Capsule()
                        .fill(Color.red)
                        .frame(width: badgeWidth, height: 16)
                    
                    Text(badgeText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                }
            }
        }
    }
    
    private var badgeWidth: CGFloat {
        if count < 10 {
            return 16 // Single digit - circle
        } else if count < 100 {
            return 20 // Two digits
        } else {
            return 26 // 99+
        }
    }
    
    private var badgeText: String {
        if count > 99 {
            return "99+"
        }
        return "\(count)"
    }
}

// MARK: - Preview

#if DEBUG
struct BadgeView_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 20) {
            BadgeView(count: 0)
            BadgeView(count: -1)
            BadgeView(count: 1)
            BadgeView(count: 5)
            BadgeView(count: 42)
            BadgeView(count: 100)
        }
        .padding()
        .background(Color.gray)
    }
}
#endif
