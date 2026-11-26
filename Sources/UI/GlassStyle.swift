import SwiftUI
import AppKit

/// Shared look: Liquid Glass on macOS 26 and later, a system material on earlier versions
enum MacStyle {
    /// Height of the taskbar glass inside the 44 pt taskbar window. The whole window stays
    /// clickable, so icons can still be hit by pushing the pointer to the screen edge.
    static let barHeight: CGFloat = 40
    static let barCorner: CGFloat = 20
    static let itemCorner: CGFloat = 12
    static let panelCorner: CGFloat = 24
    /// Transparent space around a floating panel so its glass edge is not cut off
    static let panelMargin: CGFloat = 16
    static let hover = Color.primary.opacity(0.08)
    static let selected = Color.primary.opacity(0.14)

    /// A strong dark tint needs light text whatever the system appearance is
    static func scheme(for settings: SettingsManager, system: ColorScheme) -> ColorScheme {
        guard settings.backgroundOpacity >= 0.35,
              let c = NSColor(settings.backgroundColor).usingColorSpace(.sRGB) else { return system }
        let luminance = 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
        return luminance < 0.4 ? .dark : system
    }
}

extension View {
    /// Glass surface tinted with the user's background colour and opacity
    func macGlass(cornerRadius: CGFloat) -> some View {
        modifier(MacGlass(cornerRadius: cornerRadius))
    }
}

private struct MacGlass: ViewModifier {
    let cornerRadius: CGFloat
    @ObservedObject private var settings = SettingsManager.shared
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let tint = settings.backgroundColor.opacity(settings.backgroundOpacity)
        Group {
            if #available(macOS 26.0, *) {
                content.glassEffect(.regular.tint(tint), in: shape)
            } else {
                content
                    .background(shape.fill(tint))
                    .background(.ultraThinMaterial, in: shape)
            }
        }
        .environment(\.colorScheme, MacStyle.scheme(for: settings, system: systemScheme))
    }
}
