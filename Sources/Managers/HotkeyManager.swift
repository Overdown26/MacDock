import AppKit
import Carbon

/// Defines available actions that can be triggered by hotkeys
enum HotkeyAction: String, CaseIterable, Codable {
    case lockScreen = "lockScreen"
    case showDesktop = "showDesktop"
    case showStartMenu = "showStartMenu"
    case sleepDisplay = "sleepDisplay"
    
    var displayName: String {
        switch self {
        case .lockScreen: return L("action.lockScreen")
        case .showDesktop: return L("action.showDesktop")
        case .showStartMenu: return L("action.showStartMenu")
        case .sleepDisplay: return L("action.sleepDisplay")
        }
    }
    
    var defaultShortcut: KeyboardShortcut? {
        switch self {
        case .lockScreen: return KeyboardShortcut(keyCode: UInt32(kVK_ANSI_L), modifiers: [.command, .control])
        case .showDesktop: return KeyboardShortcut(keyCode: UInt32(kVK_ANSI_D), modifiers: [.command, .option])
        case .showStartMenu: return nil
        case .sleepDisplay: return nil
        }
    }
}

/// Represents a keyboard shortcut
struct KeyboardShortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: NSEvent.ModifierFlags
    
    var displayString: String {
        var parts: [String] = []
        if modifiers.contains(.control) { parts.append("⌃") }
        if modifiers.contains(.option) { parts.append("⌥") }
        if modifiers.contains(.shift) { parts.append("⇧") }
        if modifiers.contains(.command) { parts.append("⌘") }
        parts.append(keyCodeToString(keyCode))
        return parts.joined()
    }
    
    /// Convert to Carbon modifier flags
    var carbonModifiers: UInt32 {
        var mods: UInt32 = 0
        if modifiers.contains(.command) { mods |= UInt32(cmdKey) }
        if modifiers.contains(.option) { mods |= UInt32(optionKey) }
        if modifiers.contains(.control) { mods |= UInt32(controlKey) }
        if modifiers.contains(.shift) { mods |= UInt32(shiftKey) }
        return mods
    }
    
    private func keyCodeToString(_ code: UInt32) -> String {
        let keyMap: [UInt32: String] = [
            UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
            UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
            UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
            UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
            UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
            UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
            UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
            UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
            UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
            UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
            UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
            UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
            UInt32(kVK_ANSI_9): "9",
            UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
            UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
            UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
            UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
            UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
            UInt32(kVK_Escape): "⎋", UInt32(kVK_Delete): "⌫",
            UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
            UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓"
        ]
        return keyMap[code] ?? "?"
    }
    
    // Codable support for NSEvent.ModifierFlags
    enum CodingKeys: String, CodingKey {
        case keyCode, rawModifiers
    }
    
    init(keyCode: UInt32, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try container.decode(UInt32.self, forKey: .keyCode)
        let rawMods = try container.decode(UInt.self, forKey: .rawModifiers)
        modifiers = NSEvent.ModifierFlags(rawValue: rawMods)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyCode, forKey: .keyCode)
        try container.encode(modifiers.rawValue, forKey: .rawModifiers)
    }
}

/// Global hotkey handler function (C callback)
private func hotkeyCallback(
    nextHandler: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event = event else { return OSStatus(eventNotHandledErr) }
    
    var hotkeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotkeyID
    )
    
    if status == noErr {
        HotkeyManager.shared.handleHotkey(id: hotkeyID.id)
    }
    
    return noErr
}

