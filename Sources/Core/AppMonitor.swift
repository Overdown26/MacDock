import Foundation
import AppKit
import Combine

/// Monitors running applications and their windows
class AppMonitor: ObservableObject {
    @Published var runningApps: [RunningApp] = []
    
    private var observers: [NSObjectProtocol] = []
    private var refreshTimer: Timer?
    private let windowManager = WindowManager.shared
    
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
    
    /// Fetches fresh data for all running applications
    func updateRunningApps() {
        let workspace = NSWorkspace.shared
        let apps = workspace.runningApplications.filter { app in
            app.activationPolicy == .regular
        }
        
        var newRunningApps: [RunningApp] = []
        
        for app in apps {
            var runningApp = RunningApp(nsApp: app)
            runningApp.windows = windowManager.getWindows(for: app)
            newRunningApps.append(runningApp)
        }
        
        // Sort alphabetically by name
        self.runningApps = newRunningApps.sorted { $0.name.lowercased() < $1.name.lowercased() }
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
