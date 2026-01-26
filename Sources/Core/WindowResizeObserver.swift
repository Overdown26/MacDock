import Foundation
import AppKit
import ApplicationServices

/// Observes window resize events and adjusts windows that overlap with taskbar
/// Uses a simpler polling approach since AXObserver can be unreliable
class WindowResizeObserver {
    static let shared = WindowResizeObserver()
    
    private var pollTimer: Timer?
    private var lastWindowSizes: [String: CGSize] = [:]
    private let taskbarHeight: CGFloat = 48
    
    private init() {
        debugLog("WindowResizeObserver initialized")
    }
    
    // MARK: - Debug Logging
    
    private func debugLog(_ message: String) {
        let logFile = "/tmp/macdock_resize.txt"
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        let line = "[\(timestamp)] \(message)\n"
        
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: logFile) {
                if let handle = FileHandle(forWritingAtPath: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    handle.closeFile()
                }
            } else {
                FileManager.default.createFile(atPath: logFile, contents: data)
            }
        }
    }
    
    // MARK: - Public Methods
    
    func startObserving() {
        debugLog("startObserving() called")
        debugLog("autoResizeWindows setting: \(SettingsManager.shared.autoResizeWindows)")
        
        guard SettingsManager.shared.autoResizeWindows else { 
            debugLog("autoResizeWindows is OFF, not starting observer")
            return 
        }
        
        debugLog("Starting polling timer...")
        
        // Poll every 0.3 seconds for faster response
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.checkActiveWindow()
        }
        
        debugLog("Timer started successfully")
    }
    
    func stopObserving() {
        debugLog("stopObserving() called")
        pollTimer?.invalidate()
        pollTimer = nil
    }
    
    // MARK: - Private Methods
    
    private var adjustingWindows: Set<String> = []
    private var maximizedWindows: Set<String> = [] // Track which windows we've maximized
    
    private func checkActiveWindow() {
        guard SettingsManager.shared.autoResizeWindows else { return }
        
        // Only check the frontmost app's windows
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return }
        
        // Skip MacDock
        if frontApp.bundleIdentifier == Bundle.main.bundleIdentifier { return }
        if frontApp.bundleIdentifier == "com.macdock.app" { return }
        
        let windows = WindowManager.shared.getWindows(for: frontApp)
        
        for window in windows {
            let windowId = window.id
            let currentSize = window.size
            let windowPosition = window.position
            
            // Skip if we're currently adjusting this window (prevent loop)
            if adjustingWindows.contains(windowId) {
                adjustingWindows.remove(windowId)
                lastWindowSizes[windowId] = currentSize
                continue
            }
            
            // Check if this window just changed size
            if let lastSize = lastWindowSizes[windowId] {
                // Only react if size changed significantly
                let heightDiff = abs(currentSize.height - lastSize.height)
                let widthDiff = abs(currentSize.width - lastSize.width)
                
                if heightDiff > 10 || widthDiff > 10 {
                    debugLog("Window resized: \(window.title) (\(Int(lastSize.width))x\(Int(lastSize.height)) -> \(Int(currentSize.width))x\(Int(currentSize.height)))")
                    
                    // Find the screen containing this window based on window center
                    let windowCenterX = windowPosition.x + currentSize.width / 2
                    var screen = NSScreen.main ?? NSScreen.screens.first!
                    
                    for s in NSScreen.screens {
                        // Check if window center X is within this screen's X range
                        if windowCenterX >= s.frame.minX && windowCenterX < s.frame.maxX {
                            screen = s
                            break
                        }
                    }
                    
                    let screenFrame = screen.frame
                    let menuBarHeight: CGFloat = 40
                    
                    // Calculate screen's top position in AX coordinates
                    // AX coords: (0,0) at top-left of primary screen, y increases DOWN
                    // Cocoa coords: (0,0) at bottom-left of primary screen, y increases UP
                    let primaryScreen = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main!
                    let primaryHeight = primaryScreen.frame.height
                    let screenTopInAX = primaryHeight - screenFrame.maxY
                    
                    // Window position relative to THIS screen (in screen-local coordinates)
                    let windowYInScreen = windowPosition.y - screenTopInAX
                    let windowBottomInScreen = windowYInScreen + currentSize.height
                    let taskbarTopInScreen = screenFrame.height - taskbarHeight
                    
                    debugLog("Screen: \(screen.localizedName), screenTopInAX: \(Int(screenTopInAX))")
                    debugLog("windowYInScreen: \(Int(windowYInScreen)), windowBottomInScreen: \(Int(windowBottomInScreen)), taskbarTopInScreen: \(Int(taskbarTopInScreen))")
                    
                    // Check if window is trying to maximize (grew in height toward taskbar)
                    let isGrowingTowardTaskbar = currentSize.height > lastSize.height + 20
                    
                    // Check if window is near full width (maximize attempt)
                    let isNearFullWidth = currentSize.width > screenFrame.width - 50
                    
                    // Check if window is already at our adjusted max height
                    let adjustedMaxHeight = screenFrame.height - menuBarHeight - taskbarHeight
                    let wasAlreadyMaximized = lastSize.height >= adjustedMaxHeight - 20
                    
                    debugLog("isGrowingTowardTaskbar: \(isGrowingTowardTaskbar), isNearFullWidth: \(isNearFullWidth), wasAlreadyMaximized: \(wasAlreadyMaximized), inSet: \(maximizedWindows.contains(windowId))")
                    
                    // Toggle logic: if was already at max height and trying to grow again, shrink instead
                    if wasAlreadyMaximized && isGrowingTowardTaskbar && isNearFullWidth && maximizedWindows.contains(windowId) {
                        debugLog("TOGGLE: Already maximized, SHRINKING to 50%")
                        adjustingWindows.insert(windowId)
                        maximizedWindows.remove(windowId)
                        shrinkWindow(window: window.axElement, screen: screen, screenTopInAX: screenTopInAX)
                    }
                    // If window overlaps taskbar, adjust it
                    else if windowBottomInScreen > taskbarTopInScreen {
                        debugLog("OVERLAP DETECTED! Adjusting...")
                        adjustingWindows.insert(windowId)
                        maximizedWindows.insert(windowId)
                        WindowManager.shared.adjustWindowForTaskbar(window: window.axElement, taskbarHeight: taskbarHeight)
                    }
                    // If window shrunk significantly, remove from maximized set
                    else if currentSize.height < adjustedMaxHeight - 100 {
                        debugLog("Window shrunk, removing from maximized set")
                        maximizedWindows.remove(windowId)
                    }
                }
            }
            
            lastWindowSizes[windowId] = currentSize
        }
    }
    
    private func shrinkWindow(window: AXUIElement, screen: NSScreen, screenTopInAX: CGFloat) {
        let screenFrame = screen.frame
        let menuBarHeight: CGFloat = 40
        let maxHeight = screenFrame.height - menuBarHeight - taskbarHeight
        
        let newWidth = screenFrame.width * 0.5
        let newHeight = maxHeight * 0.7
        
        // X position: centered on THIS screen
        let newX = screenFrame.minX + (screenFrame.width - newWidth) / 2
        
        // Y position in AX coordinates: screenTopInAX + menuBarHeight + centered offset
        let newY = screenTopInAX + menuBarHeight + (maxHeight - newHeight) / 2
        
        WindowManager.shared.setPosition(window: window, position: CGPoint(x: newX, y: newY))
        WindowManager.shared.setSize(window: window, size: CGSize(width: newWidth, height: newHeight))
        
        debugLog("Shrunk to 50%: \(Int(newWidth))x\(Int(newHeight)) at (\(Int(newX)), \(Int(newY)))")
    }
}
