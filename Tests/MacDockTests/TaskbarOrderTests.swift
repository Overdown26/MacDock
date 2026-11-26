import XCTest
@testable import MacDock

final class TaskbarOrderTests: XCTestCase {
    private func arrange(_ items: [String], _ order: [String]) -> [String] {
        TaskbarOrder.arrange(items, order: order) { $0 }
    }

    func testSavedAppsFirstAndNewOnesKeepTheirOrder() {
        XCTAssertEqual(arrange(["a", "b", "c", "d"], ["c", "a"]), ["c", "a", "b", "d"])
        XCTAssertEqual(arrange(["a", "b"], []), ["a", "b"])
    }

    func testMovingRightAndLeft() {
        let showing = ["a", "b", "c"]
        XCTAssertEqual(arrange(showing, TaskbarOrder.saved([], moving: "a", by: 2, showing: showing)), ["b", "c", "a"])
        XCTAssertEqual(arrange(showing, TaskbarOrder.saved([], moving: "c", by: -1, showing: showing)), ["a", "c", "b"])
        XCTAssertEqual(arrange(showing, TaskbarOrder.saved([], moving: "b", by: 9, showing: showing)), ["a", "c", "b"])
    }

    func testClosedAppsKeepTheirPlace() {
        let saved = TaskbarOrder.saved(["x", "closed", "y", "z"], moving: "z", by: -2, showing: ["x", "y", "z"])
        XCTAssertEqual(saved, ["z", "closed", "x", "y"])
    }
}
