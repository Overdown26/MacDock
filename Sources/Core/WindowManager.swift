import Foundation
import AppKit
import ApplicationServices

// Private API to get CGWindowID from AXUIElement
@_silgen_name("_AXUIElementGetWindow")
func _AXUIElementGetWindow(_ element: AXUIElement, _ windowID: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Manages all window operations through Accessibility API
class WindowManager {
    static let shared = WindowManager()
    
    private init() {}
    
    /// Las llamadas de Accesibilidad que cambian ventanas pueden bloquear cientos de
    /// milisegundos (restaurar tarda ~375 ms), así que nunca van en el hilo principal.
    private let actionQueue = DispatchQueue(label: "com.macdock.window-actions", qos: .userInteractive)
    
    // MARK: - Window State Operations
    
    /// Minimize a window and give focus to the next one, as Windows does
    func minimize(window: AXUIElement, app: NSRunningApplication? = nil) {
        actionQueue.async {
            let id = self.windowID(of: window)
            guard self.setMinimized(window, true) else { return }
            self.focusNextWindow(excluding: [id])
        }
    }
    
    /// Restore (unminimize) a window and bring it to front
    func restore(window: AXUIElement, app: NSRunningApplication? = nil) {
        actionQueue.async {
            if app?.isHidden == true { app?.unhide() }
            guard self.setMinimized(window, false) else { return }
            if let app = app { self.focus(window, of: app) }
        }
    }
    
    /// Activate a window and bring it to front
    func activate(window: AXUIElement, app: NSRunningApplication) {
        actionQueue.async {
            if app.isHidden { app.unhide() }
            if self.isMinimized(window: window) { self.setMinimized(window, false) }
            self.focus(window, of: app)
        }
    }
    
    /// Taskbar click on a single window: minimized -> restore, focused -> minimize, otherwise -> focus
    func toggle(window: AXUIElement, app: NSRunningApplication, behavior: SettingsManager.ClickBehavior) {
        if isMinimized(window: window) {
            restore(window: window, app: app)
        } else if !app.isHidden && isFocused(window: window, of: app) {
            if behavior == .hide { app.hide() } else { minimize(window: window, app: app) }
        } else {
            activate(window: window, app: app)
        }
    }
    
    @discardableResult
    private func setMinimized(_ window: AXUIElement, _ value: Bool) -> Bool {
        let flag: CFBoolean = value ? kCFBooleanTrue : kCFBooleanFalse
        return AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, flag) == .success
    }
    
    /// Raises only this window. `AXFrontmost` would also raise the app's other windows,
    /// so it is used only if the normal activation did not take effect.
    private func focus(_ window: AXUIElement, of app: NSRunningApplication) {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        app.activate(options: .activateIgnoringOtherApps)
        usleep(80_000) // fuera del hilo principal: solo para comprobar el resultado
        if !isFrontmost(appElement) {
            AXUIElementSetAttributeValue(appElement, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
    }
    
    private func isFrontmost(_ appElement: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(appElement, kAXFrontmostAttribute as CFString, &ref)
        return (ref as? Bool) ?? false
    }
    
    /// Topmost remaining normal window of another regular app (or the same one)
    private func focusNextWindow(excluding ids: Set<CGWindowID>) {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        let ownPid = ProcessInfo.processInfo.processIdentifier
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, !ids.contains(id),
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPid,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let window = getWindows(for: app).first(where: { windowID(of: $0.axElement) == id })
            else { continue }
            focus(window.axElement, of: app)
            return
        }
    }
    
    func windowID(of window: AXUIElement) -> CGWindowID {
        var id: CGWindowID = 0
        _ = _AXUIElementGetWindow(window, &id)
        return id
    }
    
    /// True if this window is the one receiving input
    func isFocused(window: AXUIElement, of app: NSRunningApplication) -> Bool {
        guard app.isActive, let focused = focusedWindow(of: app) else { return false }
        return CFEqual(focused, window)
    }
    
    func focusedWindow(of app: NSRunningApplication) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let value = ref else { return nil }
        return (value as! AXUIElement)
    }
    
    /// Close a window
    @discardableResult
    func close(window: AXUIElement) -> Bool {
        var closeButtonRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXCloseButtonAttribute as CFString, &closeButtonRef)
        
        if result == .success, let closeButton = closeButtonRef {
            let pressResult = AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString)
            return pressResult == .success
        }
        return false
    }
    
    // MARK: - Window State Queries
    
    /// Check if a window is currently minimized
    func isMinimized(window: AXUIElement) -> Bool {
        var minimizedRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimizedRef)
        
        if result == .success, let minimized = minimizedRef as? Bool {
            return minimized
        }
        return false
    }
    
    /// Check if a window is the main/focused window of the app
    func isMainWindow(window: AXUIElement) -> Bool {
        var mainRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXMainAttribute as CFString, &mainRef)
        
        if result == .success, let isMain = mainRef as? Bool {
            return isMain
        }
        
        // Fallback: check if it's the focused window
        var focusedRef: CFTypeRef?
        let focusResult = AXUIElementCopyAttributeValue(window, kAXFocusedAttribute as CFString, &focusedRef)
        
        if focusResult == .success, let isFocused = focusedRef as? Bool {
            return isFocused
        }
        
        return false
    }
    
    /// Get window title
    func getTitle(window: AXUIElement) -> String {
        var titleRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &titleRef)
        
        if result == .success, let title = titleRef as? String {
            return title
        }
        return ""
    }
    
    /// Get window size
    func getSize(window: AXUIElement) -> CGSize {
        var sizeRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef)
        
        if result == .success, let sizeValue = sizeRef {
            var size = CGSize.zero
            if AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) {
                return size
            }
        }
        return .zero
    }
    
    /// Get window position
    func getPosition(window: AXUIElement) -> CGPoint {
        var posRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef)
        
        if result == .success, let posValue = posRef {
            var pos = CGPoint.zero
            if AXValueGetValue(posValue as! AXValue, .cgPoint, &pos) {
                return pos
            }
        }
        return .zero
    }
    
    // MARK: - Window Fetching
    
    /// Get all windows for an application
    func getWindows(for app: NSRunningApplication) -> [AppWindow] {
        let pid = app.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        guard result == .success, let axWindows = windowsRef as? [AXUIElement] else {
            return []
        }
        
        let isFinder = app.bundleIdentifier == "com.apple.finder"
        var windows: [AppWindow] = []
        
        for (index, axWindow) in axWindows.enumerated() {
            // Filter out small windows (likely notifications, tooltips, etc.)
            let size = getSize(window: axWindow)
            if size.width < 200 || size.height < 150 {
                continue
            }
            
            let title = getTitle(window: axWindow)
            
            // Special Finder handling: only count windows with real titles
            // Finder has ghost windows like desktop that have no title
            if isFinder {
                // Skip windows with empty/generic titles
                if title.isEmpty || title == "Finder" {
                    continue
                }
                // Skip desktop window (subrole check)
                if let subrole = getSubrole(window: axWindow), subrole == "AXDesktop" {
                    continue
                }
            }
            
            let isMinimized = isMinimized(window: axWindow)
            let position = getPosition(window: axWindow)
            
            // Create stable window ID using CGWindowID (more stable than index)
            var cgWindowId: CGWindowID = 0
            _AXUIElementGetWindow(axWindow, &cgWindowId)
            
            // Use CGWindowID if available, otherwise fall back to title + position hash
            let windowId: String
            if cgWindowId != 0 {
                windowId = "\(app.bundleIdentifier ?? "app")_\(cgWindowId)"
            } else {
                // Fallback: use title + position for uniqueness
                windowId = "\(app.bundleIdentifier ?? "app")_\(title.hashValue)_\(Int(position.x))_\(Int(position.y))"
            }
            
            windows.append(AppWindow(
                id: windowId,
                title: title.isEmpty ? "Window \(index + 1)" : title,
                axElement: axWindow,
                isMinimized: isMinimized,
                size: size,
                position: position
            ))
        }
        
        return windows
    }
    
    /// Get window subrole
    func getSubrole(window: AXUIElement) -> String? {
        var subroleRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window, kAXSubroleAttribute as CFString, &subroleRef)
        
        if result == .success, let subrole = subroleRef as? String {
            return subrole
        }
        return nil
    }
    
    // MARK: - Bulk Operations
    
    /// Minimize all windows of an application
    func minimizeAll(for app: NSRunningApplication) {
        actionQueue.async {
            var ids: Set<CGWindowID> = []
            for window in self.getWindows(for: app) where !window.isMinimized {
                ids.insert(self.windowID(of: window.axElement))
                self.setMinimized(window.axElement, true)
            }
            if !ids.isEmpty { self.focusNextWindow(excluding: ids) }
        }
    }
    
    /// Restore all windows of an application
    func restoreAll(for app: NSRunningApplication) {
        actionQueue.async {
            if app.isHidden { app.unhide() }
            let windows = self.getWindows(for: app)
            for window in windows where window.isMinimized {
                self.setMinimized(window.axElement, false)
            }
            if let first = windows.first { self.focus(first.axElement, of: app) }
        }
    }
    
    // MARK: - Window Resize
    
    /// Set window size
    @discardableResult
    func setSize(window: AXUIElement, size: CGSize) -> Bool {
        var newSize = size
        if let sizeValue = AXValueCreate(.cgSize, &newSize) {
            let result = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
            return result == .success
        }
        return false
    }
    
    /// Set window position
    @discardableResult
    func setPosition(window: AXUIElement, position: CGPoint) -> Bool {
        var newPos = position
        if let posValue = AXValueCreate(.cgPoint, &newPos) {
            let result = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
            return result == .success
        }
        return false
    }
    
    // MARK: - Auto-Resize Windows
    
    /// Resize windows that overlap with the taskbar
    func autoResizeWindowsForTaskbar(taskbarHeight: CGFloat) {
        guard SettingsManager.shared.autoResizeWindows else { return }
        
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        
        for app in apps {
            let windows = getWindows(for: app)
            
            for window in windows {
                adjustWindowForTaskbar(window: window.axElement, taskbarHeight: taskbarHeight)
            }
        }
    }
    
    /// Adjust a single window to not overlap with taskbar
    func adjustWindowForTaskbar(window: AXUIElement, taskbarHeight: CGFloat) {
        let position = getPosition(window: window)
        let size = getSize(window: window)
        
        NSLog("📐 adjustWindowForTaskbar: pos=(%.0f, %.0f) size=(%.0f x %.0f)", 
              position.x, position.y, size.width, size.height)
        
        // Find the screen containing this window based on window center X
        let windowCenterX = position.x + size.width / 2
        var screen = NSScreen.main ?? NSScreen.screens.first!
        for s in NSScreen.screens {
            if windowCenterX >= s.frame.minX && windowCenterX < s.frame.maxX {
                screen = s
                break
            }
        }
        
        let screenFrame = screen.frame
        NSLog("📐 Screen: %@ (%.0f x %.0f) at (%.0f, %.0f)", 
              screen.localizedName, screenFrame.width, screenFrame.height,
              screenFrame.origin.x, screenFrame.origin.y)
        
        // Calculate screen's top in AX coordinates
        // AX: (0,0) top-left of primary, y increases DOWN
        // Cocoa: (0,0) bottom-left of primary, y increases UP
        let primaryScreen = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main!
        let primaryHeight = primaryScreen.frame.height
        let screenTopInAX = primaryHeight - screenFrame.maxY
        
        // Window position relative to THIS screen
        let windowYInScreen = position.y - screenTopInAX
        let windowBottomInScreen = windowYInScreen + size.height
        let maxAllowedBottom = screenFrame.height - taskbarHeight
        
        NSLog("📐 screenTopInAX=%.0f, windowYInScreen=%.0f, windowBottomInScreen=%.0f, maxAllowed=%.0f", 
              screenTopInAX, windowYInScreen, windowBottomInScreen, maxAllowedBottom)
        
        if windowBottomInScreen > maxAllowedBottom {
            // Window overlaps with taskbar
            let overflow = windowBottomInScreen - maxAllowedBottom
            let newHeight = size.height - overflow
            
            NSLog("📐 OVERLAP! overflow=%.0f, newHeight=%.0f", overflow, newHeight)
            
            if newHeight > 100 {
                // Shrink height
                setSize(window: window, size: CGSize(width: size.width, height: newHeight))
                NSLog("📐 ✅ Auto-resize applied: height %.0f -> %.0f", size.height, newHeight)
            }
        } else {
            NSLog("📐 No overlap, skipping")
        }
    }
    
    /// Maximize window above taskbar (for double-click)
    func maximizeAboveTaskbar(window: AXUIElement, taskbarHeight: CGFloat) {
        // Find the screen containing this window based on window center X
        let currentPos = getPosition(window: window)
        let currentSize = getSize(window: window)
        let windowCenterX = currentPos.x + currentSize.width / 2
        
        var screen = NSScreen.main ?? NSScreen.screens.first!
        for s in NSScreen.screens {
            if windowCenterX >= s.frame.minX && windowCenterX < s.frame.maxX {
                screen = s
                break
            }
        }
        
        let screenFrame = screen.frame
        
        // Calculate screen's top in AX coordinates
        // AX: (0,0) top-left of primary, y increases DOWN
        // Cocoa: (0,0) bottom-left of primary, y increases UP
        let primaryScreen = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main!
        let primaryHeight = primaryScreen.frame.height
        let screenTopInAX = primaryHeight - screenFrame.maxY
        
        let menuBarHeight: CGFloat = 40
        let totalReduction: CGFloat = menuBarHeight + taskbarHeight
        
        // Position: left edge of THIS screen, Y = screenTopInAX + menuBarHeight
        let newPosition = CGPoint(x: screenFrame.minX, y: screenTopInAX + menuBarHeight)
        let newSize = CGSize(
            width: screenFrame.width,
            height: screenFrame.height - totalReduction
        )
        
        NSLog("🎯 Maximize: Screen[%@, %.0f x %.0f] screenTopInAX=%.0f -> Window[x=%.0f, y=%.0f, w=%.0f, h=%.0f]", 
              screen.localizedName, screenFrame.width, screenFrame.height, screenTopInAX,
              newPosition.x, newPosition.y, newSize.width, newSize.height)
        
        setPosition(window: window, position: newPosition)
        setSize(window: window, size: newSize)
    }
    
    // MARK: - Permissions
    
    /// Check if accessibility permissions are granted
    static func hasAccessibilityPermission() -> Bool {
        return AXIsProcessTrusted()
    }
    
    /// Request accessibility permissions
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
