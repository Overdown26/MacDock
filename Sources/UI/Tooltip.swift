import SwiftUI
import AppKit

/// A small label above the taskbar, shown shortly after the pointer rests on an item. The
/// system's own tooltips take much longer and may not appear for an app that is not active.
final class Tooltip {
    static let shared = Tooltip()

    private var panel: NSPanel?
    private var pending: DispatchWorkItem?

    private init() {}

    func show(_ text: String) {
        hide()
        let work = DispatchWorkItem { [weak self] in self?.present(text) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    func hide() {
        pending?.cancel()
        pending = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func present(_ text: String) {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) else { return }
        let view = NSHostingView(rootView: Text(text)
            .font(Win11.font(12))
            .foregroundColor(Win11.text)
            .fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Win11.corner).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: Win11.corner).stroke(Win11.barBorder, lineWidth: 1))
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            .padding(8))
        let size = view.fittingSize
        let panel = ActiveAppearancePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered, defer: false)
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        let x = max(screen.frame.minX, min(pointer.x - size.width / 2, screen.frame.maxX - size.width))
        panel.setFrame(NSRect(x: x, y: screen.frame.minY + Win11.barHeight, width: size.width, height: size.height),
                       display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }
}
