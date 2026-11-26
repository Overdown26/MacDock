import SwiftUI
import AppKit

/// The calendar is one long column of weeks, ten years either side of today
struct WeekList {
    static let reach = 520

    let calendar: Calendar
    /// First day of the week that holds the 1st of the current month
    private let origin: Date

    init(today: Date, calendar: Calendar) {
        self.calendar = calendar
        origin = Self.weekStart(Self.monthStart(today, calendar), calendar)
    }

    var indices: Range<Int> { 0..<(2 * Self.reach + 1) }

    /// Row where the current month begins
    var currentIndex: Int { Self.reach }

    func days(at index: Int) -> [Date] {
        let start = calendar.date(byAdding: .day, value: 7 * (index - Self.reach), to: origin) ?? origin
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// The month on screen when `index` is the top row: that of the middle of the third row
    func month(forTopRow index: Int) -> Date {
        let row = min(max(index + 2, indices.lowerBound), indices.upperBound - 1)
        return Self.monthStart(days(at: row)[3], calendar)
    }

    /// Row where a month begins, so that it can be scrolled to the top
    func row(ofMonth month: Date) -> Int {
        let start = Self.weekStart(Self.monthStart(month, calendar), calendar)
        let days = calendar.dateComponents([.day], from: origin, to: start).day ?? 0
        return min(max(Self.reach + Int((Double(days) / 7).rounded()), indices.lowerBound), indices.upperBound - 1)
    }

    private static func monthStart(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private static func weekStart(_ date: Date, _ calendar: Calendar) -> Date {
        let back = (calendar.component(.weekday, from: date) - calendar.firstWeekday + 7) % 7
        return calendar.date(byAdding: .day, value: -back, to: date) ?? date
    }
}

/// Reports how far the weeks have been scrolled. Before macOS 15 the title does not follow.
private struct ScrollOffsetReader: ViewModifier {
    let onChange: (CGFloat) -> Void

    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, offset in
                onChange(offset)
            }
        } else {
            content
        }
    }
}

struct CalendarView: View {
    static let width: CGFloat = 320
    private static let rowHeight: CGFloat = 40
    private static let visibleRows = 6

    @State private var topRow = WeekList.reach

    private let calendar: Calendar
    private let weeks: WeekList

    init() {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_US_POSIX")
        c.firstWeekday = 1 // Sunday, the Windows default in English
        calendar = c
        weeks = WeekList(today: Date(), calendar: c)
    }

    var body: some View {
        let month = weeks.month(forTopRow: topRow)

        VStack(spacing: 0) {
            Text(format(Date(), "EEEE, MMMM d"))
                .font(Win11.font(14))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)

            Divider()

            ScrollViewReader { scroller in
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Button { scroll(scroller, to: weeks.currentIndex) } label: {
                            Text(format(month, "MMMM yyyy")).font(Win11.font(14)).fontWeight(.semibold)
                        }
                        .buttonStyle(.plain)
                        .help("Go to today")
                        Spacer()
                        arrow("chevron.up", "Previous month", scroller, month, -1)
                        arrow("chevron.down", "Next month", scroller, month, 1)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                    HStack(spacing: 2) {
                        ForEach(["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"], id: \.self) { name in
                            Text(name).font(Win11.font(12)).fontWeight(.semibold).frame(width: 40, height: 28)
                        }
                    }

                    // One long page: it follows the fingers and coasts like any other scroll
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(weeks.indices, id: \.self) { index in
                                HStack(spacing: 2) {
                                    ForEach(weeks.days(at: index), id: \.self) { day in
                                        cell(day, month: month)
                                    }
                                }
                                .frame(height: Self.rowHeight)
                                .id(index)
                            }
                        }
                    }
                    .frame(height: Self.rowHeight * CGFloat(Self.visibleRows))
                    .modifier(ScrollOffsetReader { offset in
                        let row = Int((offset / Self.rowHeight).rounded())
                        if row != topRow { topRow = row }
                    })
                    .onAppear { scroller.scrollTo(weeks.currentIndex, anchor: .top) }
                }
            }
            .padding(.bottom, 8)
        }
        .foregroundColor(Win11.text)
        .frame(width: Self.width)
        .background(Win11.bar)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Win11.barBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .environment(\.colorScheme, .light)
        .padding(MacStyle.panelMargin)
        .onExitCommand { CalendarController.shared.close() }
    }

    private func cell(_ day: Date, month: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        return Text("\(calendar.component(.day, from: day))")
            .font(Win11.font(13))
            .foregroundColor(isToday ? .white : (inMonth ? Win11.text : Win11.idleIndicator))
            .frame(width: 36, height: 36)
            .background(Circle().fill(isToday ? Win11.accent : Color.clear))
            .frame(width: 40)
    }

    private func scroll(_ scroller: ScrollViewProxy, to row: Int) {
        withAnimation(.easeInOut(duration: 0.25)) { scroller.scrollTo(row, anchor: .top) }
    }

    private func arrow(_ symbol: String, _ help: String, _ scroller: ScrollViewProxy,
                       _ month: Date, _ step: Int) -> some View {
        Button {
            if let target = calendar.date(byAdding: .month, value: step, to: month) {
                scroll(scroller, to: weeks.row(ofMonth: target))
            }
        } label: {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 30, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = calendar.locale
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

/// Shows the calendar above the right end of the taskbar; a click outside closes it
final class CalendarController {
    static let shared = CalendarController()

    private let flyout = Flyout()

    private init() {}

    func toggle(on screen: NSScreen) {
        guard flyout.shouldOpen() else { return }
        EjectController.shared.close()
        WeatherController.shared.close()
        flyout.open(CalendarView(), on: screen)
    }

    func close() {
        flyout.close()
    }
}
