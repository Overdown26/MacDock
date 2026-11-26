import Foundation
import AppKit
import Combine
import os

/// Monitors running applications and their windows
class AppMonitor: ObservableObject {
    @Published var runningApps: [RunningApp] = []
    
    private var observers: [NSObjectProtocol] = []
    private var refreshTimer: Timer?
    private let windowManager = WindowManager.shared
    private let scanQueue = DispatchQueue(label: "com.macdock.app-monitor", qos: .userInitiated)
    private var isScanning = false
    private var scanAgain = false
    
    init() {
        setupObservers()
        updateRunningApps()
        startPeriodicRefresh()
    }
    
    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        refreshTimer?.invalidate()
    }
    
    private func startPeriodicRefresh() {
        // Refresh every 1 second to catch window close/open events
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateRunningApps()
        }
    }
    
    // MARK: - Setup
    
    private func setupObservers() {
        let workspace = NSWorkspace.shared
        let notificationCenter = workspace.notificationCenter
        
        let notifications: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        
        for name in notifications {
            observers.append(
                notificationCenter.addObserver(
                    forName: name,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.updateRunningApps()
                }
            )
        }
    }
    
    // MARK: - Update
    
    /// Reading windows through Accessibility takes milliseconds per app (more if one is busy),
    /// so it happens in the background and the interface is updated only when something changed.
    /// Call on the main thread.
    func updateRunningApps() {
        guard !isScanning else {
            scanAgain = true
            return
        }
        isScanning = true
        scanQueue.async { [weak self] in
            guard let self = self else { return }
            let apps = self.scan()
            DispatchQueue.main.async {
                if apps != self.runningApps {
                    self.logIcons(apps)
                    self.runningApps = apps
                }
                self.isScanning = false
                if self.scanAgain {
                    self.scanAgain = false
                    self.updateRunningApps()
                }
            }
        }
    }
    
    private let log = Logger(subsystem: "com.macdock.app", category: "icons")
    private var listed: Set<String> = []
    
    /// Records which apps gain or lose their icon. Read with:
    /// /usr/bin/log show --last 1h --predicate 'subsystem == "com.macdock.app"'
    private func logIcons(_ apps: [RunningApp]) {
        let now = Set(apps.filter { !$0.windows.isEmpty }.map(\.id))
        for id in now.subtracting(listed) { log.notice("icon added: \(id, privacy: .public)") }
        for id in listed.subtracting(now) { log.notice("icon removed: \(id, privacy: .public)") }
        listed = now
    }
    
    private func scan() -> [RunningApp] {
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular
        }
        
        let newRunningApps: [RunningApp] = apps.map { app in
            var runningApp = RunningApp(nsApp: app)
            runningApp.windows = windowManager.getWindows(for: app)
            if runningApp.isActive, let focused = windowManager.focusedWindow(of: app) {
                runningApp.focusedWindow = windowManager.windowID(of: focused)
            }
            return runningApp
        }
        
        // Sort alphabetically by name
        return newRunningApps.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }
    
    // MARK: - Queries
    
    /// Get app by bundle identifier
    func getApp(bundleIdentifier: String) -> RunningApp? {
        return runningApps.first { $0.id == bundleIdentifier }
    }
    
    /// Check if app has any visible (non-minimized) windows
    func hasVisibleWindows(app: RunningApp) -> Bool {
        return app.windows.contains { !$0.isMinimized }
    }
    
    /// Get active application
    func getActiveApp() -> RunningApp? {
        return runningApps.first { $0.isActive }
    }
}
