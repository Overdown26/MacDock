import SwiftUI
import AppKit

/// Main taskbar view
struct TaskbarView: View {
    @ObservedObject var appMonitor: AppMonitor
    @ObservedObject var settings = SettingsManager.shared
    @ObservedObject var trayManager = TrayManager.shared
    @ObservedObject var blacklistManager = BlacklistManager.shared
    @ObservedObject var pinnedAppsManager = PinnedAppsManager.shared
    
    let screen: NSScreen
    
    @State private var currentTime = ""
    @State private var currentDate = ""
    @State private var timer: Timer?
    
    private let startMenuController = StartMenuController.shared
    
    private let taskbarHeight: CGFloat = 44
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                HStack(spacing: 0) {
                    // Left section: Start + Pinned apps
                    HStack(spacing: 2) {
                        StartButton(onTap: toggleStartMenu)
                        
                        // Pinned apps
                        if !pinnedAppsManager.pinnedApps.isEmpty {
                            HStack(spacing: 0) {
                                ForEach(pinnedAppsManager.pinnedApps) { pinnedApp in
                                    PinnedAppButton(
                                        pinnedApp: pinnedApp,
                                        isRunning: isAppRunning(bundleId: pinnedApp.id),
                                        runningApp: getRunningApp(bundleId: pinnedApp.id),
                                        appMonitor: appMonitor
                                    )
                                }
                            }
                        }
                        
                    }
                    .modifier(TaskbarGroup())
                    
                    // Center section: Running apps (alignment controlled by setting)
                    if settings.iconAlignment == .center {
                        Spacer(minLength: 6)
                    } else {
                        Spacer().frame(width: 6)
                    }
                    
                    HStack(spacing: 2) {
                        ForEach(taskbarItems) { item in
                            TaskbarItemView(
                                item: item,
                                itemWidth: calculateItemWidth(containerWidth: geometry.size.width),
                                itemFrame: nil,
                                screen: screen,
                                appMonitor: appMonitor
                            )
                            .frame(width: calculateItemWidth(containerWidth: geometry.size.width))
                        }
                    }
                    .modifier(TaskbarGroup(isVisible: !taskbarItems.isEmpty))
                    
                    Spacer(minLength: 6)
                    
                    // Right section: Tray + Trash + Clock + Show Desktop
                    HStack(spacing: 0) {
                        // Divider before tray
                        if !trayManager.trayApps.isEmpty {
                            TaskbarDivider()
                        }
                        
                        SystemTraySection(appMonitor: appMonitor)
                        
                        TrashButton()
                        
                        if settings.showClock {
                            TaskbarDivider()
                            ClockSection(time: currentTime, date: currentDate)
                        }
                        
                        ShowDesktopButton()
                    }
                    .modifier(TaskbarGroup())
                }
                .padding(.horizontal, 6)
                .contentShape(Rectangle()) // Make empty area clickable
                .contextMenu {
                    Button("Settings") {
                        SettingsWindowController.shared.showSettings()
                    }
                    Divider()
                    Button("Quit MacDock") {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
            .frame(height: taskbarHeight)
        }
        .frame(height: taskbarHeight)
        .onAppear {
            if settings.showClock {
                startClock()
            }
        }
        .onChange(of: settings.showClock) { showClock in
            if showClock {
                startClock()
            } else {
                timer?.invalidate()
            }
        }
        .onDisappear {
            timer?.invalidate()
        }
    }
    
    // Check if a pinned app is running
    private func isAppRunning(bundleId: String) -> Bool {
        return appMonitor.runningApps.contains { $0.id == bundleId }
    }
    
    // Get running app by bundle ID
    private func getRunningApp(bundleId: String) -> RunningApp? {
        return appMonitor.runningApps.first { $0.id == bundleId }
    }
    
    // MARK: - Computed Properties
    
