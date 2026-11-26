import SwiftUI
import AppKit

/// The windows of an app that has several, listed by title
struct WindowListView: View {
    static let width: CGFloat = 320

    let windows: [AppWindow]
    let appName: String
    let onSelect: (AppWindow) -> Void
    let onClose: (AppWindow) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(appName).font(Win11.font(12)).fontWeight(.semibold)
                .padding(.horizontal, 10).padding(.vertical, 4)
            ForEach(windows) { window in
                WindowRow(window: window, onSelect: { onSelect(window) }, onClose: { onClose(window) })
            }
        }
        .padding(8)
        .win11Card(width: Self.width)
    }
}

private struct WindowRow: View {
    let window: AppWindow
    let onSelect: () -> Void
    let onClose: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onSelect) {
                HStack {
                    Text(window.title).font(Win11.font(13)).lineLimit(1).truncationMode(.middle)
                        .foregroundColor(window.isMinimized ? Win11.secondaryText : Win11.text)
                    Spacer(minLength: 4)
                    if window.isMinimized {
                        Image(systemName: "minus").font(.system(size: 10)).foregroundColor(Win11.secondaryText)
                    }
                }
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(window.title)

            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1 : 0)
            .help("Close window")
        }
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: Win11.corner).fill(isHovered ? Color.white : Color.clear))
        .onHover { isHovered = $0 }
    }
}

// MARK: - Thumbnail Preview Controller

class ThumbnailPreviewController {
    static let shared = ThumbnailPreviewController()
    
    private var previewWindow: ThumbnailPanel?
    private var hideTimer: Timer?
    private var mouseTracker: Any?
    
    private init() {}
    
    
    /// Lists the app's windows above its icon, only when it has more than one
    func showPreview(for app: RunningApp, near anchor: CGRect, screen: NSScreen, specificWindow: AppWindow? = nil) {
        // Not while an icon is being dragged
        guard specificWindow == nil, NSEvent.pressedMouseButtons == 0, let nsApp = app.nsApp else { return }

        // Read again: the list shown may be a second old
        let windows = WindowManager.shared.getWindows(for: nsApp)
        guard windows.count > 1 else { return }

        // Cancel any pending hide
        hideTimer?.invalidate()

        let contentView = WindowListView(
            windows: windows,
            appName: app.name,
            onSelect: { [weak self] window in
                self?.selectWindow(window, app: nsApp)
            },
            onClose: { [weak self] window in
                self?.closeWindow(window)
            }
        )

        if previewWindow == nil {
            let panel = ThumbnailPanel(
                contentRect: .zero,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            // Use same high level as taskbar to ensure visibility
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
            panel.hasShadow = false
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

        let host = NSHostingView(rootView: contentView)
        previewWindow?.contentView = host
        let size = host.fittingSize

        // Centred over the icon (its position is relative to this screen's taskbar), kept on screen
        let x = screen.frame.minX + anchor.midX - size.width / 2
        let finalX = max(screen.frame.minX, min(x, screen.frame.maxX - size.width))
        let y = screen.frame.minY + Win11.barHeight + 8 - MacStyle.panelMargin

        previewWindow?.setFrame(NSRect(x: finalX, y: y, width: size.width, height: size.height), display: true)
        previewWindow?.orderFront(nil)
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
        
        // Como en Windows: elegir una vista previa siempre muestra esa ventana
        WindowManager.shared.activate(window: window.axElement, app: app)
        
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

class ThumbnailPanel: ActiveAppearancePanel {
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
