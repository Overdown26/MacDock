import SwiftUI
import AppKit
import ApplicationServices

/// Single taskbar item view
struct TaskbarItemView: View {
    let item: TaskbarItem
    let itemWidth: CGFloat
    let itemFrame: CGRect?
    let screen: NSScreen
    
    @ObservedObject var appMonitor: AppMonitor
    @ObservedObject var settings = SettingsManager.shared
    @ObservedObject var trayManager = TrayManager.shared
    @ObservedObject var blacklistManager = BlacklistManager.shared
    @ObservedObject var badgeManager = BadgeManager.shared
    @ObservedObject var pinnedAppsManager = PinnedAppsManager.shared
    
    @State private var isHovered = false
    @State private var hoverTimer: Timer?
    @State private var currentFrame: CGRect = .zero
    
    private let windowManager = WindowManager.shared
    private let thumbnailController = ThumbnailPreviewController.shared
    
    var body: some View {
        Button(action: {
            handleClick()
        }) {
            HStack(spacing: 4) {
                // Icon with badge
                ZStack(alignment: .topTrailing) {
                    if let icon = item.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 22, height: 22)
                            .scaleEffect(isHovered ? 1.08 : 1.0)
                    }
                    
                    // Badge
                    if settings.showAppBadges {
                        BadgeView(count: badgeManager.getBadge(for: item.app.id))
                            .offset(x: 6, y: -3)
                    }
                }
                
                // Title (only if enough space)
                if itemWidth > 70 {
                    Text(item.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(isHovered ? .white : .white.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: itemWidth, height: 44)
            .background(
                GeometryReader { geo in
                    Color.clear.onAppear {
                        currentFrame = geo.frame(in: .global)
                    }.onChange(of: geo.frame(in: .global)) { newFrame in
                        currentFrame = newFrame
                    }
                }
            )
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(backgroundColor)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
            handleHover(hovering: hovering)
        }
        .onMiddleClick(window: item.window) {
            handleMiddleClick()
        }
        .contextMenu {
            contextMenuContent
        }
        .help(item.displayName)
    }
    
    // MARK: - Computed Properties
    
    /// Check if this specific item should be highlighted as active
    private var isItemActive: Bool {
        guard let nsApp = item.app.nsApp, nsApp.isActive else {
            return false
        }
        
        // If grouped mode or no specific window, highlight if app is active
        if settings.groupWindows || item.window == nil {
            return true
        }
        
        // In non-grouped mode, only highlight if THIS window is the frontmost
        if let window = item.window {
            // Check if this window is the main/key window of the app
            let isMainWindow = windowManager.isMainWindow(window: window.axElement)
            return isMainWindow
        }
        
        return true
    }
    
    private var backgroundColor: Color {
        if isHovered {
            return Color.white.opacity(0.18)
        }
        if isItemActive {
            return Color.white.opacity(0.22)
        }
        return Color.clear
    }
    
    // MARK: - Context Menu
    
    @ViewBuilder
    private var contextMenuContent: some View {
        // New Window
        if let nsApp = item.app.nsApp {
            Button("Yeni Pencere") {
                openNewWindow(for: nsApp)
            }
            
            Divider()
        }
        
        // Window-specific or app-wide actions
        if let window = item.window {
            // Separate mode - window actions
            Button(window.isMinimized ? "Geri Yükle" : "Küçült") {
                if window.isMinimized {
                    windowManager.restore(window: window.axElement, app: item.app.nsApp)
                } else {
                    windowManager.minimize(window: window.axElement, app: item.app.nsApp)
                }
                appMonitor.updateRunningApps()
            }
            
            Button("Pencereyi Kapat") {
                windowManager.close(window: window.axElement)
                appMonitor.updateRunningApps()
            }
        } else {
            // Grouped mode - app actions
            Button("Tümünü Küçült") {
                if let nsApp = item.app.nsApp {
                    windowManager.minimizeAll(for: nsApp)
                }
                appMonitor.updateRunningApps()
            }
            
            Button("Uygulamayı Kapat") {
                item.app.nsApp?.terminate()
            }
        }
        
        Divider()
        
        // Pin to taskbar toggle
        if pinnedAppsManager.isPinned(bundleId: item.app.id) {
            Button(L("taskbar.unpinFromTaskbar")) {
                pinnedAppsManager.unpin(bundleId: item.app.id)
            }
        } else {
            Button(L("taskbar.pinToTaskbar")) {
                if let nsApp = item.app.nsApp {
                    pinnedAppsManager.pinFromRunningApp(nsApp)
                }
            }
        }
        
        // Tray toggle
        if trayManager.isInTray(bundleId: item.app.id) {
            Button(L("taskbar.removeFromTray")) {
                trayManager.removeFromTray(bundleId: item.app.id)
            }
        } else {
            Button(L("taskbar.addToTray")) {
                if let nsApp = item.app.nsApp {
                    trayManager.addToTray(app: nsApp)
                }
            }
        }
        
        // Blacklist toggle
        if blacklistManager.isBlacklisted(bundleId: item.app.id) {
            Button(L("settings.blacklist.remove")) {
                blacklistManager.removeFromBlacklist(bundleId: item.app.id)
            }
        } else {
            Button(L("taskbar.addToBlacklist")) {
                blacklistManager.addToBlacklist(bundleId: item.app.id)
            }
        }
    }
    
    // MARK: - Actions
    
    private func handleClick() {
        guard let nsApp = item.app.nsApp else { return }
        
        // ALWAYS get fresh window list from the system
        let freshWindows = windowManager.getWindows(for: nsApp)
        
        // If app has no windows at all, open a new one
        if freshWindows.isEmpty {
            openNewWindowForApp(app: nsApp)
            return
        }
        
        if let window = item.window, !settings.groupWindows {
            // Separate window mode - handle individual window
            let windowExists = freshWindows.contains { $0.id == window.id }
            if windowExists {
                windowManager.toggle(window: window.axElement, app: nsApp, behavior: settings.clickBehavior)
            } else {
                openNewWindowForApp(app: nsApp)
            }
        } else if settings.groupWindows && freshWindows.count > 1 {
            // Grouped mode with multiple windows - show preview instead of minimize/restore
            showPreviewImmediately()
        } else {
            // Grouped mode with single window - normal behavior
            handleAppClick(app: nsApp, windows: freshWindows)
        }
        
        // Update UI after action
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            appMonitor.updateRunningApps()
        }
    }
    