    private var taskbarItems: [TaskbarItem] {
        var items: [TaskbarItem] = []
        
        // Filter apps - show all apps that have windows (including pinned apps)
        let filteredApps = appMonitor.runningApps.compactMap { app -> RunningApp? in
            // Skip blacklisted apps
            if blacklistManager.isBlacklisted(bundleId: app.id) {
                return nil
            }
            
            // Skip tray-pinned apps that are hidden
            if trayManager.isInTray(bundleId: app.id) {
                if let nsApp = app.nsApp, nsApp.isHidden {
                    return nil
                }
            }
            
            // Filter windows to only those on this screen (if setting enabled)
            var windowsToShow = app.windows
            
            if settings.showWindowsOnCurrentMonitorOnly {
                windowsToShow = app.windows.filter { window in
                    isWindowOnScreen(window: window, screen: screen)
                }
            }
            
            // Skip if no windows to show on this screen
            if windowsToShow.isEmpty {
                return nil
            }
            
            // For tray apps, check if any visible (non-minimized) window on this screen
            if trayManager.isInTray(bundleId: app.id) {
                let hasVisibleWindow = windowsToShow.contains { !$0.isMinimized }
                if !hasVisibleWindow {
                    return nil
                }
            }
            
            // Create a modified app with only the windows on this screen
            var filteredApp = app
            filteredApp.windows = windowsToShow
            return filteredApp
        }
        
        // Create items based on grouping setting
        if settings.groupWindows {
            // Grouped mode: one item per app
            for app in filteredApps {
                items.append(TaskbarItem(id: "\(app.id)_\(screen.hash)", app: app, window: nil))
            }
        } else {
            // Separate mode: one item per window
            for app in filteredApps {
                // Sort windows by ID to ensure consistent order
                let sortedWindows = app.windows.sorted { $0.id < $1.id }
                for window in sortedWindows {
                    items.append(TaskbarItem(id: window.id, app: app, window: window))
                }
            }
        }
        
        // Sort all items by ID for stable order
        return items.sorted { $0.id < $1.id }
    }
    
    /// Check if a window is on the given screen
    private func isWindowOnScreen(window: AppWindow, screen: NSScreen) -> Bool {
        let windowCenterX = window.position.x + window.size.width / 2
        let windowCenterY = window.position.y + window.size.height / 2
        
        // Get screen bounds - need to convert between coordinate systems
        // AX coordinates: (0,0) at top-left of primary screen, y increases DOWN
        // NSScreen frame: (0,0) at bottom-left of primary screen, y increases UP
        let primaryScreen = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main!
        let primaryHeight = primaryScreen.frame.height
        
        // Convert screen frame to AX coordinates
        let screenMinX = screen.frame.minX
        let screenMaxX = screen.frame.maxX
        let screenTopInAX = primaryHeight - screen.frame.maxY
        let screenBottomInAX = primaryHeight - screen.frame.minY
        
        // Check if window center is within screen bounds
        let isInXRange = windowCenterX >= screenMinX && windowCenterX < screenMaxX
        let isInYRange = windowCenterY >= screenTopInAX && windowCenterY < screenBottomInAX
        
        return isInXRange && isInYRange
    }
    
    private var iconAlignment: Alignment {
        switch settings.iconAlignment {
        case .left: return .leading
        case .center: return .center
        }
    }
    
    // MARK: - Layout Calculations
    
    private func calculateItemWidth(containerWidth: CGFloat) -> CGFloat {
        // Calculate space used by pinned apps and other elements
        let pinnedAppsWidth = CGFloat(pinnedAppsManager.pinnedApps.count) * 50.0 // Approximate pinned app width
        let reservedWidth: CGFloat = 300 + pinnedAppsWidth // Start button, tray, clock, divider
        let availableWidth = max(containerWidth - reservedWidth, 100)
        
        let itemCount = CGFloat(max(taskbarItems.count, 1))
        let standardWidth = CGFloat(settings.taskbarItemWidth)
        let minWidth = CGFloat(settings.taskbarItemMinWidth)
        
        // If all items fit at standard width, use standard width
        let totalNeededWidth = itemCount * standardWidth
        
        if totalNeededWidth <= availableWidth {
            return standardWidth
        }
        
        // Otherwise, shrink items to fit
        let calculatedWidth = availableWidth / itemCount
        return max(calculatedWidth, minWidth)
    }
    
    // MARK: - Clock
    
