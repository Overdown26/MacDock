import AppKit
import ApplicationServices

/// A point that belongs to the draggable part of a window's title bar
struct TitleBarHit {
    let window: AXUIElement
    let id: CGWindowID
    let frame: CGRect
    /// The app does not expose its tabs, so it must decide what a double-click means
    let appDecides: Bool
}

/// Decides, through Accessibility, whether a point is empty title bar. Buttons, tabs and
/// text fields placed in the title bar are not, so apps keep their own behaviour on them.
final class TitleBarDetector {
    private let engine: WindowEngine
    private let system = AXUIElementCreateSystemWide()

    /// Elements the user operates; a click on them (or inside them) is not a title bar click
    private static let controls: Set<String> = [
        "AXButton", "AXRadioButton", "AXCheckBox", "AXPopUpButton", "AXMenuButton", "AXComboBox",
        "AXTextField", "AXTextArea", "AXSlider", "AXLink", "AXMenu", "AXMenuItem", "AXIncrementor"
    ]
    /// Roles that empty title bar space reports in native, Chromium and Electron windows
    private static let surfaces: Set<String> = [
        "AXWindow", "AXToolbar", "AXStaticText", "AXGroup", "AXTabGroup"
    ]

    /// Chromium browsers report their whole tab strip, tabs included, as an empty group
    private static let opaqueTitleBars: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary", "com.brave.Browser",
        "com.microsoft.edgemac", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "org.chromium.Chromium"
    ]

    init(engine: WindowEngine) {
        self.engine = engine
        AXUIElementSetMessagingTimeout(system, 0.2)
    }

    /// Asking Accessibility about a point on one of MacDock's own windows is answered inside
    /// this process, on the calling thread: the interface would be read off the main thread,
    /// which crashes. Such points are discarded before asking.
    private func isOnOwnWindow(_ point: CGPoint) -> Bool {
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        let ownPid = ProcessInfo.processInfo.processIdentifier
        // Front to back
        for info in list {
            guard let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary), bounds.contains(point),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { continue }
            if (info[kCGWindowOwnerPID as String] as? pid_t) == ownPid { return true }
            // Another app's normal window covers whatever MacDock has underneath
            if (info[kCGWindowLayer as String] as? Int) == 0 { return false }
        }
        return false
    }

    func hit(at point: CGPoint) -> TitleBarHit? {
        guard !isOnOwnWindow(point) else { return nil }
        var found: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &found) == .success,
              let element = found else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier,
              let role = string(element, kAXRoleAttribute), Self.surfaces.contains(role) else { return nil }

        // Walk up to the window, rejecting anything nested inside a control
        var current = element
        var window: AXUIElement?
        for _ in 0..<40 {
            guard let currentRole = string(current, kAXRoleAttribute),
                  !Self.controls.contains(currentRole) else { return nil }
            if currentRole == "AXWindow" { window = current; break }
            guard let parent = value(current, kAXParentAttribute) else { return nil }
            current = parent as! AXUIElement
        }
        guard let window = window, let frame = engine.frame(of: window),
              let height = titleHeight(of: window, frame: frame),
              frame.contains(point), point.y - frame.minY < height,
              engine.canResize(window) else { return nil }
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        return TitleBarHit(window: window, id: engine.id(of: window), frame: frame,
                           appDecides: Self.opaqueTitleBars.contains(bundle))
    }

    /// The close button sits in the middle of the title bar, whatever its height
    private func titleHeight(of window: AXUIElement, frame: CGRect) -> CGFloat? {
        guard let button = value(window, kAXCloseButtonAttribute),
              let buttonFrame = engine.frame(of: button as! AXUIElement) else { return nil }
        let height = 2 * (buttonFrame.midY - frame.minY)
        return min(max(height, 22), 64)
    }

    private func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    private func string(_ element: AXUIElement, _ name: String) -> String? {
        value(element, name) as? String
    }
}
