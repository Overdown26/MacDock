import SwiftUI
import AppKit

/// Window thumbnail preview on hover
struct ThumbnailPreview: View {
    let windows: [AppWindow]
    let appName: String
    let app: NSRunningApplication?
    let onWindowSelect: (AppWindow) -> Void
    let onWindowClose: (AppWindow) -> Void
    
    @State private var hoveredWindow: AppWindow?
    
    var body: some View {
        VStack(spacing: 4) {
            // App name header
            Text(appName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.top, 4)
            
            // Window thumbnails
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(windows) { window in
                        WindowThumbnail(
                            window: window,
                            appIcon: app?.icon,
                            isHovered: hoveredWindow?.id == window.id,
                            onSelect: { onWindowSelect(window) },
                            onClose: { onWindowClose(window) }
                        )
                        .onHover { hovering in
                            hoveredWindow = hovering ? window : nil
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
            }
        }
        .frame(width: calculateWidth(), height: 160)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.85))
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        )
        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
    }
    
    private func calculateWidth() -> CGFloat {
        let thumbnailWidth: CGFloat = 180
        let spacing: CGFloat = 8
        let padding: CGFloat = 16
        
        let count = CGFloat(max(windows.count, 1))
        let width = (thumbnailWidth * count) + (spacing * (count - 1)) + padding
        
        return min(width, 600)
    }
}

// MARK: - Window Thumbnail

struct WindowThumbnail: View {
    let window: AppWindow
    let appIcon: NSImage?
    let isHovered: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    
    @State private var thumbnail: NSImage?
    @State private var isMinimized: Bool = false
    
    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 4) {
                // Thumbnail image
                ZStack(alignment: .topTrailing) {
                    if isMinimized {
                        // Minimized window - show app icon with overlay
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.white.opacity(0.05))
                            .frame(width: 180, height: 120)
                            .overlay(
                                VStack(spacing: 8) {
                                    if let icon = appIcon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .frame(width: 48, height: 48)
                                            .opacity(0.7)
                                    }
                                    HStack(spacing: 4) {
                                        Image(systemName: "minus.square.fill")
                                            .font(.caption)
                                        Text(L("preview.minimized"))
                                            .font(.caption)
                                    }
                                    .foregroundColor(.white.opacity(0.6))
                                }
                            )
                    } else if let thumbnail = thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 180, height: 120)
                            .clipped()
                            .cornerRadius(6)
                    } else {
                        // Placeholder while loading
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.white.opacity(0.1))
                            .frame(width: 180, height: 120)
                            .overlay(
                                ProgressView()
                                    .scaleEffect(0.8)
                            )
                    }
                    
                    // Close button (visible on hover)
                    if isHovered {
                        Button(action: onClose) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundColor(.white.opacity(0.8))
                                .background(Circle().fill(Color.black.opacity(0.5)))
                        }
                        .buttonStyle(.plain)
                        .padding(4)
                    }
                }
                
                // Window title
                Text(window.title)
                    .font(.system(size: 11))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: 180)
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isHovered ? Color.white.opacity(0.15) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .onAppear {
            checkMinimizedAndCapture()
        }
    }
    
    private func checkMinimizedAndCapture() {
        // Check fresh minimized state
        isMinimized = WindowManager.shared.isMinimized(window: window.axElement)
        
        if !isMinimized {
            captureThumbnail()
        }
    }
    
    private func captureThumbnail() {
        // Use CGWindowListCreateImage to capture the window
        // This requires Screen Recording permission
        
        // Get all windows including off-screen ones
        let windowList = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        
        for windowInfo in windowList {
            guard let bounds = windowInfo[kCGWindowBounds as String] as? [String: CGFloat],
                  let windowX = bounds["X"],
                  let windowY = bounds["Y"],
                  let windowW = bounds["Width"],
                  let windowH = bounds["Height"] else {
                continue
            }
            
            // Match by position (with tolerance for coordinate differences)
            let posMatch = abs(windowX - window.position.x) < 50 && abs(windowY - window.position.y) < 50
            // Also match by size similarity
            let sizeMatch = abs(windowW - window.size.width) < 50 && abs(windowH - window.size.height) < 50
            
            if posMatch && sizeMatch {
                if let windowID = windowInfo[kCGWindowNumber as String] as? CGWindowID {
                    // Capture the window directly by ID
                    if let cgImage = CGWindowListCreateImage(.null, .optionIncludingWindow, windowID, [.boundsIgnoreFraming, .nominalResolution]) {
                        thumbnail = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
                        return
                    }
                }
            }
        }
        
        thumbnail = nil
    }
}

// MARK: - Thumbnail Preview Controller

class ThumbnailPreviewController {
    static let shared = ThumbnailPreviewController()
    
    private var previewWindow: ThumbnailPanel?
    private var hideTimer: Timer?
    private var mouseTracker: Any?
    
    private init() {}
    