    private func startClock() {
        updateTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            updateTime()
        }
    }
    
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        currentTime = formatter.string(from: Date())
        formatter.dateFormat = "dd/MM/yyyy"
        currentDate = formatter.string(from: Date())
    }
    
    // MARK: - Start Menu
    
    private func toggleStartMenu() {
        startMenuController.toggle(near: screen, taskbarHeight: taskbarHeight)
    }
}

// MARK: - Glass group

/// A floating glass capsule holding related items
struct TaskbarGroup: ViewModifier {
    var isVisible = true
    
    func body(content: Content) -> some View {
        if isVisible {
            content
                .padding(.horizontal, 6)
                .frame(height: 44) // full height stays clickable
                .background(
                    Color.clear
                        .frame(height: MacStyle.barHeight)
                        .macGlass(cornerRadius: MacStyle.barCorner)
                )
                .modifier(TaskbarForeground())
        }
    }
}

/// Text and symbols follow the same appearance as the glass behind them
private struct TaskbarForeground: ViewModifier {
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.colorScheme) private var systemScheme
    
    func body(content: Content) -> some View {
        content.environment(\.colorScheme, MacStyle.scheme(for: settings, system: systemScheme))
    }
}

// MARK: - Start Button

struct StartButton: View {
    let onTap: () -> Void
    @State private var isHovered = false
    
    var body: some View {
        Button(action: onTap) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(isHovered ? .primary : .primary.opacity(0.85))
                .scaleEffect(isHovered ? 1.1 : 1.0)
        }
        .buttonStyle(.plain)
        .frame(width: 32, height: 44)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("Settings") {
                SettingsWindowController.shared.showSettings()
            }
            Divider()
            Button("Quit MacDock") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

// MARK: - Vertical Divider

struct TaskbarDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.15))
            .frame(width: 1, height: 24)
            .padding(.horizontal, 2)
    }
}

// MARK: - System Tray Section

struct SystemTraySection: View {
    @ObservedObject var appMonitor: AppMonitor
    @ObservedObject var trayManager = TrayManager.shared
    @ObservedObject var badgeManager = BadgeManager.shared
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(trayManager.trayApps) { trayApp in
                TrayAppButton(trayApp: trayApp, badgeCount: badgeManager.getBadge(for: trayApp.id))
            }
        }
    }
}

struct TrayAppButton: View {
    let trayApp: TrayManager.TrayApp
    let badgeCount: Int
    @State private var isHovered = false
    @ObservedObject var settings = SettingsManager.shared
    
    var body: some View {
        Button(action: { TrayManager.shared.activateTrayApp(trayApp) }) {
            ZStack(alignment: .topTrailing) {
                if let icon = trayApp.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 20, height: 20)
                        .opacity(trayApp.isRunning ? 1.0 : 0.4)
                        .scaleEffect(isHovered ? 1.1 : 1.0)
                }
                
                // Badge
                if settings.showAppBadges && badgeCount != 0 {
                    BadgeView(count: badgeCount)
                        .offset(x: 6, y: -2)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(width: 32, height: 44)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .help(trayApp.name)
        .contextMenu {
            Button("Show") {
                TrayManager.shared.activateTrayApp(trayApp)
            }
            Divider()
            Button("Remove from Tray") {
                TrayManager.shared.removeFromTray(bundleId: trayApp.id)
            }
        }
    }
}

// MARK: - Clock Section

struct ClockSection: View {
    let time: String
    let date: String
    @State private var isHovered = false
    
    var body: some View {
        VStack(spacing: 0) {
            Text(time)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.primary)
            Text(date)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 8)
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Trash Button

struct TrashButton: View {
    @State private var isHovered = false
    @State private var trashCount: Int = 0
    @State private var timer: Timer?
    
    var body: some View {
        Button(action: {}) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: trashCount > 0 ? "trash.fill" : "trash")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isHovered ? .primary : .primary.opacity(0.8))
                    .scaleEffect(isHovered ? 1.1 : 1.0)
                