/// Manages global keyboard shortcuts using Carbon API
class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()
    
    @Published var shortcuts: [HotkeyAction: KeyboardShortcut] = [:]
    
    private var hotkeyRefs: [HotkeyAction: EventHotKeyRef] = [:]
    private var eventHandler: EventHandlerRef?
    private var nextHotkeyID: UInt32 = 1
    private var hotkeyIDMap: [UInt32: HotkeyAction] = [:]
    
    private init() {
        setupEventHandler()
        loadShortcuts()
        registerAllHotkeys()
        
        // Re-register hotkeys when screen wakes up
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(screenDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
    }
    
    deinit {
        unregisterAllHotkeys()
        if let handler = eventHandler {
            RemoveEventHandler(handler)
        }
    }
    
    @objc private func screenDidWake() {
        // Re-register hotkeys after screen wake
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.registerAllHotkeys()
        }
    }
    
    // MARK: - Carbon Event Handler Setup
    
    private func setupEventHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotkeyCallback,
            1,
            &eventType,
            nil,
            &eventHandler
        )
        
        if status != noErr {
            NSLog("Failed to install hotkey event handler: \(status)")
        }
    }
    
    // MARK: - Hotkey Registration
    
    private func registerHotkey(for action: HotkeyAction, shortcut: KeyboardShortcut) {
        // Unregister existing if any
        unregisterHotkey(for: action)
        
        let hotkeyID = EventHotKeyID(signature: OSType(0x4D444B00), id: nextHotkeyID) // "MDK\0"
        hotkeyIDMap[nextHotkeyID] = action
        nextHotkeyID += 1
        
        var hotkeyRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotkeyID,
            GetApplicationEventTarget(),
            0,
            &hotkeyRef
        )
        
        if status == noErr, let ref = hotkeyRef {
            hotkeyRefs[action] = ref
            NSLog("Registered hotkey for \(action.displayName): \(shortcut.displayString)")
        } else {
            NSLog("Failed to register hotkey for \(action.displayName): \(status)")
        }
    }
    
    private func unregisterHotkey(for action: HotkeyAction) {
        if let ref = hotkeyRefs[action] {
            UnregisterEventHotKey(ref)
            hotkeyRefs.removeValue(forKey: action)
        }
    }
    
    private func registerAllHotkeys() {
        for (action, shortcut) in shortcuts {
            registerHotkey(for: action, shortcut: shortcut)
        }
    }
    
    private func unregisterAllHotkeys() {
        for action in hotkeyRefs.keys {
            unregisterHotkey(for: action)
        }
    }
    
    // MARK: - Persistence
    
    private func loadShortcuts() {
        if let data = UserDefaults.standard.data(forKey: "hotkeyShortcuts"),
           let decoded = try? JSONDecoder().decode([String: KeyboardShortcut].self, from: data) {
            shortcuts = Dictionary(uniqueKeysWithValues: decoded.compactMap { key, value in
                guard let action = HotkeyAction(rawValue: key) else { return nil }
                return (action, value)
            })
        }
        
        // Apply defaults for missing shortcuts
        for action in HotkeyAction.allCases {
            if shortcuts[action] == nil, let defaultShortcut = action.defaultShortcut {
                shortcuts[action] = defaultShortcut
            }
        }
    }
    
    private func saveShortcuts() {
        let encoded = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(encoded) {
            UserDefaults.standard.set(data, forKey: "hotkeyShortcuts")
        }
    }
    
    // MARK: - Shortcut Management
    
    func setShortcut(_ shortcut: KeyboardShortcut?, for action: HotkeyAction) {
        if let shortcut = shortcut {
            shortcuts[action] = shortcut
            registerHotkey(for: action, shortcut: shortcut)
        } else {
            shortcuts.removeValue(forKey: action)
            unregisterHotkey(for: action)
        }
        saveShortcuts()
    }
    
    func getShortcut(for action: HotkeyAction) -> KeyboardShortcut? {
        return shortcuts[action]
    }
    
    func clearShortcut(for action: HotkeyAction) {
        shortcuts.removeValue(forKey: action)
        unregisterHotkey(for: action)
        saveShortcuts()
    }
    
    // MARK: - Hotkey Handling
    
    func handleHotkey(id: UInt32) {
        guard let action = hotkeyIDMap[id] else { return }
        NSLog("Hotkey triggered: \(action.displayName)")
        executeAction(action)
    }
    
    // MARK: - Action Execution
    
    func executeAction(_ action: HotkeyAction) {
        DispatchQueue.main.async {
            switch action {
            case .lockScreen:
                self.lockScreen()
            case .showDesktop:
                self.showDesktop()
            case .showStartMenu:
                self.toggleStartMenu()
            case .sleepDisplay:
                self.sleepDisplay()
            }
        }
    }
    
    private func lockScreen() {
        // Use Cmd+Ctrl+Q to lock
        let script = NSAppleScript(source: """
            tell application "System Events" to keystroke "q" using {command down, control down}
        """)
        script?.executeAndReturnError(nil)
    }
    
    private func showDesktop() {
        // Hide all applications at once using AppleScript (fastest method)
        let script = NSAppleScript(source: """
            tell application "System Events"
                set visible of every process whose visible is true to false
            end tell
        """)
        script?.executeAndReturnError(nil)
        
        // Activate Finder to show desktop
        if let finder = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.apple.finder" }) {
            finder.activate(options: [])
        }
    }
    
    private func toggleStartMenu() {
        StartMenuController.shared.toggle(near: NSScreen.main ?? NSScreen.screens[0], taskbarHeight: Win11.barHeight)
    }
    
    private func sleepDisplay() {
        let task = Process()
        task.launchPath = "/usr/bin/pmset"
        task.arguments = ["displaysleepnow"]
        try? task.run()
    }
}
