import SwiftUI
import AppKit

/// Start menu view
struct StartMenuView: View {
    let dockApps: [DockApp]
    let onClose: () -> Void
    
    @ObservedObject var settings = SettingsManager.shared
    @State private var searchText = ""
    @State private var allApps: [AppInfo] = []
    @State private var showPowerMenu = false
    @FocusState private var searchFocused: Bool
    
    struct AppInfo: Identifiable {
        let id: String
        let name: String
        let path: String
        let icon: NSImage?
    }
    
    var body: some View {
        mainMenuView
        .frame(width: 580, height: 520)
        .clipShape(RoundedRectangle(cornerRadius: MacStyle.panelCorner, style: .continuous))
        .macGlass(cornerRadius: MacStyle.panelCorner)
        .padding(MacStyle.panelMargin)
        .onExitCommand(perform: onClose)
        .onAppear {
            loadAllApps() // Load apps on appear
            DispatchQueue.main.async { searchFocused = true }
        }
    }
    
    private var mainMenuView: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L("startMenu.title"))
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(.primary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()
            
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                ZStack(alignment: .leading) {
                    if searchText.isEmpty {
                        Text(L("startMenu.search"))
                            .foregroundColor(.secondary)
                    }
                    TextField("", text: $searchText)
                        .focused($searchFocused)
                        .onSubmit(openFirstMatch)
                        .textFieldStyle(.plain)
                        .foregroundColor(.primary)
                }
            }
            .padding(10)
            .background(MacStyle.hover, in: Capsule())
            .padding(.horizontal)
            
            // Always a list: pinned apps first, then everything; typing filters it
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if searchText.isEmpty {
                        if !dockApps.isEmpty {
                            listHeader("Pinned")
                            ForEach(dockApps) { app in
                                AllAppRow(app: AppInfo(id: app.path, name: app.name, path: app.path, icon: app.icon),
                                          onClose: onClose)
                            }
                        }
                        listHeader(L("startMenu.allApps"))
                    }
                    ForEach(filteredAllApps) { app in
                        AllAppRow(app: app, onClose: onClose)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            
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
                    .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                
                Spacer()
                
                // Power menu
                Button(action: { showPowerMenu.toggle() }) {
                    Image(systemName: "power")
                        .font(.title3)
                        .foregroundColor(.secondary)
                        .frame(width: 32, height: 32)
                        .background(showPowerMenu ? MacStyle.selected : Color.clear, in: Circle())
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
                }
            }
            .padding()
        }
    }
    
    private func listHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 12)
            .padding(.top, 6)
    }
    
    /// Return opens the first match, as in Windows
    private func openFirstMatch() {
        guard !searchText.isEmpty, let app = filteredAllApps.first else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app.path),
                                           configuration: NSWorkspace.OpenConfiguration())
        onClose()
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
                    .foregroundColor(.primary)
                Spacer()
                
                // Show pin indicator
                if pinnedAppsManager.isPinned(bundleId: bundleId) {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: MacStyle.itemCorner, style: .continuous)
                    .fill(isHovered ? MacStyle.hover : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            if pinnedAppsManager.isPinned(bundleId: bundleId) {
                Button("Remove from Taskbar") {
                    pinnedAppsManager.unpin(bundleId: bundleId)
                }
            } else {
                Button("Pin to Taskbar") {
                    pinnedAppsManager.pin(bundleId: bundleId, name: app.name, path: app.path)
                }
            }
            
            Divider()
            
            Button("Open") {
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
            .foregroundColor(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isHovered ? MacStyle.hover : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