                // Trash count badge
                if trashCount > 0 {
                    BadgeView(count: min(trashCount, 99))
                        .offset(x: 6, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(width: 32, height: 44)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("Open in Finder") {
                NSWorkspace.shared.open(trashURL)
            }
            Divider()
            Button("Empty Trash") {
                emptyTrash()
            }
            .disabled(trashCount == 0)
        }
        .onTapGesture(count: 2) {
            NSWorkspace.shared.open(trashURL)
        }
        .help("Trash\(trashCount > 0 ? " (\(trashCount) \(trashCount == 1 ? "item" : "items"))" : "")")
        .onAppear {
            updateTrashCount()
            timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { _ in
                updateTrashCount()
            }
        }
        .onDisappear {
            timer?.invalidate()
        }
    }
    
    private var trashURL: URL {
        FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")
    }
    
    private func updateTrashCount() {
        let trashPath = NSHomeDirectory() + "/.Trash"
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: trashPath) {
            trashCount = contents.filter { !$0.hasPrefix(".") }.count
        }
    }
    
    private func emptyTrash() {
        let script = """
        tell application "Finder"
            empty trash
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
            updateTrashCount()
        }
    }
}

// MARK: - Show Desktop Button

struct ShowDesktopButton: View {
    @State private var isHovered = false
    
    var body: some View {
        Button(action: showDesktop) {
            Rectangle()
                .fill(isHovered ? Color.primary.opacity(0.35) : Color.primary.opacity(0.18))
                .frame(width: 5, height: 22)
                .cornerRadius(2.5)
        }
        .buttonStyle(.plain)
        .frame(height: 44)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) {
                isHovered = hovering
            }
        }
        .help("Show Desktop")
        .padding(.leading, 2)
    }
    
    private func showDesktop() {
        // Hide all applications at once using AppleScript (fastest method)
        let script = NSAppleScript(source: """
            tell application "System Events"
                set visible of every process whose visible is true to false
            end tell
        """)
        script?.executeAndReturnError(nil)
        
        // Activate Finder to show desktop
        if let finder = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.finder" }) {
            finder.activate(options: [])
        }
    }
}

// MARK: - Pinned App Button (Launcher only - always opens new window)

struct PinnedAppButton: View {
    let pinnedApp: PinnedAppsManager.PinnedApp
    let isRunning: Bool
    let runningApp: RunningApp?
    @ObservedObject var appMonitor: AppMonitor
    
    @State private var isHovered = false
    
    var body: some View {
        Button(action: openNewWindow) {
            if let icon = pinnedApp.icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 28, height: 28)
                    .scaleEffect(isHovered ? 1.1 : 1.0)
            }
        }
        .buttonStyle(.plain)
        .frame(width: 32, height: 44)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("Remove from Taskbar") {
                PinnedAppsManager.shared.unpin(bundleId: pinnedApp.id)
            }
        }
        .help(pinnedApp.name)
    }
    
    /// Always open a NEW window - pinned icons are launchers
    private func openNewWindow() {
        let bundleId = pinnedApp.id
        
        // Special case: Finder
        if bundleId == "com.apple.finder" {
            openNewFinderWindow()
            return
        }
        
        // Special case: Browsers - use --new-window
        let browserBundleIds = [
            "com.microsoft.edgemac",
            "com.google.Chrome",
            "org.mozilla.firefox",
            "com.brave.Browser",
            "com.operasoftware.Opera",
            "com.apple.Safari"
        ]
        
        if browserBundleIds.contains(bundleId) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = ["-na", pinnedApp.path, "--args", "--new-window"]
            try? process.run()
            refreshTaskbar()
            return
        }
        
        // Other apps: Open with -n flag (new instance) or activate and Cmd+N
        if isRunning {
            // App is running - activate and send Cmd+N for new window
            if let nsApp = runningApp?.nsApp {
                nsApp.activate(options: .activateIgnoringOtherApps)
                
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.sendCmdN()
                }
            }
        } else {
            // App not running - launch it
            let url = URL(fileURLWithPath: pinnedApp.path)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config)
        }
        
        refreshTaskbar()
    }
    
    private func openNewFinderWindow() {
        let homeURL = URL(fileURLWithPath: NSHomeDirectory())
        if let finderURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.open([homeURL], withApplicationAt: finderURL, configuration: config)
        }
        refreshTaskbar()
    }
    
    private func sendCmdN() {
        let script = """
        tell application "System Events"
            keystroke "n" using {command down}
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }
    
    private func refreshTaskbar() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            appMonitor.updateRunningApps()
        }
    }
}
