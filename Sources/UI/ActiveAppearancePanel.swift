import AppKit

/// A panel that always looks active. Without this the glass turns grey and loses its tint
/// as soon as another window has the keyboard, which for a taskbar is nearly always.
///
/// These two methods are not public API: AppKit asks them how to draw a window. If a future
/// macOS stops asking, the only effect is that the grey look comes back.
class ActiveAppearancePanel: NSPanel {
    @objc(_hasActiveAppearance) func hasActiveAppearanceOverride() -> Bool { true }
    @objc(_hasKeyAppearance) func hasKeyAppearanceOverride() -> Bool { true }
}
