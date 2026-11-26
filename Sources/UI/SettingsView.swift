import SwiftUI
import AppKit
import ServiceManagement

/// Modern Settings View for MacDock
struct SettingsView: View {
    @State private var selectedTab: SettingsTab = .general
    
    enum SettingsTab: String, CaseIterable {
        case general
        case appearance
        case behavior
        case shortcuts
        case blacklist
        case about
        
        var displayName: String {
            switch self {
            case .general: return LocalizationManager.shared.string("settings.general")
            case .appearance: return LocalizationManager.shared.string("settings.appearance")
            case .behavior: return LocalizationManager.shared.string("settings.behavior")
            case .shortcuts: return LocalizationManager.shared.string("settings.shortcuts")
            case .blacklist: return LocalizationManager.shared.string("settings.blacklist")
            case .about: return LocalizationManager.shared.string("settings.about")
            }
        }
        
        var icon: String {
            switch self {
            case .general: return "gear"
            case .appearance: return "paintbrush"
            case .behavior: return "hand.tap"
            case .shortcuts: return "keyboard"
            case .blacklist: return "eye.slash"
            case .about: return "info.circle"
            }
        }
    }
    
    var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            VStack(spacing: 4) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    SidebarButton(
                        title: tab.displayName,
                        icon: tab.icon,
                        isSelected: selectedTab == tab
                    ) {
                        selectedTab = tab
                    }
                }
                Spacer()
            }
            .frame(width: 160)
            .padding(.vertical, 12)
            .background(Color(NSColor.controlBackgroundColor))
            
            // Divider
            Rectangle()
                .fill(Color(NSColor.separatorColor))
                .frame(width: 1)
            
            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch selectedTab {
                    case .general:
                        GeneralSettingsContent()
                    case .appearance:
                        AppearanceSettingsContent()
                    case .behavior:
                        BehaviorSettingsContent()
                    case .shortcuts:
                        ShortcutsSettingsContent()
                    case .blacklist:
                        BlacklistSettingsContent()
                    case .about:
                        AboutSettingsContent()
                    }
                }
                .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(NSColor.windowBackgroundColor))
        }
        .frame(width: 580, height: 420)
    }
}

// MARK: - Sidebar Button

struct SidebarButton: View {
    let title: String
    let icon: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 13))
                Spacer()
            }
            .foregroundColor(isSelected ? .white : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
    }
}

// MARK: - Section Header

struct SettingsSectionHeader: View {
    let title: String
    
    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.secondary)
            .padding(.bottom, 8)
    }
}

// MARK: - Setting Row

struct SettingRow<Content: View>: View {
    let title: String
    let subtitle: String?
    let content: Content
    
    init(title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }
    
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            content
        }
        .padding(.vertical, 6)
    }
}

// MARK: - General Settings

struct GeneralSettingsContent: View {
    @ObservedObject var settings = SettingsManager.shared
    @ObservedObject var localization = LocalizationManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Language / Dil
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: L("settings.general.language").uppercased())
                
                HStack {
                    Text(L("settings.general.language"))
                    Spacer()
                    Picker("", selection: $localization.currentLanguage) {
                        ForEach(localization.availableLanguages) { lang in
                            Text(lang.name).tag(lang.id)
                        }
                    }
                    .frame(width: 150)
                }
                .padding(.vertical, 4)
                
                Text("~/Library/Application Support/MacDock/Languages/")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
            
            Divider()
            
            // Startup
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "STARTUP")
                
                SettingRow(title: L("settings.general.launchAtLogin")) {
                    Toggle("", isOn: $settings.launchAtLogin)
                        .toggleStyle(.switch)
                        .onChange(of: settings.launchAtLogin) { newValue in
                            setLaunchAtLogin(enabled: newValue)
                        }
                }
                
                SettingRow(title: L("settings.general.hideDock")) {
                    Toggle("", isOn: $settings.hideDockWhileRunning)
                        .toggleStyle(.switch)
                }
            }
            
            Divider()
            
            // Clock
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "CLOCK")
                
                SettingRow(title: L("settings.appearance.showClock")) {
                    Toggle("", isOn: $settings.showClock)
                        .toggleStyle(.switch)
                }
            }
        }
    }
    
    private func setLaunchAtLogin(enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("Launch at login error: \(error)")
            }
        }
    }
}

// MARK: - Appearance Settings

