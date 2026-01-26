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
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                // Double-click: Maximize above taskbar
                handleDoubleClick()
            }
        )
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
        debugLog("handleClick() triggered for: \(item.app.name)")
        
        guard let nsApp = item.app.nsApp else { 
            debugLog("  -> nsApp is nil, returning")
            return 
        }
        
        // ALWAYS get fresh window list from the system
        let freshWindows = windowManager.getWindows(for: nsApp)
        debugLog("  -> Fresh windows count: \(freshWindows.count)")
        
        // If app has no windows at all, open a new one
        if freshWindows.isEmpty {
            debugLog("  -> No windows exist, opening new window")
            openNewWindowForApp(app: nsApp)
            return
        }
        
        if let window = item.window, !settings.groupWindows {
            // Separate window mode - handle individual window
            let windowExists = freshWindows.contains { $0.id == window.id }
            if windowExists {
                debugLog("  -> Has valid window, calling handleWindowClick")
                handleWindowClick(window: window, app: nsApp)
            } else {
                debugLog("  -> Window no longer exists, opening new window")
                openNewWindowForApp(app: nsApp)
            }
        } else if settings.groupWindows && freshWindows.count > 1 {
            // Grouped mode with multiple windows - show preview instead of minimize/restore
            debugLog("  -> Grouped mode with \(freshWindows.count) fresh windows, showing preview")
            showPreviewImmediately()
        } else {
            // Grouped mode with single window - normal behavior
            debugLog("  -> Grouped mode (single window), calling handleAppClick")
            handleAppClick(app: nsApp)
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
    
    private func debugLog(_ message: String) {
        let logFile = "/tmp/macdock_debug.txt"
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        let line = "[\(timestamp)] \(message)\n"
        
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFile) {
                if let handle = FileHandle(forWritingAtPath: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                FileManager.default.createFile(atPath: logFile, contents: data)
            }
        }
    }
    
    private func handleWindowClick(window: AppWindow, app: NSRunningApplication) {
        debugLog("handleWindowClick - window: \(window.title), app: \(app.localizedName ?? "?")")
        
        // Get fresh minimized state
        let isMinimized = windowManager.isMinimized(window: window.axElement)
        let wasHidden = app.isHidden
        debugLog("  isMinimized: \(isMinimized), app.isActive: \(app.isActive), app.isHidden: \(wasHidden)")
        
        // First, ALWAYS unhide the app if hidden
        if wasHidden {
            debugLog("  -> Unhiding app first")
            app.unhide()
            // Give macOS time to unhide
            usleep(100000) // 100ms
        }
        
        if isMinimized {
            debugLog("  -> Restoring minimized window")
            windowManager.restore(window: window.axElement, app: app)
            app.activate(options: .activateIgnoringOtherApps)
        } else if app.isActive && !wasHidden {
            debugLog("  -> App active (not hidden), minimizing THIS window only")
            // In separate window mode, ALWAYS minimize just this specific window
            // Not the entire app (app.hide() would hide all windows)
            windowManager.minimize(window: window.axElement, app: app)
        } else {
            debugLog("  -> Activating window")
            // Activate the app first
            app.activate(options: .activateIgnoringOtherApps)
            
            // Then raise the specific window
            usleep(50000) // 50ms
            AXUIElementPerformAction(window.axElement, kAXRaiseAction as CFString)
            
            debugLog("  -> Window raised")
        }
    }
    
    private func handleAppClick(app: NSRunningApplication) {
        // Special handling for Finder
        let isFinder = app.bundleIdentifier == "com.apple.finder"
        
        debugLog("handleAppClick: \(app.localizedName ?? "unknown") (isFinder: \(isFinder))")
        
        // Refresh windows list
        let currentWindows = windowManager.getWindows(for: app)
        debugLog("  currentWindows.count: \(currentWindows.count)")
        
        // Check if any window is minimized
        let hasMinimizedWindows = currentWindows.contains { windowManager.isMinimized(window: $0.axElement) }
        let allMinimized = currentWindows.isEmpty || currentWindows.allSatisfy { windowManager.isMinimized(window: $0.axElement) }
        
        debugLog("  hasMinimizedWindows: \(hasMinimizedWindows), allMinimized: \(allMinimized)")
        
        if currentWindows.isEmpty {
            debugLog("  -> No windows, opening new window for app")
            openNewWindowForApp(app: app)
            return
        }
        
        if allMinimized {
            debugLog("  -> All minimized, restoring")
            // All windows are minimized - restore them
            windowManager.restoreAll(for: app)
        } else if app.isActive {
            debugLog("  -> App active, minimizing")
            // App is active and has visible windows - minimize all
            if settings.clickBehavior == .minimize {
                windowManager.minimizeAll(for: app)
            } else {
                app.hide()
            }
        } else {
            debugLog("  -> App not active, activating")
            // App is not active - activate it and bring windows to front
            app.activate(options: .activateIgnoringOtherApps)
            
            // Also restore any minimized windows
            if hasMinimizedWindows {
                windowManager.restoreAll(for: app)
            }
        }
    }
    
    private func openNewFinderWindow() {
        debugLog("openNewFinderWindow() called")
        
        // Method: Open home folder URL directly with Finder
        let homeURL = URL(fileURLWithPath: NSHomeDirectory())
        
        // Get Finder app URL
        if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            
            // Open the folder with Finder specifically
            NSWorkspace.shared.open([homeURL], withApplicationAt: finderURL, configuration: config) { app, error in
                if let error = error {
                    self.debugLog("openNewFinderWindow() - Error: \(error)")
                } else {
                    self.debugLog("openNewFinderWindow() - Success!")
                }
            }
        } else {
            debugLog("openNewFinderWindow() - Could not find Finder!")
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
        debugLog("openNewWindowForApp: \(app.localizedName ?? "unknown")")
        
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
            debugLog("  -> Browser detected, using --new-window")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = ["-a", bundleURL.path, "--args", "--new-window"]
            
            do {
                try process.run()
                debugLog("  -> Browser opened with --new-window")
            } catch {
                debugLog("  -> Error: \(error)")
            }
            return
        }
        
        guard let bundleURL = app.bundleURL else {
            debugLog("  -> No bundleURL, just activating")
            app.activate(options: .activateIgnoringOtherApps)
            return
        }
        
        debugLog("  -> Opening app via bundleURL: \(bundleURL.path)")
        
        // Generic app: open and send Cmd+N
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", bundleURL.path]
        
        do {
            try process.run()
            process.waitUntilExit()
            debugLog("  -> open command executed")
            
            // Wait a bit and then try Cmd+N
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.debugLog("  -> Sending Cmd+N")
                self.sendCmdN(to: app)
            }
        } catch {
            debugLog("  -> Error: \(error)")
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
            if let error = error {
                debugLog("  -> AppleScript error: \(error)")
            } else {
                debugLog("  -> Cmd+N sent successfully")
            }
        }
    }
    
    // MARK: - Double Click (Maximize/Restore Toggle)
    
    private func handleDoubleClick() {
        debugLog("handleDoubleClick() for: \(item.app.name)")
        
        guard let nsApp = item.app.nsApp else { return }
        
        // Get the window to toggle
        var targetWindow: AXUIElement?
        
        if let window = item.window {
            targetWindow = window.axElement
        } else {
            let windows = windowManager.getWindows(for: nsApp)
            targetWindow = windows.first?.axElement
        }
        
        guard let window = targetWindow else { return }
        
        // Check if window is already maximized
        let currentSize = windowManager.getSize(window: window)
        let currentPos = windowManager.getPosition(window: window)
        
        if let screen = NSScreen.main {
            let screenFrame = screen.frame
            let taskbarHeight: CGFloat = 44
            let menuBarHeight: CGFloat = 40
            let maxHeight = screenFrame.height - menuBarHeight - taskbarHeight
            
            // If window is near maximized (within 20 pixels), shrink to 50%
            if currentSize.height > maxHeight - 20 && currentSize.width > screenFrame.width - 20 {
                debugLog("  -> Already maximized, shrinking to 50%")
                
                let newWidth = screenFrame.width * 0.5
                let newHeight = maxHeight * 0.7
                let newX = (screenFrame.width - newWidth) / 2
                let newY = menuBarHeight + (maxHeight - newHeight) / 2
                
                windowManager.setPosition(window: window, position: CGPoint(x: newX, y: newY))
                windowManager.setSize(window: window, size: CGSize(width: newWidth, height: newHeight))
            } else {
                debugLog("  -> Maximizing above taskbar")
                windowManager.maximizeAboveTaskbar(window: window, taskbarHeight: taskbarHeight)
            }
        }
        
        // Activate the app
        nsApp.activate(options: .activateIgnoringOtherApps)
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
        debugLog("HOVER(\(hovering)): \(item.app.name), windows=\(windowCount), showThumbnails=\(settings.showThumbnails), groupWindows=\(settings.groupWindows)")
        
        if hovering {
            // Show preview if showThumbnails is ON and there are windows
            let shouldShowPreview = settings.showThumbnails && windowCount > 0
            
            if shouldShowPreview {
                let app = item.app
                let targetScreen = screen
                let anchorX = currentFrame.midX != 0 ? currentFrame.midX : screen.frame.midX
                let specificWindow = item.window // For non-grouped mode, this is the specific window
                
                debugLog("  -> Scheduling preview in 0.2s")
                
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
