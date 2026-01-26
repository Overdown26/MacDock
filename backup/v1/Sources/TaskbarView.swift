import SwiftUI
import AppKit

struct TaskbarView: View {
    @ObservedObject var monitor: WorkspaceMonitor
    @ObservedObject var trayManager: SystemTrayManager
    @State private var hoveredApp: RunningApp?
    @State private var showStartMenu = false
    @State private var dockApps: [DockApp] = []
    @State private var currentTime = ""
    
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // Main taskbar
            HStack(spacing: 0) {
                // Start menu button - Windows 11 style
                Button(action: {
                    showStartMenu.toggle()
                }) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                .background(showStartMenu ? Color.white.opacity(0.15) : Color.clear)
                
                Spacer()
                
                // Running applications ONLY (centered like Windows 11)
                HStack(spacing: 0) {
                    ForEach(monitor.runningApps) { app in
                        RunningAppButton(
                            app: app,
                            isHovered: hoveredApp?.id == app.id,
                            trayManager: trayManager
                        )
                        .onHover { isHovered in
                            hoveredApp = isHovered ? app : nil
                        }
                    }
                }
                
                Spacer()
                
                // System Tray Area (right side)
                HStack(spacing: 4) {
                    // Tray icons
                    ForEach(trayManager.trayApps.filter({ $0.isRunning })) { trayApp in
                        if let icon = trayApp.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 20, height: 20)
                                .padding(6)
                                .onTapGesture {
                                    activateTrayApp(trayApp)
                                }
                        }
                    }
                    
                    Divider()
                        .frame(height: 24)
                        .background(Color.white.opacity(0.2))
                        .padding(.horizontal, 4)
                    
                    // Clock
                    VStack(spacing: 2) {
                        Text(currentTime.split(separator: "\n")[0])
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                        Text(currentTime.split(separator: "\n")[1])
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                    }
                    .frame(width: 60)
                    .padding(.horizontal, 8)
                    .onTapGesture {
                        // Open notification center
                    }
                    
                    // Show Desktop button (thin line)
                    Rectangle()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 6, height: 48)
                        .overlay(
                            Rectangle()
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .onTapGesture {
                            showDesktop()
                        }
                }
            }
            .frame(height: 48)
            .background(
                VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                    .overlay(Color.black.opacity(0.3))
            )
            
            // Start Menu Popup
            if showStartMenu {
                VStack {
                    Spacer()
                    HStack {
                        StartMenuView(
                            dockApps: dockApps,
                            isShowing: $showStartMenu
                        )
                        Spacer()
                    }
                    .padding(.leading, 4)
                    .padding(.bottom, 52)
                }
            }
        }
        .onAppear {
            loadDockApps()
            updateTime()
        }
        .onReceive(timer) { _ in
            updateTime()
        }
        .onTapGesture {
            if showStartMenu {
                showStartMenu = false
            }
        }
    }
    
    private func loadDockApps() {
        print("🔵 Loading dock apps...")
        dockApps = DockReader.getPinnedApps()
        print("🔵 Loaded \(dockApps.count) dock apps")
    }
    
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm\ndd/MM/yy"
        currentTime = formatter.string(from: Date())
    }
    
    private func showDesktop() {
        let workspace = NSWorkspace.shared
        for app in workspace.runningApplications {
            if app.activationPolicy == .regular {
                app.hide()
            }
        }
    }
    
    private func activateTrayApp(_ trayApp: SystemTrayManager.TrayApp) {
        let workspace = NSWorkspace.shared
        if let app = workspace.runningApplications.first(where: { $0.bundleIdentifier == trayApp.id }) {
            app.activate(options: .activateIgnoringOtherApps)
        }
    }
}

// Running app button (for taskbar)
struct RunningAppButton: View {
    let app: RunningApp
    let isHovered: Bool
    let trayManager: SystemTrayManager
    
    var body: some View {
        ZStack {
            HStack(spacing: 8) {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "app.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                }
                
                Text(app.name)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Spacer(minLength: 0)
            }
            .frame(minWidth: 140, maxWidth: 200, alignment: .leading)
            .frame(height: 40)
            .padding(.horizontal, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovered ? Color.white.opacity(0.15) : (app.isActive ? Color.white.opacity(0.1) : Color.clear))
        )
        .overlay(
            VStack(spacing: 0) {
                Spacer()
                Rectangle()
                    .fill(app.isActive ? Color.blue : Color.clear)
                    .frame(height: 3)
            }
        )
        .contentShape(Rectangle())
        .onTapGesture {
            handleAppClick()
        }
        .contextMenu {
            Button("Close") {
                app.nsApp?.terminate()
            }
            Button("Minimize") {
                app.nsApp?.hide()
            }
            Divider()
            
            if trayManager.isInTray(bundleIdentifier: app.id) {
                Button("Remove from System Tray") {
                    trayManager.removeFromTray(bundleIdentifier: app.id)
                }
            } else {
                Button("Show icon in System Tray") {
                    if let nsApp = app.nsApp {
                        trayManager.addToTray(app: nsApp)
                    }
                }
            }
        }
    }
    
    private func handleAppClick() {
        guard let nsApp = app.nsApp else { return }
        
        if app.isActive && !nsApp.isHidden {
            nsApp.hide()
        } else {
            if nsApp.isHidden {
                nsApp.unhide()
            }
            nsApp.activate(options: .activateIgnoringOtherApps)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                bringWindowsToFront()
            }
        }
    }
    
    private func bringWindowsToFront() {
        guard let nsApp = app.nsApp else { return }
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        if result == .success, let windows = windowsRef as? [AXUIElement] {
            for window in windows {
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
        }
    }
}

// Visual Effect Blur
struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