struct AppearanceSettingsContent: View {
    @ObservedObject var settings = SettingsManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Simge Hizalama
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "ICON ALIGNMENT")
                
                SettingRow(title: "Icon position") {
                    Picker("", selection: $settings.iconAlignment) {
                        Text("Left").tag(SettingsManager.IconAlignment.left)
                        Text("Center").tag(SettingsManager.IconAlignment.center)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }
            
            Divider()
            
            // Öğe Genişliği
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "TASKBAR ITEM WIDTH")
                
                SettingRow(title: "Standard width", subtitle: "Default item width (px)") {
                    HStack(spacing: 12) {
                        Slider(value: $settings.taskbarItemWidth, in: 80...300, step: 10)
                            .frame(width: 120)
                        Text("\(Int(settings.taskbarItemWidth))px")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 50, alignment: .trailing)
                    }
                }
                
                SettingRow(title: "Minimum width", subtitle: "Items shrink to this when space runs out") {
                    HStack(spacing: 12) {
                        Slider(value: $settings.taskbarItemMinWidth, in: 32...100, step: 4)
                            .frame(width: 120)
                        Text("\(Int(settings.taskbarItemMinWidth))px")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 50, alignment: .trailing)
                    }
                }
            }
            
            Divider()
            
            // Arka Plan
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "BACKGROUND")
                
                SettingRow(title: "Color") {
                    ColorPicker("", selection: $settings.backgroundColor)
                        .labelsHidden()
                }
                
                SettingRow(title: "Opacity") {
                    HStack(spacing: 12) {
                        Slider(value: $settings.backgroundOpacity, in: 0.1...1)
                            .frame(width: 120)
                        Text("\(Int(settings.backgroundOpacity * 100))%")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }
        }
    }
}

// MARK: - Behavior Settings

struct BehaviorSettingsContent: View {
    @ObservedObject var settings = SettingsManager.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Tıklama Davranışı
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "CLICK BEHAVIOR")
                
                SettingRow(title: "When clicking the active app") {
                    Picker("", selection: $settings.clickBehavior) {
                        Text("Minimize").tag(SettingsManager.ClickBehavior.minimize)
                        Text("Hide").tag(SettingsManager.ClickBehavior.hide)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
            }
            
            Divider()
            
            // Pencere Gruplama
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "WINDOW GROUPING")
                
                SettingRow(title: "Group windows", subtitle: "One app = one icon") {
                    Toggle("", isOn: $settings.groupWindows)
                        .toggleStyle(.switch)
                }
            }
            
            Divider()
            
            // Özellikler
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "FEATURES")
                
                SettingRow(title: "Window list on hover", subtitle: "For apps with several windows") {
                    Toggle("", isOn: $settings.showThumbnails)
                        .toggleStyle(.switch)
                }
                
                SettingRow(title: "Quit apps with their last window",
                           subtitle: "Closing the last window quits the app. Finder and Claude always stay") {
                    Toggle("", isOn: Binding(get: { QuitOnClose.shared.isEnabled },
                                             set: { QuitOnClose.shared.isEnabled = $0 }))
                        .toggleStyle(.switch)
                }
                
                SettingRow(title: "Close with middle click") {
                    Toggle("", isOn: $settings.middleClickCloses)
                        .toggleStyle(.switch)
                }
                
            }
            
            Divider()
            
            // Çoklu Monitör
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "MULTIPLE MONITORS")
                
                SettingRow(title: "Only windows on this monitor", subtitle: "Each taskbar shows only the windows on its own screen") {
                    Toggle("", isOn: $settings.showWindowsOnCurrentMonitorOnly)
                        .toggleStyle(.switch)
                }
            }
        }
    }
}

// MARK: - Shortcuts Settings

struct ShortcutsSettingsContent: View {
    @ObservedObject var hotkeyManager = HotkeyManager.shared
    @State private var recordingAction: HotkeyAction?
    @State private var recordedShortcut: KeyboardShortcut?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L("settings.shortcuts.description"))
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            
            // Shortcuts list
            VStack(alignment: .leading, spacing: 12) {
                SettingsSectionHeader(title: L("settings.shortcuts.title"))
                
                ForEach(HotkeyAction.allCases, id: \.self) { action in
                    ShortcutRow(
                        action: action,
                        currentShortcut: hotkeyManager.shortcuts[action],
                        isRecording: recordingAction == action,
                        onStartRecording: {
                            recordingAction = action
                        },
                        onClear: {
                            hotkeyManager.clearShortcut(for: action)
                        }
                    )
                }
            }
            
            Spacer()
            
            // Instructions
            VStack(alignment: .leading, spacing: 4) {
                Text(L("settings.shortcuts.hint1"))
                Text(L("settings.shortcuts.hint2"))
                Text(L("settings.shortcuts.hint3"))
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
        }
        .onAppear {
            // Start local key monitor when recording
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if let action = self.recordingAction {
                    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
                    // Require at least one modifier
                    if !modifiers.isEmpty {
                        let shortcut = KeyboardShortcut(keyCode: UInt32(event.keyCode), modifiers: modifiers)
                        self.hotkeyManager.setShortcut(shortcut, for: action)
                        self.recordingAction = nil
                        return nil // Consume the event
                    }
                }
                return event
            }
        }
    }
}

