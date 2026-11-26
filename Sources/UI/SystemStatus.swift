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
                    .modifier(Win11Button(width: 48))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Battery")
            .help(status.charging ? "Battery \(level)%, power adapter" : "Battery \(level)%")
        }
    }
}

/// Drawn like the Windows 11 battery: thin rounded outline, inset level, terminal on the
/// right and a bolt over the lower left corner while on power. The percentage sits inside.
struct BatteryIcon: View {
    let level: Int
    let charging: Bool

    private let body_ = CGSize(width: 31, height: 16)
    private let inset: CGFloat = 2.5

    private var fill: Color {
        if charging { return Color(hex: 0x0F7B0F) }
        return level <= 20 ? Color(hex: 0xC42B1C) : Win11.text
    }

    var body: some View {
        let inner = CGSize(width: body_.width - 2 * inset, height: body_.height - 2 * inset)
        let filled = inner.width * CGFloat(min(max(level, 0), 100)) / 100

        HStack(spacing: 1) {
            ZStack {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .strokeBorder(Win11.text, lineWidth: 1.2)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(fill)
                    .frame(width: inner.width, height: inner.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: filled) }
                // Dark digits on the empty part, white ones on the filled part
                number.foregroundColor(Win11.text)
                    .frame(width: inner.width, height: inner.height)
                    .mask(alignment: .trailing) { Rectangle().frame(width: inner.width - filled) }
                number.foregroundColor(.white)
                    .frame(width: inner.width, height: inner.height)
                    .mask(alignment: .leading) { Rectangle().frame(width: filled) }
            }
            .frame(width: body_.width, height: body_.height)
            .overlay(alignment: .bottomLeading) {
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10, weight: .black))
                        .foregroundColor(Win11.text)
                        .shadow(color: Win11.bar, radius: 0.5)
                        .shadow(color: Win11.bar, radius: 0.5)
                        .shadow(color: Win11.bar, radius: 0.5)
                        .offset(x: -5, y: 3)
                }
            }
            UnevenRoundedRectangle(bottomTrailingRadius: 1.5, topTrailingRadius: 1.5)
                .fill(Win11.text)
                .frame(width: 2, height: 6)
        }
        .fixedSize()
    }

    private var number: some View {
        Text("\(level)").font(.system(size: 10, weight: .bold)).monospacedDigit()
    }
}
