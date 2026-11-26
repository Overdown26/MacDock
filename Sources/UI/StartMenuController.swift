import SwiftUI
import AppKit

/// Custom panel that can become key for keyboard input
class StartMenuPanel: ActiveAppearancePanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Controller for managing the Start Menu window
class StartMenuController {
    static let shared = StartMenuController()
    
    private var startMenuWindow: NSPanel?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var closedAt = Date.distantPast
    
    var isOpen: Bool {
        return startMenuWindow != nil
    }
    
    private init() {}
    
    /// Used by the Command key: opens on the screen with the pointer
    func toggleAtPointer() {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.screens.first
        else { return }
        toggle(near: screen, taskbarHeight: Win11.barHeight)
    }
    
    func toggle(near screen: NSScreen, taskbarHeight: CGFloat) {
        if isOpen {
            close()
        } else if Date().timeIntervalSince(closedAt) > 0.4 {
            // The click that just closed the menu must not open it again
            open(near: screen, taskbarHeight: taskbarHeight)
        }
    }
    
    func open(near screen: NSScreen, taskbarHeight: CGFloat) {
        guard startMenuWindow == nil else { return }
        
        // Create start menu content
        let pinned = DockManager.shared.getPinnedApps()
        let installed = StartMenuView.installedApps()
        let width = StartMenuView.width(fitting: installed.map(\.name) + pinned.map(\.name))
        let contentView = StartMenuView(
            dockApps: pinned,
            allApps: installed,
            width: width,
            onClose: { [weak self] in self?.close() }
        )
        
        // Create panel that accepts keyboard input
        let panel = StartMenuPanel(
            contentRect: NSRect(x: 0, y: 0, width: width + 2 * MacStyle.panelMargin,
                                height: 520 + 2 * MacStyle.panelMargin),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: contentView)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        
        // Above the taskbar, centred or at the left like the icons
        let screenFrame = screen.frame
        let centred = SettingsManager.shared.iconAlignment == .center
        panel.setFrameOrigin(NSPoint(
            x: centred ? screenFrame.midX - panel.frame.width / 2
                       : screenFrame.minX + 8 - MacStyle.panelMargin,
            y: screenFrame.minY + taskbarHeight + 8 - MacStyle.panelMargin
        ))
        
        panel.makeKeyAndOrderFront(nil)
        startMenuWindow = panel
        
        // Setup click monitors to close menu when clicking outside
        setupClickMonitors()
    }
    
    func close() {
        if startMenuWindow != nil { closedAt = Date() }
        
        // Remove monitors first
        removeClickMonitors()
        
        // Close and release window
        startMenuWindow?.orderOut(nil)
        startMenuWindow = nil
    }
    
    private func setupClickMonitors() {
        // Global monitor: clicks outside our app
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.close()
        }
        
        // Local monitor: clicks within our app but outside start menu
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, let menuWindow = self.startMenuWindow else {
                return event
            }
            
            // Get click location in screen coordinates
            let screenLocation = NSEvent.mouseLocation
            
            // Close if click is outside the start menu window
            if !menuWindow.frame.contains(screenLocation) {
                self.close()
            }
            
            // Always pass the event through
            return event
        }
    }
    
    private func removeClickMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
    }
}
