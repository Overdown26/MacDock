import SwiftUI
import AppKit

class StartMenuWindow: NSPanel {
    private var hostingView: NSView?
    private var clickMonitor: Any?
    private let onClose: () -> Void
    
    init(dockApps: [DockApp], screen: NSScreen, onClose: @escaping () -> Void) {
        self.onClose = onClose
        
        let windowWidth: CGFloat = 600
        let windowHeight: CGFloat = 650
        let screenFrame = screen.frame
        
        // Position at bottom left of THIS screen, above taskbar
        let windowRect = NSRect(
            x: screenFrame.minX + 8,
            y: screenFrame.minY + 56, // 48 (taskbar) + 8 (spacing)
            width: windowWidth,
            height: windowHeight
        )
        
        print("📺 Creating start menu at (\(windowRect.minX), \(windowRect.minY))")
        
        super.init(
            contentRect: windowRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        
        // Window configuration
        self.level = .popUpMenu
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.hidesOnDeactivate = false
        
        // Create SwiftUI view with first-click support
        let isShowingBinding = Binding<Bool>(
            get: { true },
            set: { if !$0 { onClose() } }
        )
        let menuView = StartMenuView(dockApps: dockApps, isShowing: isShowingBinding)
        let hostingView = FirstClickHostingView(rootView: menuView)
        hostingView.frame = self.contentView!.bounds
        hostingView.autoresizingMask = [.width, .height]
        
        self.contentView?.addSubview(hostingView)
        self.hostingView = hostingView
        
        // Setup click-away detection
        setupClickAwayDetection()
    }
    
    deinit {
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
    
    private func setupClickAwayDetection() {
        // Monitor clicks outside the window
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self else { return }
            
            // Get click location in screen coordinates
            let clickLocation = NSEvent.mouseLocation
            
            // Check if click is outside our window (including taskbar)
            if !self.frame.contains(clickLocation) {
                self.onClose()
            }
        }
    }
    
    override var canBecomeKey: Bool {
        return true
    }
    
    override var acceptsFirstResponder: Bool {
        return true
    }
}

// Custom NSHostingView that accepts first mouse click
class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}
