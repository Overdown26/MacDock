import SwiftUI
import AppKit
import IOKit.ps

/// Battery level for the tray, read every few seconds
final class SystemStatus: ObservableObject {
    static let shared = SystemStatus()

    /// Nil on a Mac without battery
    @Published private(set) var battery: Int?
    @Published private(set) var charging = false

    private var timer: Timer?

    private init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        timer?.tolerance = 2
    }

    private func refresh() {
        let power = powerState()
        if power.level != battery { battery = power.level }
        if power.charging != charging { charging = power.charging }
    }

    private func powerState() -> (level: Int?, charging: Bool) {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        for source in IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef] {
            if let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
               let current = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 {
                return (current * 100 / max, (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue)
            }
        }
        return (nil, false)
    }
}

/// Battery with the percentage inside. Opens Battery in System Settings.
struct SystemStatusSection: View {
    @ObservedObject private var status = SystemStatus.shared

    var body: some View {
        if let level = status.battery {
            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                BatteryIcon(level: level, charging: status.charging)
                    .modifier(Win11Button(width: 66))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Battery")
            .help(status.charging ? "Battery \(level)%, power adapter" : "Battery \(level)%")
        }
    }
}

/// The Windows 11 battery: thin rounded outline with the level inset, terminal on the right and
/// the percentage beside it. Black on battery, yellow under 20 %, green with a bolt on power.
struct BatteryIcon: View {
    let level: Int
    let charging: Bool

    static let size = CGSize(width: 23.4, height: 12.6)
    private let inset: CGFloat = 2.2

    private var fill: Color {
        if charging { return Color(hex: 0x107C10) }
        return level < 20 ? Color(hex: 0xEAA300) : Win11.text
    }

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 0.8) {
                glyph
                UnevenRoundedRectangle(bottomTrailingRadius: 1.3, topTrailingRadius: 1.3)
                    .fill(Win11.text)
                    .frame(width: 1.5, height: 5)
            }
            Text("\(level)%").font(Win11.font(12)).foregroundColor(Win11.text)
        }
        .fixedSize()
    }

    private var glyph: some View {
        let size = Self.size
        let inner = CGSize(width: size.width - 2 * inset, height: size.height - 2 * inset)
        let filled = inner.width * CGFloat(min(max(level, 0), 100)) / 100

        return ZStack {
            ZStack {
                RoundedRectangle(cornerRadius: 3.6, style: .continuous)
                    .strokeBorder(Win11.text, lineWidth: 1.1)
                RoundedRectangle(cornerRadius: 1.8, style: .continuous)
                    .fill(fill)
                    .frame(width: inner.width, height: inner.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: filled) }
                if charging {
                    // Clears the outline and the level around the bolt
                    Bolt().stroke(Color.black, style: StrokeStyle(lineWidth: 2.9, lineJoin: .round))
                        .frame(width: Bolt.size.width, height: Bolt.size.height)
                        .offset(y: Bolt.lift)
                        .blendMode(.destinationOut)
                }
            }
            .compositingGroup()
            if charging {
                Bolt().fill(Win11.text)
                    .frame(width: Bolt.size.width, height: Bolt.size.height)
                    .offset(y: Bolt.lift)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Lightning bolt that sits in the middle, rising above the top edge of the battery
private struct Bolt: Shape {
    static let size = CGSize(width: 6.8, height: 11.7)
    static let lift: CGFloat = -2.9

    func path(in r: CGRect) -> Path {
        let points: [(CGFloat, CGFloat)] = [(0.62, 0), (0.04, 0.58), (0.44, 0.58), (0.32, 1), (0.96, 0.40), (0.55, 0.40)]
        var path = Path()
        path.addLines(points.map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) })
        path.closeSubpath()
        return path
    }
}
