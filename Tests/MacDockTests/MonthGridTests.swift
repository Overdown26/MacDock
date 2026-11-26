import XCTest
@testable import MacDock

final class MonthGridTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Mexico_City")!
        c.firstWeekday = 1
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testNovember2026StartsOnSunday() {
        let days = MonthGrid.days(containing: date(2026, 11, 26), calendar: calendar)
        XCTAssertEqual(days.count, 42)
        XCTAssertEqual(days[0].number, 1)
        XCTAssertTrue(days[0].isInMonth)
        XCTAssertEqual(days.filter(\.isInMonth).count, 30)
        XCTAssertEqual(days[30].number, 1)
        XCTAssertFalse(days[30].isInMonth)
    }

    func testLeapFebruaryShowsDaysOfPreviousMonth() {
        let days = MonthGrid.days(containing: date(2028, 2, 10), calendar: calendar)
        XCTAssertEqual(days[0].number, 30) // Sunday, January 30
        XCTAssertFalse(days[0].isInMonth)
        XCTAssertEqual(days.filter(\.isInMonth).count, 29)
    }

    func testSwipeNeedsAFullDistancePerMonth() {
        var scroller = MonthScroller()
        XCTAssertEqual(scroller.months(for: -30, precise: true), 0)
        XCTAssertEqual(scroller.months(for: -30, precise: true), 1) // fingers up: next month
        scroller.reset()
        XCTAssertEqual(scroller.months(for: 120, precise: true), -2)
        scroller.reset()
        XCTAssertEqual(scroller.months(for: -1, precise: false), 1) // one wheel notch
        XCTAssertEqual(scroller.months(for: 0, precise: false), 0)
    }
}
