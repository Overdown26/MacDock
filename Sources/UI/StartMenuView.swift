import SwiftUI
import AppKit

/// Start menu view
struct StartMenuView: View {
    let dockApps: [DockApp]
    let onClose: () -> Void
    
    @ObservedObject var settings = SettingsManager.shared
    @State private var searchText = ""
    @State private var showAllApps = false
    @State private var allApps: [AppInfo] = []
    @State private var showPowerMenu = false
    
    struct AppInfo: Identifiable {
        let id: String
        let name: String
        let path: String
        let icon: NSImage?
    }
    
    var body: some View {
        ZStack {
            // Main start menu
            if !showAllApps {
                mainMenuView
            } else {
                // All apps view (replaces main menu)
                allAppsView
            }
        }
        .frame(width: 580, height: 520)
        .background(
            settings.backgroundColor
                .opacity(settings.backgroundOpacity)
                .background(.ultraThinMaterial)
        )
        .cornerRadius(12)
        .onAppear {
            loadAllApps() // Load apps on appear
        }
    }
    
    private var mainMenuView: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L("startMenu.title"))
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundColor(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.5))
                ZStack(alignment: .leading) {
                    if searchText.isEmpty {
                        Text(L("startMenu.search"))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    TextField("", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal)
            
            // All apps button
            Button(action: { showAllApps = true }) {
                HStack {
                    Image(systemName: "square.grid.3x3")
                    Text(L("startMenu.allApps"))
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .foregroundColor(.white)
                .padding()
                .background(Color.white.opacity(0.05))
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .padding()
            
            Divider()
                .background(Color.white.opacity(0.2))
            
            // Pinned apps
            ScrollView {
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible()),
                    GridItem(.flexible()),
                    GridItem(.flexible()),
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 12) {
                    ForEach(filteredDockApps) { app in
                        AppGridItem(app: app, onClose: onClose)
                    }
                }
                .padding()
            }
            
            Spacer()
            
            // Footer
            HStack {
                // User - opens System Settings > Users
                Button(action: openUserSettings) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.circle")
                            .font(.title2)
                        Text(NSUserName())
                            .font(.caption)
                    }
                    .foregroundColor(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                // Power menu
                Button(action: { showPowerMenu.toggle() }) {
                    Image(systemName: "power")
                        .font(.title3)
                        .foregroundColor(.white.opacity(0.7))
                        .frame(width: 32, height: 32)
                        .background(showPowerMenu ? Color.white.opacity(0.1) : Color.clear)
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showPowerMenu, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        PowerMenuItem(icon: "moon.fill", title: L("power.sleep"), action: sleepMac)
                        PowerMenuItem(icon: "arrow.clockwise", title: L("power.restart"), action: restartMac)
                        PowerMenuItem(icon: "power", title: L("power.shutdown"), action: shutdownMac)
                        Divider().padding(.vertical, 4)
                        PowerMenuItem(icon: "lock.fill", title: L("power.lock"), action: lockScreen)
                        PowerMenuItem(icon: "rectangle.portrait.and.arrow.right", title: L("power.logout"), action: logoutUser)
                    }
                    .padding(8)
                    .background(settings.backgroundColor.opacity(0.95))
                }
            }
            .padding()
            .background(settings.backgroundColor.opacity(settings.backgroundOpacity * 0.5))
        }
    }
    
    private var allAppsView: some View {
        VStack(spacing: 0) {
            // Header with back button
            HStack {
                Button(action: { showAllApps = false }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text(L("startMenu.back"))
                    }
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.7))
                
                Spacer()
                
                Text(L("startMenu.allApps"))
                    .font(.headline)
                    .foregroundColor(.white)
                
                Spacer()
                
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundColor(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.5))
                ZStack(alignment: .leading) {
                    if searchText.isEmpty {
                        Text(L("startMenu.search"))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    TextField("", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                }
            }
            .padding(10)
            .background(Color.white.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal)
            .padding(.bottom, 8)
            
            // Apps list
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(filteredAllApps) { app in
                        AllAppRow(app: app, onClose: onClose)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
    
    private var filteredDockApps: [DockApp] {
        if searchText.isEmpty {
            return dockApps
        }
        return dockApps.filter { $0.name.lowercased().contains(searchText.lowercased()) }
    }
    
    private var filteredAllApps: [AppInfo] {
        if searchText.isEmpty {
            return allApps
        }
        return allApps.filter { $0.name.lowercased().contains(searchText.lowercased()) }
    }
    
    private func loadAllApps() {
        let fileManager = FileManager.default
        var apps: [AppInfo] = []
        
        // Scan /Applications
        let applicationsPaths = ["/Applications", "/System/Applications"]
        
        for basePath in applicationsPaths {
            if let contents = try? fileManager.contentsOfDirectory(atPath: basePath) {
                for item in contents where item.hasSuffix(".app") {
                    let path = (basePath as NSString).appendingPathComponent(item)
                    let name = (item as NSString).deletingPathExtension
                    let icon = NSWorkspace.shared.icon(forFile: path)
                    
                    apps.append(AppInfo(
                        id: path,
                        name: name,
                        path: path,
                        icon: icon
                    ))
                }
            }
        }
        
        // Also scan ~/Applications
        let userAppsPath = NSHomeDirectory() + "/Applications"
        if let contents = try? fileManager.contentsOfDirectory(atPath: userAppsPath) {
            for item in contents where item.hasSuffix(".app") {
                let path = (userAppsPath as NSString).appendingPathComponent(item)
                let name = (item as NSString).deletingPathExtension
                let icon = NSWorkspace.shared.icon(forFile: path)
                
                apps.append(AppInfo(
                    id: path,
                    name: name,
                    path: path,
                    icon: icon
                ))
            }
        }
        
        allApps = apps.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
    
    // MARK: - Power Actions
    
    private func openUserSettings() {
        onClose()
        // Open System Settings > Users & Groups
        if let url = URL(string: "x-apple.systempreferences:com.apple.preferences.users") {
            NSWorkspace.shared.open(url)
        }
    }
    
    private func sleepMac() {
        onClose()
        // Put Mac to sleep using AppleScript
        let script = NSAppleScript(source: "tell application \"System Events\" to sleep")
        script?.executeAndReturnError(nil)
    }
    
    private func restartMac() {
        onClose()
        let script = NSAppleScript(source: "tell application \"System Events\" to restart")
        script?.executeAndReturnError(nil)
    }
    
    private func shutdownMac() {
        onClose()
        let script = NSAppleScript(source: "tell application \"System Events\" to shut down")
        script?.executeAndReturnError(nil)
    }
    
    private func lockScreen() {
        onClose()
        // Lock screen - multiple fallback methods
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            // Method 1: Use loginwindow via AppleScript (most reliable)
            let script = NSAppleScript(source: """
                tell application "System Events" to keystroke "q" using {command down, control down}
            """)
            var error: NSDictionary?
            script?.executeAndReturnError(&error)
            
            // Method 2: Fallback to pmset if needed
            if error != nil {
                let task = Process()
                task.launchPath = "/usr/bin/pmset"
                task.arguments = ["displaysleepnow"]
                try? task.run()
            }
        }
    }
    
    private func logoutUser() {
        onClose()
        let script = NSAppleScript(source: "tell application \"System Events\" to log out")
        script?.executeAndReturnError(nil)
    }
}

// MARK: - App Grid Item

struct AppGridItem: View {
    let app: DockApp
    let onClose: () -> Void
    @State private var isHovered = false
    
    var body: some View {
        Button(action: launchApp) {
            VStack(spacing: 4) {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 36, height: 36)
                }
                Text(app.name)
                    .font(.system(size: 10))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(width: 70, height: 70)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovered ? Color.white.opacity(0.1) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
    
    private func launchApp() {
        let url = URL(fileURLWithPath: app.path)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        onClose()
    }
}

// MARK: - All App Row

struct AllAppRow: View {
    let app: StartMenuView.AppInfo
    let onClose: () -> Void
    @ObservedObject var pinnedAppsManager = PinnedAppsManager.shared
    @State private var isHovered = false
    
    var body: some View {
        Button(action: launchApp) {
            HStack(spacing: 12) {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 28, height: 28)
                }
                Text(app.name)
                    .foregroundColor(.white)
                Spacer()
                
                // Show pin indicator
                if pinnedAppsManager.isPinned(bundleId: bundleId) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isHovered ? Color.white.opacity(0.1) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            if pinnedAppsManager.isPinned(bundleId: bundleId) {
                Button("Taskbar'dan Kaldır") {
                    pinnedAppsManager.unpin(bundleId: bundleId)
                }
            } else {
                Button("Taskbar'a Sabitle") {
                    pinnedAppsManager.pin(bundleId: bundleId, name: app.name, path: app.path)
                }
            }
            
            Divider()
            
            Button("Başlat") {
                launchApp()
            }
        }
    }
    
    private var bundleId: String {
        // Get bundle identifier from app path
        if let bundle = Bundle(path: app.path) {
            return bundle.bundleIdentifier ?? app.id
        }
        return app.id
    }
    
    private func launchApp() {
        let url = URL(fileURLWithPath: app.path)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        onClose()
    }
}

// MARK: - Power Menu Item

struct PowerMenuItem: View {
    let icon: String
    let title: String
    let action: () -> Void
    
    @State private var isHovered = false
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .frame(width: 20)
                Text(title)
                Spacer()
            }
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isHovered ? Color.white.opacity(0.1) : Color.clear)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
