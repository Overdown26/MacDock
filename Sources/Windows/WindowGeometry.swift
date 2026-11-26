import CoreGraphics

/// Where a window can be placed, as in Windows 11
enum SnapZone: String, Equatable, CaseIterable {
    case maximize, left, right, topLeft, topRight, bottomLeft, bottomRight
}

/// A display in Accessibility coordinates (origin at the top-left of the primary display)
struct ScreenArea: Equatable {
    let frame: CGRect
    /// Space available to windows: without menu bar, system Dock and MacDock
    let workArea: CGRect
}

/// Pure geometry, kept free of AppKit state so it can be tested
enum WindowGeometry {
    static let edgeMargin: CGFloat = 2
    static let cornerSize: CGFloat = 60

    /// Cocoa coordinates grow upwards from the primary display; Accessibility grows downwards
    static func axRect(fromCocoa rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func screenArea(frame: CGRect, visibleFrame: CGRect, taskbarHeight: CGFloat) -> ScreenArea {
        let bottom = min(visibleFrame.maxY, frame.maxY - taskbarHeight)
        let work = CGRect(x: visibleFrame.minX, y: visibleFrame.minY,
                          width: visibleFrame.width, height: bottom - visibleFrame.minY)
        return ScreenArea(frame: frame, workArea: work)
    }

    static func rect(for zone: SnapZone, in area: CGRect) -> CGRect {
        let leftWidth = (area.width / 2).rounded(.down)
        let topHeight = (area.height / 2).rounded(.down)
        let right = area.minX + leftWidth, lower = area.minY + topHeight
        let rightWidth = area.width - leftWidth, bottomHeight = area.height - topHeight
        switch zone {
        case .maximize: return area
        case .left: return CGRect(x: area.minX, y: area.minY, width: leftWidth, height: area.height)
        case .right: return CGRect(x: right, y: area.minY, width: rightWidth, height: area.height)
        case .topLeft: return CGRect(x: area.minX, y: area.minY, width: leftWidth, height: topHeight)
        case .topRight: return CGRect(x: right, y: area.minY, width: rightWidth, height: topHeight)
        case .bottomLeft: return CGRect(x: area.minX, y: lower, width: leftWidth, height: bottomHeight)
        case .bottomRight: return CGRect(x: right, y: lower, width: rightWidth, height: bottomHeight)
        }
    }

    /// Zone under the cursor when a window is released, if any
    static func zone(at p: CGPoint, in screen: CGRect) -> SnapZone? {
        let left = p.x <= screen.minX + edgeMargin
        let right = p.x >= screen.maxX - 1 - edgeMargin
        let top = p.y <= screen.minY + edgeMargin
        let bottom = p.y >= screen.maxY - 1 - edgeMargin
        let nearLeft = p.x < screen.minX + cornerSize, nearRight = p.x > screen.maxX - cornerSize
        let nearTop = p.y < screen.minY + cornerSize, nearBottom = p.y > screen.maxY - cornerSize

        if (left && nearTop) || (top && nearLeft) { return .topLeft }
        if (right && nearTop) || (top && nearRight) { return .topRight }
        if (left && nearBottom) || (bottom && nearLeft) { return .bottomLeft }
        if (right && nearBottom) || (bottom && nearRight) { return .bottomRight }
        if top { return .maximize }
        if left { return .left }
        if right { return .right }
        return nil
    }

    static func screen(at point: CGPoint, in screens: [ScreenArea]) -> ScreenArea? {
        screens.first { $0.frame.contains(point) }
    }

    /// The display showing most of the window
    static func screen(for window: CGRect, in screens: [ScreenArea]) -> ScreenArea? {
        func overlap(_ s: ScreenArea) -> CGFloat {
            let i = s.frame.intersection(window)
            return i.isNull ? 0 : i.width * i.height
        }
        return screens.max { overlap($0) < overlap($1) }
    }

    static func matches(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    /// Frame for a window restored while being dragged: the cursor keeps the same
    /// relative horizontal position and the same distance from the top edge
    static func draggedFrame(restoring size: CGSize, from placed: CGRect, grab: CGPoint, cursor: CGPoint) -> CGRect {
        let ratio = placed.width > 0 ? min(max((grab.x - placed.minX) / placed.width, 0), 1) : 0.5
        let origin = CGPoint(x: (cursor.x - size.width * ratio).rounded(),
                             y: (cursor.y - (grab.y - placed.minY)).rounded())
        return CGRect(origin: origin, size: size)
    }

    static func interpolate(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(x: (a.minX + (b.minX - a.minX) * t).rounded(),
               y: (a.minY + (b.minY - a.minY) * t).rounded(),
               width: (a.width + (b.width - a.width) * t).rounded(),
               height: (a.height + (b.height - a.height) * t).rounded())
    }

    /// Used when a maximized window has no remembered frame
    static func defaultRestoredFrame(in area: CGRect) -> CGRect {
        area.insetBy(dx: (area.width / 6).rounded(), dy: (area.height / 8).rounded())
    }
}
