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
        // Use very high window level to appear over fullscreen apps
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        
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
    
    init(appMonitor: AppMonitor) {
        self.appMonitor = appMonitor
        setupTaskbars()
        observeScreenChanges()
    }
    
    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }
    
    private func setupTaskbars() {
        // Remove old taskbars
        taskbarWindows.forEach { $0.close() }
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
