import SwiftUI
import AppKit

struct AppInfo: Identifiable, Comparable {
    let id = UUID()
    let name: String
    let path: String
    let icon: NSImage
    
    static func < (lhs: AppInfo, rhs: AppInfo) -> Bool {
        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}

struct StartMenuView: View {
    let dockApps: [DockApp]
    @Binding var isShowing: Bool
    
    @ObservedObject private var pinnedManager = PinnedAppsManager.shared
    @State private var showAllApps = false
    @State private var allApps: [AppInfo] = []
    
    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    
    // Combine macOS Dock apps + User Pinned apps
    var displayedApps: [DockApp] {
        var apps = dockApps
        
        for pinned in pinnedManager.pinnedApps {
            // Avoid duplicates (check by path)
            if !apps.contains(where: { $0.path == pinned.path }) {
                apps.append(pinned)
            }
        }
        
        return apps
    }
    
    var body: some View {
        ZStack {
            // Main menu
            mainMenuContent
            
            // All Apps overlay
            if showAllApps {
                AllAppsView(apps: allApps, isShowing: $showAllApps, onLaunch: { app in
                    launchAppByPath(app.path, name: app.name)
                })
                .transition(.move(edge: .trailing))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: showAllApps)
    }
    
    private var mainMenuContent: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                Text("Uygulama, ayar ve belge arayın")
                    .foregroundColor(.gray)
                    .font(.system(size: 14))
                Spacer()
            }
            .padding(12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(8)
            .padding()
            
            // All Apps button - PROMINENT
            Button(action: {
                loadAllApps()
                showAllApps = true
            }) {
                HStack {
                    Image(systemName: "square.grid.3x3")
                        .font(.system(size: 16))
                    Text("Tüm Uygulamalar")
                        .font(.system(size: 14, weight: .medium))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.1))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal)
            .padding(.bottom, 8)
            
            // Pinned section
            VStack(alignment: .leading, spacing: 12) {
                Text("Sabitlenmiş")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                
                // Grid of pinned apps
                if displayedApps.isEmpty {
                    Text("macOS Dock'ta sabitlenmiş uygulama bulunamadı")
                        .foregroundColor(.white.opacity(0.6))
                        .font(.system(size: 12))
                        .padding()
                }
                
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(displayedApps) { app in
                        VStack(spacing: 8) {
                            Image(nsImage: app.icon)
                                .resizable()
                                .frame(width: 40, height: 40)
                            
                            Text(app.name)
                                .font(.system(size: 11))
                                .foregroundColor(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(height: 30)
                        }
                        .frame(width: 80)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.0))
                        )
                        .onTapGesture {
                            launchApp(app)
                        }
                        .contextMenu {
                            Button("Sabitlemeyi Kaldır") {
                                PinnedAppsManager.shared.unpinApp(path: app.path)
                            }
                        }
                    }
                }
            }
            .padding()
            
            Spacer()
            
            // Bottom section (User + Power)
            HStack {
                // User info
                HStack(spacing: 8) {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.white)
                    
                    Text(NSUserName())
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                }
                
                Spacer()
                
                // Power button
                Button(action: {}) {
                    Image(systemName: "power")
                        .font(.system(size: 18))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color.black.opacity(0.2))
        }
        .frame(width: 600, height: 650)
        .background(
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                .overlay(Color.black.opacity(0.5))
        )
        .cornerRadius(12)
        .shadow(radius: 20)
    }
    
    private func launchApp(_ app: DockApp) {
        launchAppByPath(app.path, name: app.name)
    }
    
    private func launchAppByPath(_ path: String, name: String) {
        let url = URL(fileURLWithPath: path)
        NSWorkspace.shared.openApplication(
            at: url,
            configuration: NSWorkspace.OpenConfiguration(),
            completionHandler: { _, error in
                if let error = error {
                    print("❌ Failed to launch \(name): \(error)")
                } else {
                    print("✅ Launched \(name)")
                    isShowing = false
                    showAllApps = false
                }
            }
        )
    }
    
    private func loadAllApps() {
        guard allApps.isEmpty else { return } // Only load once
        
        let fileManager = FileManager.default
        let applicationsPath = "/Applications"
        
        guard let contents = try? fileManager.contentsOfDirectory(atPath: applicationsPath) else {
            return
        }
        
        var apps: [AppInfo] = []
        
        for item in contents {
            guard item.hasSuffix(".app") else { continue }
            
            let fullPath = "\(applicationsPath)/\(item)"
            let name = item.replacingOccurrences(of: ".app", with: "")
            
            // Get app icon
            let icon = NSWorkspace.shared.icon(forFile: fullPath)
            apps.append(AppInfo(name: name, path: fullPath, icon: icon))
        }
        
        allApps = apps.sorted()
    }
}

// MARK: - All Apps View
struct AllAppsView: View {
    let apps: [AppInfo]
    @Binding var isShowing: Bool
    let onLaunch: (AppInfo) -> Void
    
    @State private var searchText = ""
    
    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    
    var filteredApps: [AppInfo] {
        if searchText.isEmpty {
            return apps
        }
        return apps.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Button(action: {
                    isShowing = false
                }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
                .buttonStyle(.plain)
                
                Text("Tüm Uygulamalar")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                
                Spacer()
            }
            .padding()
            .background(Color.black.opacity(0.3))
            
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.gray)
                TextField("Uygulama ara...", text: $searchText)
                    .textFieldStyle(.plain)
                    .foregroundColor(.white)
                
                if !searchText.isEmpty {
                    Button(action: {
                        searchText = ""
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(8)
            .padding()
            
            // Apps grid
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(filteredApps) { app in
                        VStack(spacing: 8) {
                            Image(nsImage: app.icon)
                                .resizable()
                                .frame(width: 40, height: 40)
                            
                            Text(app.name)
                                .font(.system(size: 11))
                                .foregroundColor(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(height: 30)
                        }
                        .frame(width: 80)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.0))
                        )
                        .onTapGesture {
                            onLaunch(app)
                        }
                        .contextMenu {
                            Button(action: {
                                if PinnedAppsManager.shared.isPinned(path: app.path) {
                                    PinnedAppsManager.shared.unpinApp(path: app.path)
                                } else {
                                    PinnedAppsManager.shared.pinApp(path: app.path)
                                }
                            }) {
                                Text(PinnedAppsManager.shared.isPinned(path: app.path) ? "Başlangıçtan Kaldır" : "Başlangıca Sabitle")
                                Image(systemName: "pin")
                            }
                        }
                    }
                }
                .padding()
            }
            
            Text("\(filteredApps.count) uygulama")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.6))
                .padding(.bottom, 8)
        }
        .frame(width: 600, height: 650)
        .background(
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                .overlay(Color.black.opacity(0.5))
        )
        .cornerRadius(12)
        .shadow(radius: 20)
    }
}
