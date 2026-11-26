import SwiftUI
import AppKit

/// The upward curves at both ends of the taskbar. They fill the gap left by the rounded
/// bottom corners of a maximized window, so that window and bar fit together.
struct CornerEar: View {
    enum Side { case left, right }

    let side: Side
    let radius: CGFloat

    /// A continuous corner starts curving about one and a half radii before the edge
    static func size(for radius: CGFloat) -> CGFloat { ((radius + 1) * 1.65).rounded(.up) }

    /// macOS uses different radii per window style; adjustable with
    /// defaults write com.macdock.app cornerRadius -float 16
    static var radius: CGFloat {
        let stored = UserDefaults.standard.double(forKey: "cornerRadius")
        return stored > 0 ? CGFloat(min(stored, 40)) : 16
    }

    /// The outline of the window sitting on the bar, of which only this corner is visible.
    /// Drawn slightly inside it, so the curve also covers the window's own hairline edge.
    private func windowOutline(_ ear: CGFloat) -> CGPath {
        let big = ear * 4
        let x = side == .left ? 0.0 : ear - big
        // The bottom is also held half a point up, over the hairline along the window's lower edge
        let rect = CGRect(x: x, y: ear - big, width: big, height: big - 0.5).insetBy(dx: Self.cover, dy: 0)
        return Path(roundedRect: rect, cornerSize: CGSize(width: radius + Self.cover, height: radius + Self.cover),
                    style: .continuous).cgPath
    }

    /// How far the curve reaches over the window, in points
    private static let cover: CGFloat = 1

    var body: some View {
        let ear = Self.size(for: radius)
        // One point taller than the curve, to overlap the bar and leave no seam
        let area = CGRect(x: 0, y: 0, width: ear, height: ear + 1)

        // Exactly the colour of the bar, whatever is behind
        Path(CGPath(rect: area, transform: nil).subtracting(windowOutline(ear)))
            .fill(Win11.bar)
            .frame(width: ear, height: ear + 1)
    }
}

/// A click-through window holding one curve, just above the taskbar
final class CornerEarWindow: ActiveAppearancePanel {
    init(screen: NSScreen, side: CornerEar.Side, barHeight: CGFloat) {
        let radius = CornerEar.radius
        let ear = CornerEar.size(for: radius)
        let x = side == .left ? screen.frame.minX : screen.frame.maxX - ear
        let frame = NSRect(x: x, y: screen.frame.minY + barHeight - 1, width: ear, height: ear + 1)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = NSHostingView(rootView: CornerEar(side: side, radius: radius))
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        canHide = false
    }
}

/// Whether any application window is showing on a display (the desktop alone does not count)
enum VisibleWindows {
    static func exist(on screen: NSScreen) -> Bool {
        guard let primary = NSScreen.screens.first else { return false }
        let area = WindowGeometry.axRect(fromCocoa: screen.frame, primaryHeight: primary.frame.height)
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.width >= 200, bounds.height >= 150, bounds.intersects(area),
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let app = NSRunningApplication(processIdentifier: pid) else { return false }
            // Helpers and system agents keep windows around that nobody sees as such
            return app.activationPolicy == .regular || pid == ProcessInfo.processInfo.processIdentifier
        }
    }
}

/// Black rounded corners at the bottom of the screen, like the ones the display has at the top
struct ScreenBottomCorners: View {
    var body: some View {
        let radius = CornerEar.radius
        let size = CornerEar.size(for: radius)
        HStack(spacing: 0) {
            corner(.left, radius: radius, size: size)
            Spacer(minLength: 0)
            corner(.right, radius: radius, size: size)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false) // the buttons underneath stay clickable to the very edge
    }

    private func corner(_ side: CornerEar.Side, radius: CGFloat, size: CGFloat) -> some View {
        let big = size * 4
        let x = side == .left ? 0 : size - big
        let screen = Path(roundedRect: CGRect(x: x, y: size - big, width: big, height: big),
                          cornerSize: CGSize(width: radius, height: radius), style: .continuous).cgPath
        let square = CGPath(rect: CGRect(x: 0, y: 0, width: size, height: size), transform: nil)
        return Path(square.subtracting(screen))
            .fill(Color.black)
            .frame(width: size, height: size)
    }
}
