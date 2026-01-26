import SwiftUI
import AppKit

struct SimpleRealTaskbar: View {
    @ObservedObject var monitor: WorkspaceMonitor
    @State private var showStartMenu = false
    @State private var currentTime = ""
    
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    
    var body: some View {
        HStack(spacing: 0) {
            // Start menu button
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
            
            // Running apps
            HStack(spacing: 4) {
                ForEach(monitor.runningApps) { app in
                    HStack(spacing: 6) {
                        if let icon = app.icon {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 20, height: 20)
                        }
                        Text(app.name)
                            .font(.system(size: 12))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(app.isActive ? Color.white.opacity(0.1) : Color.clear)
                    .cornerRadius(4)
                    .onTapGesture {
                        guard let nsApp = app.nsApp else { return }
                        
                        // Check real-time status
                        if nsApp.isActive && !nsApp.isHidden {
                            // Already active and visible -> minimize
                            nsApp.hide()
                        } else {
                            // Not active or hidden -> activate
                            if nsApp.isHidden {
                                nsApp.unhide()
                            }
                            nsApp.activate(options: .activateIgnoringOtherApps)
                            
                            // Bring windows to front
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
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
                    }
                }
            }
            
            Spacer()
            
            // Clock
            Text(currentTime)
                .font(.system(size: 11))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
            
            // Show desktop
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(width: 6, height: 48)
                .onTapGesture {
                    showDesktop()
                }
        }
        .frame(height: 48)
        .background(
            Color.black.opacity(0.4)
                .background(.ultraThinMaterial)
        )
        .onAppear {
            updateTime()
        }
        .onReceive(timer) { _ in
            updateTime()
        }
    }
    
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        currentTime = formatter.string(from: Date())
    }
    
    private func showDesktop() {
        for app in NSWorkspace.shared.runningApplications {
            if app.activationPolicy == .regular {
                app.hide()
            }
        }
    }
}
