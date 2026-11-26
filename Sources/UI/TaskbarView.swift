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
    
    private let taskbarHeight: CGFloat = Win11.barHeight
    @State private var showTray = true
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Start, search, task view and apps: centred on the screen, as in Windows 11
                centerGroup(width: geometry.size.width)
                    .frame(maxWidth: .infinity,
                           alignment: settings.iconAlignment == .center ? .center : .leading)
                    .padding(.horizontal, 8)
                
                // Tray, status, clock and show desktop
                HStack(spacing: 0) {
                    Spacer()
                    rightGroup
                }
            }
            .frame(width: geometry.size.width, height: taskbarHeight)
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
            .background(Win11.bar.opacity(0.88))
            .background(.regularMaterial)
            .overlay(alignment: .top) { Rectangle().fill(Win11.barBorder).frame(height: 1) }
            .environment(\.colorScheme, .light)
            .font(Win11.font(12))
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
    
    // MARK: - Groups
    
    /// One icon in the middle of the bar: a running app (or window), or a pinned app not running
    private enum Entry: Identifiable {
        case running(TaskbarItem)
        case launcher(PinnedAppsManager.PinnedApp)
        
        var id: String {
            switch self {
            case .running(let item): return item.id
            case .launcher(let app): return "pinned_" + app.id
            }
        }
    }
    
    /// Pinned apps keep their place whether they run or not; the rest follow
    private var entries: [Entry] {
        var running = taskbarItems
        var result: [Entry] = []
        for pinned in pinnedAppsManager.pinnedApps {
            let own = running.filter { $0.app.id == pinned.id }
            if own.isEmpty {
                result.append(.launcher(pinned))
            } else {
                result.append(contentsOf: own.map { .running($0) })
                running.removeAll { $0.app.id == pinned.id }
            }
        }
        return result + running.map { .running($0) }
    }
    
    private func centerGroup(width: CGFloat) -> some View {
        let list = entries
        let slot = Win11.buttonSize + Win11.spacing
        let rightSide: CGFloat = 260
        // The search box becomes a button when the icons would reach the tray
        let wide = CGFloat(list.count + 3) * slot + Win11.searchWidth
        let showsBox = (width - wide) / 2 > rightSide
        let fixed = CGFloat(showsBox ? 3 : 4) * slot + (showsBox ? Win11.searchWidth : 0)
        let available = width - fixed - 2 * rightSide
        let itemWidth = min(Win11.buttonSize, max(28, available / CGFloat(max(list.count, 1)) - Win11.spacing))
        
        return HStack(spacing: Win11.spacing) {
            StartButton(onTap: toggleStartMenu)
            SearchButton(isWide: showsBox, onTap: toggleStartMenu)
            TaskViewButton()
            ForEach(list) { entry in
                switch entry {
                case .running(let item):
                    TaskbarItemView(item: item, itemWidth: itemWidth, itemFrame: nil,
                                    screen: screen, appMonitor: appMonitor)
                case .launcher(let app):
                    PinnedAppButton(pinnedApp: app, isRunning: isAppRunning(bundleId: app.id),
                                    runningApp: getRunningApp(bundleId: app.id), appMonitor: appMonitor)
                }
            }
            TrashButton()
        }
    }
    
    private var rightGroup: some View {
        HStack(spacing: 0) {
            if !trayManager.trayApps.isEmpty {
                Button(action: { showTray.toggle() }) {
                    Image(systemName: showTray ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11)).foregroundColor(Win11.text)
                        .win11Button(width: 26)
                }
                .buttonStyle(.plain)
                .help("Hidden icons")
                
                if showTray {
                    SystemTraySection(appMonitor: appMonitor)
                }
            }
            
            SystemStatusSection()
            
            if settings.showClock {
                ClockSection(time: currentTime, date: currentDate)
            }
            
            ShowDesktopButton()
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
    
    // MARK: - Clock
    
    private func startClock() {
        updateTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            updateTime()
        }
    }
    
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        currentTime = formatter.string(from: Date())
        formatter.dateFormat = "M/d/yyyy"
        currentDate = formatter.string(from: Date())
    }
    
    // MARK: - Start Menu
    
    private func toggleStartMenu() {
        startMenuController.toggle(near: screen, taskbarHeight: taskbarHeight)
    }
}

// MARK: - Start Button

struct StartButton: View {
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            StartLogo().win11Button()
        }
        .buttonStyle(.plain)
        .help("Start (⌘)")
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

// MARK: - Search and Task View

/// Opens the Start menu, whose search field takes the keyboard
struct SearchButton: View {
    let isWide: Bool
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            if isWide {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 14))
                        .foregroundColor(Win11.text)
                    Text("Search").font(Win11.font(14)).foregroundColor(Win11.secondaryText)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .frame(width: Win11.searchWidth, height: 32)
                .background(Capsule().fill(Color.white))
                .overlay(Capsule().stroke(Color.black.opacity(0.09), lineWidth: 1))
                .frame(height: Win11.barHeight)
                .contentShape(Rectangle())
            } else {
                Image(systemName: "magnifyingglass").font(.system(size: 18))
                    .foregroundColor(Win11.text).win11Button()
            }
        }
        .buttonStyle(.plain)
        .help("Search")
    }
}

/// Windows' Task View corresponds to Mission Control
struct TaskViewButton: View {
    var body: some View {
        Button {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
        } label: {
            Image(systemName: "rectangle.on.rectangle").font(.system(size: 17))
                .foregroundColor(Win11.text).win11Button()
        }
        .buttonStyle(.plain)
        .help("Task View")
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
                        .frame(width: 16, height: 16)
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
        .win11Button(width: 28)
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
    
    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(time)
            Text(date)
        }
        .font(Win11.font(12))
        .foregroundColor(Win11.text)
        .fixedSize()
        .padding(.horizontal, 8)
        .modifier(Win11Button(width: 84))
    }
}

// MARK: - Trash Button

struct TrashButton: View {
    @State private var trashCount: Int = 0
    @State private var timer: Timer?
    
    var body: some View {
        Button(action: {}) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: trashCount > 0 ? "trash.fill" : "trash")
                    .font(.system(size: 19))
                    .foregroundColor(Win11.text)
                
                // Trash count badge
                if trashCount > 0 {
                    BadgeView(count: min(trashCount, 99))
                        .offset(x: 6, y: -4)
                }
            }
        }
        .buttonStyle(.plain)
        .win11Button()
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
                .fill(isHovered ? Win11.idleIndicator : Color.clear)
                .frame(width: 1, height: 16)
                .frame(width: 10, height: Win11.barHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("Show Desktop")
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
    
    var body: some View {
        Button(action: openNewWindow) {
            if let icon = pinnedApp.icon {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Win11.iconSize, height: Win11.iconSize)
                    .win11Button()
            }
        }
        .buttonStyle(.plain)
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