struct ShortcutRow: View {
    let action: HotkeyAction
    let currentShortcut: KeyboardShortcut?
    let isRecording: Bool
    let onStartRecording: () -> Void
    let onClear: () -> Void
    
    var body: some View {
        HStack {
            Text(action.displayName)
                .frame(width: 150, alignment: .leading)
            
            Button(action: onStartRecording) {
                if isRecording {
                    Text(L("settings.shortcuts.recording"))
                        .foregroundColor(.orange)
                } else if let shortcut = currentShortcut {
                    Text(shortcut.displayString)
                        .foregroundColor(.primary)
                } else {
                    Text(L("settings.shortcuts.undefined"))
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.bordered)
            .frame(width: 120)
            
            if currentShortcut != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Blacklist Settings

struct BlacklistSettingsContent: View {
    @ObservedObject var blacklistManager = BlacklistManager.shared
    @State private var runningApps: [NSRunningApplication] = []
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Blacklisted apps do not appear in the taskbar.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
            
            // Kara Liste
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "BLACKLIST")
                
                if blacklistManager.blacklistedApps.isEmpty {
                    Text("The blacklist is empty")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .padding(.vertical, 20)
                } else {
                    ForEach(Array(blacklistManager.blacklistedApps), id: \.self) { bundleId in
                        HStack {
                            if let icon = getAppIcon(bundleId: bundleId) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 24, height: 24)
                            }
                            Text(getAppName(bundleId: bundleId))
                                .font(.system(size: 13))
                            Spacer()
                            Button("Remove") {
                                blacklistManager.removeFromBlacklist(bundleId: bundleId)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            
            Divider()
            
            // Uygulama Ekle
            VStack(alignment: .leading, spacing: 8) {
                SettingsSectionHeader(title: "ADD APPLICATION")
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(runningApps.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                            VStack(spacing: 4) {
                                Button(action: {
                                    if let bundleId = app.bundleIdentifier {
                                        blacklistManager.addToBlacklist(bundleId: bundleId)
                                    }
                                }) {
                                    if let icon = app.icon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .frame(width: 36, height: 36)
                                    }
                                }
                                .buttonStyle(.plain)
                                .disabled(app.bundleIdentifier.flatMap { blacklistManager.isBlacklisted(bundleId: $0) } ?? false)
                                .opacity(app.bundleIdentifier.flatMap { blacklistManager.isBlacklisted(bundleId: $0) } ?? false ? 0.4 : 1)
                                
                                Text(app.localizedName ?? "")
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                                    .frame(width: 50)
                            }
                        }
                    }
                }
                .frame(height: 70)
            }
            
            Spacer()
            
            Button("Clear Entire List") {
                blacklistManager.clearBlacklist()
            }
            .disabled(blacklistManager.blacklistedApps.isEmpty)
        }
        .onAppear {
            runningApps = NSWorkspace.shared.runningApplications
        }
    }
    
    private func getAppName(bundleId: String) -> String {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId }) {
            return app.localizedName ?? bundleId
        }
        return bundleId
    }
    
    private func getAppIcon(bundleId: String) -> NSImage? {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId }) {
            return app.icon
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }
}

// MARK: - About Settings

struct AboutSettingsContent: View {
    @ObservedObject var settings = SettingsManager.shared
    
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            
            // Logo
            ZStack {
                RoundedRectangle(cornerRadius: 20)
                    .fill(LinearGradient(
                        colors: [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 80, height: 80)
                
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 36, weight: .medium))
                    .foregroundColor(.white)
            }
            
            // App Info
            VStack(spacing: 4) {
                Text("MacDock")
                    .font(.system(size: 24, weight: .bold))
                
                Text("Version 2.0")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            
            // Description
            Text("Brings a Windows 11 style taskbar\nexperience to macOS.")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            
            Spacer()
            
            // Actions
            VStack(spacing: 12) {
                Button(action: { settings.resetToDefaults() }) {
                    Label("Reset to Defaults", systemImage: "arrow.counterclockwise")
                        .frame(width: 180)
                }
                .buttonStyle(.bordered)
                
                Button(role: .destructive, action: { NSApplication.shared.terminate(nil) }) {
                    Label("Quit MacDock", systemImage: "power")
                        .frame(width: 180)
                }
                .buttonStyle(.bordered)
            }
            
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Settings Window Controller

class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var settingsWindow: NSWindow?
    
    func showSettings() {
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        let settingsView = SettingsView()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "MacDock Settings"
        window.contentView = NSHostingView(rootView: settingsView)
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        
        settingsWindow = window
    }
}
