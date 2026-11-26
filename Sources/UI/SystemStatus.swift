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

/// Percentage and battery, as in the macOS menu bar. Opens Battery in System Settings.
struct SystemStatusSection: View {
    @ObservedObject private var status = SystemStatus.shared

    var body: some View {
        if let level = status.battery {
            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 5) {
                    Text("\(level)%").font(Win11.font(12))
                    Image(systemName: symbol(level)).font(.system(size: 15))
                }
                .foregroundColor(Win11.text)
                .fixedSize()
                .modifier(Win11Button(width: 66))
            }
            .buttonStyle(.plain)
            .help(status.charging ? "Battery \(level)%, power adapter" : "Battery \(level)%")
        }
    }

    private func symbol(_ level: Int) -> String {
        if status.charging { return "battery.100percent.bolt" }
        return "battery.\(max(0, min(4, (level + 12) / 25)) * 25)percent"
    }
}