    private func showPreviewImmediately() {
        let anchorX = currentFrame.midX != 0 ? currentFrame.midX : screen.frame.midX
        let anchorRect = CGRect(x: anchorX, y: 0, width: 1, height: 1)
        ThumbnailPreviewController.shared.showPreview(for: item.app, near: anchorRect, screen: screen)
    }
    
    /// Grouped mode: one window toggles like in Windows; several are handled together
    private func handleAppClick(app: NSRunningApplication, windows: [AppWindow]) {
        if windows.count == 1, let window = windows.first {
            windowManager.toggle(window: window.axElement, app: app, behavior: settings.clickBehavior)
        } else if windows.allSatisfy({ $0.isMinimized }) {
            windowManager.restoreAll(for: app)
        } else if app.isActive {
            if settings.clickBehavior == .minimize {
                windowManager.minimizeAll(for: app)
            } else {
                app.hide()
            }
        } else if let window = windows.first {
            windowManager.activate(window: window.axElement, app: app)
        }
    }
    
    private func openNewFinderWindow() {
        
        // Method: Open home folder URL directly with Finder
        let homeURL = URL(fileURLWithPath: NSHomeDirectory())
        
        // Get Finder app URL
        if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            
            // Open the folder with Finder specifically
            NSWorkspace.shared.open([homeURL], withApplicationAt: finderURL, configuration: config)
        } else {
            // Fallback
            NSWorkspace.shared.open(homeURL)
        }
    }
    
    private func openNewWindow(for app: NSRunningApplication) {
        app.activate(options: .activateIgnoringOtherApps)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            // Send Cmd+N
            let script = """
            tell application "System Events"
                tell process "\(app.localizedName ?? "")"
                    keystroke "n" using {command down}
                end tell
            end tell
            """
            
            if let appleScript = NSAppleScript(source: script) {
                var error: NSDictionary?
                appleScript.executeAndReturnError(&error)
            }
        }
    }
    
    private func openNewWindowForApp(app: NSRunningApplication) {
        
        let bundleId = app.bundleIdentifier ?? ""
        
        // Special case: Finder
        if bundleId == "com.apple.finder" {
            openNewFinderWindow()
            return
        }
        
        // Special case: Browsers - use --new-window argument
        let browserBundleIds = [
            "com.microsoft.edgemac",
            "com.google.Chrome",
            "org.mozilla.firefox",
            "com.brave.Browser",
            "com.operasoftware.Opera"
        ]
        
        if browserBundleIds.contains(bundleId), let bundleURL = app.bundleURL {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = ["-a", bundleURL.path, "--args", "--new-window"]
            
            try? process.run()
            return
        }
        
        guard let bundleURL = app.bundleURL else {
            app.activate(options: .activateIgnoringOtherApps)
            return
        }
        
        
        // Generic app: open and send Cmd+N
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", bundleURL.path]
        
        do {
            try process.run()
            process.waitUntilExit()
            
            // Wait a bit and then try Cmd+N
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.sendCmdN(to: app)
            }
        } catch {
            app.activate(options: .activateIgnoringOtherApps)
        }
    }
    
    private func sendCmdN(to app: NSRunningApplication) {
        let script = """
        tell application "\(app.localizedName ?? "")"
            activate
            tell application "System Events"
                keystroke "n" using {command down}
            end tell
        end tell
        """
        
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }
    
    // MARK: - Middle Click
    
    private func handleMiddleClick() {
        guard settings.middleClickCloses else { return }
        
        if let window = item.window {
            // Close specific window
            windowManager.close(window: window.axElement)
        } else if item.app.nsApp != nil {
            // Close all windows of the app
            for window in item.app.windows {
                windowManager.close(window: window.axElement)
            }
        }
        
        appMonitor.updateRunningApps()
    }
    
    // MARK: - Hover Thumbnail
    
    private func handleHover(hovering: Bool) {
        hoverTimer?.invalidate()
        
        let windowCount = item.app.windows.count
        
        if hovering {
            // Show preview if showThumbnails is ON and there are windows
            let shouldShowPreview = settings.showThumbnails && windowCount > 0
            
            if shouldShowPreview {
                let app = item.app
                let targetScreen = screen
                let anchorX = currentFrame.midX != 0 ? currentFrame.midX : screen.frame.midX
                let specificWindow = item.window // For non-grouped mode, this is the specific window
                
                
                hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { _ in
                    let anchorRect = CGRect(x: anchorX, y: 0, width: 1, height: 1)
                    ThumbnailPreviewController.shared.showPreview(for: app, near: anchorRect, screen: targetScreen, specificWindow: specificWindow)
                }
            }
        } else {
            thumbnailController.hidePreview()
        }
    }
}
