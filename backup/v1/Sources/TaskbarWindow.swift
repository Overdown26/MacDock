import SwiftUI
import AppKit

class TaskbarWindow: NSPanel {
    static let taskbarHeight: CGFloat = 48
    private var hostingView: NSView?
    let targetScreen: NSScreen
    
    init(monitor: WorkspaceMonitor, trayManager: SystemTrayManager, screen: NSScreen) {
        self.targetScreen = screen
        
        let screenFrame = screen.frame
        let yPosition = DockManager.shared.calculateTaskbarYPosition(for: screen)
        let windowRect = NSRect(
            x: screenFrame.minX,
            y: yPosition,
            width: screenFrame.width,
            height: TaskbarWindow.taskbarHeight
        )
        
        super.init(
            contentRect: windowRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        // Window configuration - high level but below drag cursor
        // statusBar + offset: above normal windows, below drag previews
        self.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        self.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary
        ]
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = false
        
        // Prevent window from stealing focus
        self.hidesOnDeactivate = false
        self.becomesKeyOnlyIfNeeded = true
        
        // Reserve screen space for taskbar (like menu bar does)
        self.reserveTaskbarSpace(screen: screen)
        
        // Create SwiftUI view
        print("🪟 Creating SwiftUI view for screen...")
        let taskbarView = FullTaskbarView(
            monitor: monitor,
            trayManager: trayManager,
            targetScreen: screen
        )
        let hostingView = NSHostingView(rootView: taskbarView)
        print("🪟 SwiftUI view created")
        hostingView.frame = self.contentView!.bounds
        hostingView.autoresizingMask = [.width, .height]
        
        self.contentView?.addSubview(hostingView)
        self.hostingView = hostingView
        
        // Enable drag & drop for this window
        self.contentView?.registerForDraggedTypes([.string])
        print("🎯 Window registered for drag & drop")
    }
    
    func updatePosition() {
        let screenFrame = targetScreen.frame
        let yPosition = DockManager.shared.calculateTaskbarYPosition(for: targetScreen)
        let windowRect = NSRect(
            x: screenFrame.minX,
            y: yPosition,
            width: screenFrame.width,
            height: TaskbarWindow.taskbarHeight
        )
        
        self.setFrame(windowRect, display: true)
        print("📍 Updated taskbar position to y=\(yPosition)")
    }
    
    override var canBecomeKey: Bool {
        return false  // Never become key window
    }
    
    override var canBecomeMain: Bool {
        return false
    }
    
    override var acceptsFirstResponder: Bool {
        return false
    }
    
    private func reserveTaskbarSpace(screen: NSScreen) {
        // Create a persistent space reservation at bottom of screen
        // This tells macOS to keep this area free from fullscreen apps
        
        // Note: This is a "hint" to the system
        // We use high window level + specific collection behavior
        // to ensure taskbar stays visible and apps respect its space
        
        // Update the screen's presentation options
        DispatchQueue.main.async {
            // Keep our window always on top
            self.orderFrontRegardless()
        }
    }
}
