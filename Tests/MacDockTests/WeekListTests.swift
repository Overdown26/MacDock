import XCTest
@testable import MacDock

final class WeekListTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Mexico_City")!
        c.firstWeekday = 1
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private func parts(_ date: Date) -> [Int] {
        [calendar.component(.year, from: date), calendar.component(.month, from: date), calendar.component(.day, from: date)]
    }

    func testOpensOnTheCurrentMonth() {
        let weeks = WeekList(today: date(2026, 11, 26), calendar: calendar)
        XCTAssertEqual(parts(weeks.days(at: weeks.currentIndex)[0]), [2026, 11, 1])
        XCTAssertEqual(parts(weeks.month(forTopRow: weeks.currentIndex)), [2026, 11, 1])
    }

    func testRowsAreConsecutiveWeeks() {
        let weeks = WeekList(today: date(2026, 11, 26), calendar: calendar)
        XCTAssertEqual(parts(weeks.days(at: weeks.currentIndex - 1)[0]), [2026, 10, 25])
        XCTAssertEqual(parts(weeks.days(at: weeks.currentIndex + 1)[0]), [2026, 11, 8])
        XCTAssertEqual(weeks.days(at: 0).count, 7)
    }

    func testScrollingToAMonthShowsThatMonthFromItsFirstWeek() {
        let weeks = WeekList(today: date(2026, 11, 26), calendar: calendar)
        for offset in -30...30 {
            let target = calendar.date(byAdding: .month, value: offset, to: date(2026, 11, 1))!
            let row = weeks.row(ofMonth: target)
            XCTAssertTrue(weeks.days(at: row).contains { parts($0) == [parts(target)[0], parts(target)[1], 1] })
            XCTAssertEqual(parts(weeks.month(forTopRow: row)).prefix(2), parts(target).prefix(2))
        }
    }
}
