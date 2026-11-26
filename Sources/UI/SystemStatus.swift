import SwiftUI
import AppKit
import CoreWLAN
import CoreAudio
import IOKit.ps

/// Network, volume and battery for the tray, read every few seconds
final class SystemStatus: ObservableObject {
    static let shared = SystemStatus()

    @Published private(set) var wifiOn = true
    @Published private(set) var volume: Float = 1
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
        let wifi = CWWiFiClient.shared().interface()?.powerOn() ?? false
        if wifi != wifiOn { wifiOn = wifi }
        let level = outputVolume()
        if level != volume { volume = level }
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

    /// 0 when muted; 1 when the output device has no volume control
    private func outputVolume() -> Float {
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
        else { return 1 }
        var muted: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
                                             mElement: kAudioObjectPropertyElementMain)
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr, muted != 0 { return 0 }
        var value: Float32 = 1
        size = UInt32(MemoryLayout<Float32>.size)
        address.mSelector = kAudioDevicePropertyVolumeScalar
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : 1
    }
}

/// Wi-Fi, volume and battery. Each opens its page in System Settings.
struct SystemStatusSection: View {
    @ObservedObject private var status = SystemStatus.shared

    var body: some View {
        HStack(spacing: 0) {
            icon(status.wifiOn ? "wifi" : "wifi.slash", "Wi-Fi", "com.apple.wifi-settings-extension")
            icon(status.volume == 0 ? "speaker.slash" : (status.volume < 0.5 ? "speaker.wave.1" : "speaker.wave.2"),
                 "Volume \(Int(status.volume * 100))%", "com.apple.Sound-Settings.extension")
            if let level = status.battery {
                icon(status.charging ? "battery.100percent.bolt" : "battery.\(max(0, min(4, (level + 12) / 25)) * 25)percent",
                     "Battery \(level)%", "com.apple.Battery-Settings.extension")
            }
        }
    }

    private func icon(_ symbol: String, _ help: String, _ pane: String) -> some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(url) }
        } label: {
            Image(systemName: symbol).font(.system(size: 14)).foregroundColor(Win11.text)
                .win11Button(width: 26)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
