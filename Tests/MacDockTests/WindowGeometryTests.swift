import XCTest
@testable import MacDock

final class WindowGeometryTests: XCTestCase {
    private let frame = CGRect(x: 0, y: 0, width: 1470, height: 956)
    private let visible = CGRect(x: 0, y: 33, width: 1470, height: 923)

    func testWorkAreaLeavesRoomForTaskbar() {
        let area = WindowGeometry.screenArea(frame: frame, visibleFrame: visible, taskbarHeight: 44)
        XCTAssertEqual(area.workArea, CGRect(x: 0, y: 33, width: 1470, height: 879))
    }

    func testSystemDockTallerThanTaskbarWins() {
        let withDock = CGRect(x: 0, y: 33, width: 1470, height: 840)
        let area = WindowGeometry.screenArea(frame: frame, visibleFrame: withDock, taskbarHeight: 44)
        XCTAssertEqual(area.workArea.maxY, 873)
    }

    func testCocoaConversionForSecondDisplayAbove() {
        let above = CGRect(x: 0, y: 956, width: 1920, height: 1080)
        XCTAssertEqual(WindowGeometry.axRect(fromCocoa: above, primaryHeight: 956).minY, -1080)
    }

    func testHalvesAndQuartersTileTheAreaExactly() {
        let area = CGRect(x: -1921, y: 33, width: 1921, height: 879)
        let l = WindowGeometry.rect(for: .left, in: area), r = WindowGeometry.rect(for: .right, in: area)
        XCTAssertEqual(l.maxX, r.minX)
        XCTAssertEqual(l.union(r), area)
        let quarters: [SnapZone] = [.topLeft, .topRight, .bottomLeft, .bottomRight]
        let rects = quarters.map { WindowGeometry.rect(for: $0, in: area) }
        XCTAssertEqual(rects.reduce(rects[0]) { $0.union($1) }, area)
        XCTAssertEqual(rects.reduce(0) { $0 + $1.width * $1.height }, area.width * area.height)
    }

    func testZones() {
        let cases: [(CGPoint, SnapZone?)] = [
            (CGPoint(x: 735, y: 0), .maximize), (CGPoint(x: 0, y: 480), .left),
            (CGPoint(x: 1469, y: 480), .right), (CGPoint(x: 0, y: 10), .topLeft),
            (CGPoint(x: 1469, y: 10), .topRight), (CGPoint(x: 0, y: 950), .bottomLeft),
            (CGPoint(x: 1469, y: 950), .bottomRight), (CGPoint(x: 1440, y: 0), .topRight),
            (CGPoint(x: 735, y: 955), nil), (CGPoint(x: 700, y: 400), nil), (CGPoint(x: 3, y: 480), nil)
        ]
        for (point, expected) in cases {
            XCTAssertEqual(WindowGeometry.zone(at: point, in: frame), expected, "\(point)")
        }
    }

    func testScreenWithLargestOverlap() {
        let a = ScreenArea(frame: frame, workArea: frame)
        let other = CGRect(x: 1470, y: 0, width: 1920, height: 1080)
        let b = ScreenArea(frame: other, workArea: other)
        XCTAssertEqual(WindowGeometry.screen(for: CGRect(x: 1300, y: 100, width: 800, height: 500), in: [a, b]), b)
        XCTAssertEqual(WindowGeometry.screen(for: CGRect(x: 100, y: 100, width: 800, height: 500), in: [a, b]), a)
    }

    func testDraggedFrameKeepsCursorProportion() {
        let placed = CGRect(x: 0, y: 33, width: 1470, height: 879)
        let result = WindowGeometry.draggedFrame(restoring: CGSize(width: 800, height: 500), from: placed,
                                                 grab: CGPoint(x: 1102.5, y: 45), cursor: CGPoint(x: 900, y: 300))
        XCTAssertEqual(result, CGRect(x: 300, y: 288, width: 800, height: 500))
    }
}
