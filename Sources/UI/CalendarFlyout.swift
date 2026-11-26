import SwiftUI
import AppKit

/// One cell of the month grid
struct CalendarDay: Identifiable, Equatable {
    let date: Date
    let number: Int
    let isInMonth: Bool
    var id: Date { date }
}

enum MonthGrid {
    /// Six full weeks starting on the calendar's first weekday, as in the Windows flyout
    static func days(containing date: Date, calendar: Calendar) -> [CalendarDay] {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let weekday = calendar.component(.weekday, from: month.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        guard let first = calendar.date(byAdding: .day, value: -leading, to: month.start) else { return [] }
        return (0..<42).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { return nil }
            return CalendarDay(date: day, number: calendar.component(.day, from: day),
                               isInMonth: calendar.isDate(day, equalTo: month.start, toGranularity: .month))
        }
    }
}

/// Turns scrolling into whole months. Fingers moving up (content scrolling down) goes forward.
struct MonthScroller {
    /// Trackpad travel, in points, for one month
    static let distance: CGFloat = 50
    private var travelled: CGFloat = 0

    /// A new gesture starts from zero
    mutating func reset() { travelled = 0 }

    /// Months to move for this event; `precise` is a trackpad, otherwise a mouse wheel notch
    mutating func months(for deltaY: CGFloat, precise: Bool) -> Int {
        guard precise else { return deltaY < 0 ? 1 : (deltaY > 0 ? -1 : 0) }
        travelled += deltaY
        let steps = Int(travelled / Self.distance)
        travelled -= CGFloat(steps) * Self.distance
        return -steps
    }
}

final class CalendarModel: ObservableObject {
    @Published var shown = Date()

    func move(months: Int) {
        shown = Calendar(identifier: .gregorian).date(byAdding: .month, value: months, to: shown) ?? shown
    }
}

struct CalendarView: View {
    static let width: CGFloat = 320

    @ObservedObject var model: CalendarModel

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_US_POSIX")
        c.firstWeekday = 1 // Sunday, the Windows default in English
        return c
    }()

    var body: some View {
        VStack(spacing: 0) {
            Text(format(Date(), "EEEE, MMMM d"))
                .font(Win11.font(14))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)

            Divider()

            HStack(spacing: 4) {
                Button { model.shown = Date() } label: {
                    Text(format(model.shown, "MMMM yyyy")).font(Win11.font(14)).fontWeight(.semibold)
                }
                .buttonStyle(.plain)
                .help("Go to today")
                Spacer()
                arrow("chevron.up", "Previous month", -1)
                arrow("chevron.down", "Next month", 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            // Plain stacks: the panel is sized from this view, and a lazy grid reports too little
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"], id: \.self) { name in
                        Text(name).font(Win11.font(12)).fontWeight(.semibold).frame(width: 40, height: 28)
                    }
                }
                let days = MonthGrid.days(containing: model.shown, calendar: calendar)
                ForEach(Array(stride(from: 0, to: days.count, by: 7)), id: \.self) { start in
                    HStack(spacing: 2) {
                        ForEach(days[start..<min(start + 7, days.count)]) { day in
                            cell(day)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .foregroundColor(Win11.text)
        .frame(width: Self.width)
        .background(Win11.bar.opacity(0.88))
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Win11.barBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .environment(\.colorScheme, .light)
        .padding(MacStyle.panelMargin)
        .onExitCommand { CalendarController.shared.close() }
    }

    private func cell(_ day: CalendarDay) -> some View {
        let isToday = calendar.isDateInToday(day.date)
        return Text("\(day.number)")
            .font(Win11.font(13))
            .foregroundColor(isToday ? .white : (day.isInMonth ? Win11.text : Win11.idleIndicator))
            .frame(width: 36, height: 36)
            .background(Circle().fill(isToday ? Win11.accent : Color.clear))
            .frame(width: 40, height: 38)
    }

    private func arrow(_ symbol: String, _ help: String, _ months: Int) -> some View {
        Button {
            model.move(months: months)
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

    private var panel: NSPanel?
    private var monitors: [Any] = []
    private var closedAt = Date.distantPast
    private var scroller = MonthScroller()

    private init() {}

    func toggle(on screen: NSScreen) {
        if panel != nil {
            close()
        } else if Date().timeIntervalSince(closedAt) > 0.4 {
            // The click that just closed it must not open it again
            open(on: screen)
        }
    }

    private func open(on screen: NSScreen) {
        let model = CalendarModel()
        let view = NSHostingView(rootView: CalendarView(model: model))
        let size = view.fittingSize
        let panel = StartMenuPanel(contentRect: NSRect(origin: .zero, size: size),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = view
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.setFrameOrigin(NSPoint(x: screen.frame.maxX - size.width + MacStyle.panelMargin - 12,
                                     y: screen.frame.minY + Win11.barHeight + 12 - MacStyle.panelMargin))
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel

        // Two-finger swipe (or mouse wheel) over the calendar moves between months
        scroller.reset()
        if let scroll = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            guard let self = self, event.window === self.panel else { return event }
            guard event.momentumPhase.isEmpty else { return nil } // no coasting past the month
            if event.phase.contains(.began) { self.scroller.reset() }
            let months = self.scroller.months(for: event.scrollingDeltaY, precise: event.hasPreciseScrollingDeltas)
            if months != 0 { model.move(months: months) }
            return nil
        }) { monitors.append(scroll) }

        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            self?.close()
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            if let self = self, let panel = self.panel, !panel.frame.contains(NSEvent.mouseLocation) { self.close() }
            return event
        }) { monitors.append(local) }
    }

    func close() {
        guard let panel = panel else { return }
        closedAt = Date()
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        panel.orderOut(nil)
        self.panel = nil
    }
}
