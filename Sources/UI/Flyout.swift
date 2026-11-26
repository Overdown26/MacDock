import SwiftUI
import AppKit

/// A panel that opens above the right end of the taskbar and closes on a click outside
final class Flyout {
    private(set) var panel: NSPanel?
    private var monitors: [Any] = []
    private var closedAt = Date.distantPast

    var isOpen: Bool { panel != nil }

    /// False if it was closed instead, or just closed by the click that is asking to open it
    func shouldOpen() -> Bool {
        if isOpen {
            close()
            return false
        }
        return Date().timeIntervalSince(closedAt) > 0.4
    }

    func open<Content: View>(_ content: Content, on screen: NSScreen) {
        let view = NSHostingView(rootView: content)
        let size = view.fittingSize
        let panel = StartMenuPanel(contentRect: NSRect(origin: .zero, size: size),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        self.panel = panel
        place(size, on: screen)
        panel.makeKeyAndOrderFront(nil)

        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.close()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self] event in
            if let self = self, let panel = self.panel, !panel.frame.contains(NSEvent.mouseLocation) { self.close() }
            return event
        }) { monitors.append(local) }
    }

    private func place(_ size: NSSize, on screen: NSScreen) {
        panel?.setFrame(NSRect(x: screen.frame.maxX - size.width + MacStyle.panelMargin - 12,
                               y: screen.frame.minY + Win11.barHeight + 12 - MacStyle.panelMargin,
                               width: size.width, height: size.height), display: true)
    }

    /// Call when the content changed height
    func resize(on screen: NSScreen) {
        guard let view = panel?.contentView else { return }
        view.layoutSubtreeIfNeeded()
        place(view.fittingSize, on: screen)
    }

    /// Removed together with the panel
    func addMonitor(_ monitor: Any) {
        monitors.append(monitor)
    }

    func close() {
        guard let panel = panel else { return }
        closedAt = Date()
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        panel.orderOut(nil)
        self.panel = nil
    }
}

extension View {
    /// The light grey card shared by the taskbar's flyouts
    func win11Card(width: CGFloat) -> some View {
        foregroundColor(Win11.text)
            .frame(width: width)
            .background(Win11.bar)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Win11.barBorder, lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .environment(\.colorScheme, .light)
            .padding(MacStyle.panelMargin)
    }
}
