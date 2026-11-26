import SwiftUI
import AppKit

/// Measures and colours of the default (light) Windows 11 taskbar
enum Win11 {
    static let barHeight: CGFloat = 48
    static let buttonSize: CGFloat = 40
    static let iconSize: CGFloat = 24
    static let spacing: CGFloat = 4
    static let corner: CGFloat = 4

    static let bar = Color(hex: 0xF3F3F3)
    static let barBorder = Color.black.opacity(0.08)
    static let hover = Color.white.opacity(0.70)
    static let active = Color.white.opacity(0.85)
    static let stroke = Color.black.opacity(0.06)
    static let text = Color(hex: 0x1B1B1B)
    static let secondaryText = Color(hex: 0x5F5F5F)
    static let accent = Color(hex: 0x0067C0)
    static let logo = Color(hex: 0x0078D4)
    static let idleIndicator = Color(hex: 0x8A8A8A)

    /// Segoe UI is Microsoft's and is not part of macOS. It (or Selawik, Microsoft's open
    /// substitute) is used when installed; otherwise the system font.
    private static let fontName: String? = ["Segoe UI Variable", "SegoeUI", "Segoe UI", "Selawik-Regular"]
        .first { NSFont(name: $0, size: 12) != nil }

    static func font(_ size: CGFloat) -> Font {
        if let name = fontName { return .custom(name, fixedSize: size) }
        return .system(size: size)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

/// Rounded highlight of a taskbar button. The clickable area is the full bar height, so the
/// button can be hit by pushing the pointer to the screen edge.
struct Win11Button: ViewModifier {
    var width: CGFloat = Win11.buttonSize
    var isActive = false
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .frame(width: width, height: Win11.buttonSize)
            .background(
                RoundedRectangle(cornerRadius: Win11.corner)
                    .fill(isHovered ? Win11.hover : (isActive ? Win11.active : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Win11.corner)
                    .stroke(isHovered || isActive ? Win11.stroke : Color.clear, lineWidth: 1)
            )
            .frame(height: Win11.barHeight)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

/// Highlight of an app in the taskbar: a tab rounded on top and flat against the bottom edge
struct Win11Tab: ViewModifier {
    var width: CGFloat = Win11.buttonSize
    var isActive = false
    @State private var isHovered = false

    private static let topGap: CGFloat = (Win11.barHeight - Win11.buttonSize) / 2

    func body(content: Content) -> some View {
        // One point past the bottom edge, so that no outline shows along it
        let shape = UnevenRoundedRectangle(topLeadingRadius: Win11.corner, topTrailingRadius: Win11.corner)
        content
            .frame(width: width, height: Win11.barHeight) // the icon stays where it was
            .background(alignment: .bottom) {
                shape
                    .fill(isHovered ? Win11.hover : (isActive ? Win11.active : Color.clear))
                    .overlay(shape.stroke(isHovered || isActive ? Win11.stroke : Color.clear, lineWidth: 1))
                    .frame(height: Win11.barHeight - Self.topGap + 1)
                    .offset(y: 1)
            }
            .clipped()
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

extension View {
    func win11Tab(width: CGFloat = Win11.buttonSize, isActive: Bool = false) -> some View {
        modifier(Win11Tab(width: width, isActive: isActive))
    }

    func win11Button(width: CGFloat = Win11.buttonSize, isActive: Bool = false) -> some View {
        modifier(Win11Button(width: width, isActive: isActive))
    }
}

/// The Start button shows the Command key, which also opens the menu
struct StartLogo: View {
    var body: some View {
        Image(systemName: "command")
            .font(.system(size: 21, weight: .semibold))
            .foregroundColor(Win11.logo)
    }
}
