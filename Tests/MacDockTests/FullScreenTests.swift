import XCTest
@testable import MacDock

final class FullScreenTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)

    private func candidate(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Bool {
        FullScreenDetector.mayBeFullScreen(CGRect(x: x, y: y, width: w, height: h), screen)
    }

    func testFullScreenShapesAreChecked() {
        XCTAssertTrue(candidate(0, 33, 1470, 923))   // below the notch
        XCTAssertTrue(candidate(0, 0, 1470, 956))
        XCTAssertTrue(candidate(735, 33, 735, 923))  // half of a Split View
    }

    func testWindowsThatLeaveTheTaskbarFreeAreNot() {
        XCTAssertFalse(candidate(0, 33, 1470, 875))  // maximized by MacDock
        XCTAssertFalse(candidate(0, 470, 735, 486))  // snapped to a bottom quarter
        XCTAssertFalse(candidate(1470, 0, 1920, 1080)) // another display
    }

    func testCoveringTheDisplay() {
        XCTAssertTrue(FullScreenDetector.coversDisplay(screen, screen))
        XCTAssertFalse(FullScreenDetector.coversDisplay(CGRect(x: 0, y: 33, width: 1470, height: 923), screen))
    }

    func testFullScreenSpaceIsReadPerDisplay() {
        let displays: [[String: Any]] = [
            ["Display Identifier": "A", "Current Space": ["type": 4]],
            ["Display Identifier": "B", "Current Space": ["type": 0]]
        ]
        XCTAssertTrue(LastWindow.isFullScreenSpace(displays, display: "A"))
        XCTAssertFalse(LastWindow.isFullScreenSpace(displays, display: "B"))
        XCTAssertFalse(LastWindow.isFullScreenSpace(displays, display: "unknown"))
        XCTAssertTrue(LastWindow.isFullScreenSpace([["Display Identifier": "Main", "Current Space": ["type": 4]]],
                                                   display: "A"))
    }
}
