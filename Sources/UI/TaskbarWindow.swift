import SwiftUI
import AppKit

/// NSPanel subclass for the taskbar window
class TaskbarWindow: ActiveAppearancePanel {
    let targetScreen: NSScreen
    
    init(screen: NSScreen, contentView: NSView) {
        self.targetScreen = screen
        
        let taskbarHeight: CGFloat = Win11.barHeight
        let screenFrame = screen.frame
        
        let frame = NSRect(
            x: screenFrame.minX,
            y: screenFrame.minY,
            width: screenFrame.width,
            height: taskbarHeight
        )
        
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        self.contentView = contentView
        
        // Window configuration
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false // a shadow would draw a dark line where the windows meet the bar
        // Above ordinary windows; hidden by MultiMonitorManager while an app is in full screen
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        // Not .fullScreenAuxiliary: the bar does not belong on full screen Spaces
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        
        // Make window non-activating
        self.styleMask.insert(.nonactivatingPanel)
        self.hidesOnDeactivate = false
        self.canHide = false
        
        // Ensure it stays on screen
        self.isMovable = false
        self.isMovableByWindowBackground = false
    }
    
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    
    /// Update window position for the screen
    func updatePosition() {
        let screenFrame = targetScreen.frame
        let taskbarHeight: CGFloat = Win11.barHeight
        
        let frame = NSRect(
            x: screenFrame.minX,
            y: screenFrame.minY,
            width: screenFrame.width,
            height: taskbarHeight
        )
        
        setFrame(frame, display: true)
    }
}

/// Creates and manages taskbar windows for multiple monitors
class MultiMonitorManager {
    private var taskbarWindows: [TaskbarWindow] = []
    private let appMonitor: AppMonitor
    private var screenObserver: NSObjectProtocol?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var fullScreenTimer: Timer?
    private let fullScreenQueue = DispatchQueue(label: "com.macdock.full-screen", qos: .userInitiated)
    
    init(appMonitor: AppMonitor) {
        self.appMonitor = appMonitor
        setupTaskbars()
        observeScreenChanges()
        observeFullScreen()
    }
    
    deinit {
        fullScreenTimer?.invalidate()
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    
    private func setupTaskbars() {
        // Remove old taskbars
        taskbarWindows.forEach { bar in
            bar.orderOut(nil)
            bar.contentView = nil // its view stops updating
            bar.close()
        }
        taskbarWindows.removeAll()
        
        // Create taskbar for each screen
        for screen in NSScreen.screens {
            createTaskbar(for: screen)
        }
    }
    
    private func createTaskbar(for screen: NSScreen) {
        let contentView = TaskbarView(appMonitor: appMonitor, screen: screen)
        let hostingView = NSHostingView(rootView: contentView)
        
        let window = TaskbarWindow(screen: screen, contentView: hostingView)
        window.orderFront(nil)
        
        taskbarWindows.append(window)
    }
    
    /// Space changes are announced; full screen inside an app (a video) is found by the timer
    private func observeFullScreen() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.updateVisibility()
            })
        }
        fullScreenTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.updateVisibility()
        }
        fullScreenTimer?.tolerance = 0.1
    }
    
    private func updateVisibility() {
        guard let primary = NSScreen.screens.first else { return }
        let bars = taskbarWindows.map { bar in
            (bar, WindowGeometry.axRect(fromCocoa: bar.targetScreen.frame, primaryHeight: primary.frame.height),
             bar.targetScreen.displayID)
        }
        fullScreenQueue.async { [weak self] in
            let states = bars.map { ($0.0, FullScreenDetector.isFullScreen($0.1, display: $0.2)) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                // The taskbars may have been rebuilt while looking: showing an old one again
                // would leave a bar that nothing ever hides
                for (bar, isFullScreen) in states
                where bar.isVisible == isFullScreen && self.taskbarWindows.contains(where: { $0 === bar }) {
                    if isFullScreen {
                        CalendarController.shared.close()
                        EjectController.shared.close()
                        WeatherController.shared.close()
                        StartMenuController.shared.close()
                        ThumbnailPreviewController.shared.hideImmediately()
                        Tooltip.shared.hide()
                        bar.orderOut(nil)
                    } else {
                        bar.orderFront(nil)
                    }
                }
            }
        }
    }
    
    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.setupTaskbars()
        }
    }
    
    /// Update taskbar positions
    func updatePositions() {
        for window in taskbarWindows {
            window.updatePosition()
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