    private func logToFile(_ message: String) {
        let logFile = "/tmp/macdock_thumbnail.txt"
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
    
    /// Show preview for an app's windows
    func showPreview(for app: RunningApp, near anchor: CGRect, screen: NSScreen, specificWindow: AppWindow? = nil) {
        logToFile("showPreview called for \(app.name), specificWindow: \(specificWindow?.title ?? "nil")")
        
        guard SettingsManager.shared.showThumbnails else {
            logToFile("showThumbnails is OFF")
            return
        }
        
        // Fetch FRESH window list from the system
        guard let nsApp = app.nsApp else {
            logToFile("No nsApp, skipping")
            return
        }
        
        var freshWindows = WindowManager.shared.getWindows(for: nsApp)
        logToFile("Fresh windows count: \(freshWindows.count)")
        
        // If specificWindow is provided, only show that window
        if let specific = specificWindow {
            freshWindows = freshWindows.filter { $0.id == specific.id }
            if freshWindows.isEmpty {
                // Window might have closed, try to find by title
                freshWindows = WindowManager.shared.getWindows(for: nsApp).filter { $0.title == specific.title }
            }
        }
        
        guard !freshWindows.isEmpty else {
            logToFile("No windows, skipping")
            return
        }
        
        // Cancel any pending hide
        hideTimer?.invalidate()
        
        // Create preview content with fresh window data
        let contentView = ThumbnailPreview(
            windows: freshWindows,
            appName: app.name,
            app: nsApp,
            onWindowSelect: { [weak self] window in
                self?.selectWindow(window, app: nsApp)
            },
            onWindowClose: { [weak self] window in
                self?.closeWindow(window)
            }
        )
        
        // Create or reuse window
        if previewWindow == nil {
            let panel = ThumbnailPanel(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 180),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            // Use same high level as taskbar to ensure visibility
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
            panel.hasShadow = true
            panel.animationBehavior = .utilityWindow
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
            panel.onMouseEntered = { [weak self] in
                self?.cancelHide()
            }
            panel.onMouseExited = { [weak self] in
                self?.hidePreview(delay: 0.3)
            }
            previewWindow = panel
        }
        
        previewWindow?.contentView = NSHostingView(rootView: contentView)
        
        // Calculate preview size based on window count
        let windowCount = CGFloat(min(app.windows.count, 3))
        let previewWidth = min(200 * windowCount + 24, 650)
        let previewHeight: CGFloat = 180
        
        // Position above the taskbar (taskbar is at bottom of screen)
        // anchor is in screen coordinates where y=0 is bottom
        let taskbarHeight: CGFloat = 44
        let x = anchor.midX - (previewWidth / 2)
        let y = screen.frame.minY + taskbarHeight + 8 // 8px above taskbar
        
        // Ensure it stays on screen horizontally
        let screenFrame = screen.frame
        let finalX = max(screenFrame.minX + 8, min(x, screenFrame.maxX - previewWidth - 8))
        
        logToFile("Showing at x=\(finalX), y=\(y), size=\(previewWidth)x\(previewHeight)")
        
        previewWindow?.setFrame(NSRect(x: finalX, y: y, width: previewWidth, height: previewHeight), display: true)
        previewWindow?.orderFront(nil)
        
        logToFile("Window ordered front, isVisible=\(previewWindow?.isVisible ?? false)")
    }
    
    /// Hide the preview
    func hidePreview(delay: TimeInterval = 0.3) {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.previewWindow?.orderOut(nil)
        }
    }
    
    /// Immediately hide without delay
    func hideImmediately() {
        hideTimer?.invalidate()
        previewWindow?.orderOut(nil)
    }
    
    /// Cancel hiding (when mouse enters preview)
    func cancelHide() {
        hideTimer?.invalidate()
    }
    
    private func selectWindow(_ window: AppWindow, app: NSRunningApplication?) {
        guard let app = app else { return }
        
        let windowManager = WindowManager.shared
        let isMinimized = windowManager.isMinimized(window: window.axElement)
        
        if isMinimized {
            // Window is minimized - restore it
            windowManager.restore(window: window.axElement, app: app)
            app.activate(options: .activateIgnoringOtherApps)
        } else if app.isActive {
            // App is active and window is visible - minimize just this window
            windowManager.minimize(window: window.axElement, app: app)
        } else {
            // App not active - activate and focus this window
            windowManager.activate(window: window.axElement, app: app)
        }
        
        hidePreview(delay: 0)
    }
    
    private func closeWindow(_ window: AppWindow) {
        WindowManager.shared.close(window: window.axElement)
        // Hide preview after closing - it will refresh when shown again
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.hidePreview(delay: 0)
        }
    }
}

// MARK: - Thumbnail Panel with Mouse Tracking

class ThumbnailPanel: NSPanel {
    var onMouseEntered: (() -> Void)?
    var onMouseExited: (() -> Void)?
    
    private var trackingArea: NSTrackingArea?
    
    override func orderFront(_ sender: Any?) {
        super.orderFront(sender)
        setupTrackingArea()
    }
    
    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        removeTrackingArea()
    }
    
    private func setupTrackingArea() {
        guard let contentView = contentView else { return }
        
        removeTrackingArea()
        
        trackingArea = NSTrackingArea(
            rect: contentView.bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        contentView.addTrackingArea(trackingArea!)
    }
    
    private func removeTrackingArea() {
        if let area = trackingArea, let contentView = contentView {
            contentView.removeTrackingArea(area)
            trackingArea = nil
        }
    }
    
    override func mouseEntered(with event: NSEvent) {
        onMouseEntered?()
    }
    
    override func mouseExited(with event: NSEvent) {
        onMouseExited?()
    }
}
