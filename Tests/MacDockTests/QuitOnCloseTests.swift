import XCTest
@testable import MacDock

final class QuitOnCloseTests: XCTestCase {
    private func may(_ id: String?, regular: Bool = true, own: Bool = false, kept: Set<String> = []) -> Bool {
        QuitOnClose.mayQuit(id, isRegular: regular, isOwn: own, kept: kept)
    }

    func testOrdinaryAppsQuit() {
        XCTAssertTrue(may("com.brave.Browser"))
    }

    func testProtectedAppsStay() {
        XCTAssertFalse(may("com.apple.finder"))
        XCTAssertFalse(may("com.anthropic.claudefordesktop"))
        XCTAssertFalse(may("com.spotify.client", kept: ["com.spotify.client"]))
        XCTAssertFalse(may("com.example.menubar", regular: false))
        XCTAssertFalse(may("com.macdock.app", own: true))
        XCTAssertFalse(may(nil))
    }

    func testOnlyAWindowOnAHiddenSpaceCountsWhenOffScreen() {
        XCTAssertFalse(LastWindow.isElsewhere([1], showing: [1]))       // closed, kept in memory
        XCTAssertTrue(LastWindow.isElsewhere([7], showing: [1]))        // waiting on another Space
        XCTAssertFalse(LastWindow.isElsewhere([], showing: [1]))
        XCTAssertFalse(LastWindow.isElsewhere([1, 7], showing: [1]))    // on every Space
    }

    func testOnlyTheTopCornersCanHoldACloseButton() {
        let window = CGRect(x: 100, y: 50, width: 1280, height: 800)
        XCTAssertTrue(QuitOnClose.isCloseCorner(CGPoint(x: 1360, y: 70), of: window))
        XCTAssertTrue(QuitOnClose.isCloseCorner(CGPoint(x: 120, y: 70), of: window))
        XCTAssertFalse(QuitOnClose.isCloseCorner(CGPoint(x: 700, y: 70), of: window))  // middle of the title
        XCTAssertFalse(QuitOnClose.isCloseCorner(CGPoint(x: 1360, y: 500), of: window)) // content
        XCTAssertFalse(QuitOnClose.isCloseCorner(CGPoint(x: 50, y: 70), of: window))    // outside
    }
}
