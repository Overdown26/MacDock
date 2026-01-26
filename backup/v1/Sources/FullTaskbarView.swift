import SwiftUI
import AppKit
import UniformTypeIdentifiers

// Taskbar'da gösterilecek öğe (Grouped: 1 app, Separate: 1 window)
struct TaskbarItem: Identifiable, Equatable {
    let id: String
    let app: RunningApp
    let window: AppWindow? // nil = grouped mode (tüm pencereler)
    
    var displayName: String {
        if let window = window {
            return window.title
        }
        return app.name
    }
    
    var icon: NSImage? {
        return app.icon
    }
    
    var isActive: Bool {
        return app.isActive
    }
    
    static func == (lhs: TaskbarItem, rhs: TaskbarItem) -> Bool {
        return lhs.id == rhs.id && lhs.app == rhs.app && lhs.window == rhs.window
    }
}

struct FullTaskbarView: View {
    @ObservedObject var monitor: WorkspaceMonitor
    @ObservedObject var trayManager: SystemTrayManager
    @ObservedObject var settings = SettingsManager.shared
    let targetScreen: NSScreen
    
    @State private var dockApps: [DockApp] = []
    @State private var currentTime = ""
    @State private var currentDate = ""
    @State private var startMenuWindow: StartMenuWindow?
    @State private var timer: Timer?
    @State private var appOrder: [String] = [] // For drag & drop ordering
    @State private var draggingApp: RunningApp? // Currently dragging app
    
    // Taskbar'da gösterilecek öğeleri oluştur
    var taskbarItems: [TaskbarItem] {
        var items: [TaskbarItem] = []
        
        // Filtered apps
        var apps: [RunningApp] = []
        for app in monitor.runningApps {
            let isPinnedToTray = trayManager.trayApps.contains(where: { $0.id == app.id })
            
            if isPinnedToTray {
                // Tray'e pinli: Sadece visible ise taskbar'da göster
                if let nsApp = app.nsApp, !nsApp.isHidden && hasVisibleWindows(nsApp) {
                    apps.append(app)
                }
            } else {
                // Tray'e pinli değil: Her zaman göster
                apps.append(app)
            }
        }
        
        // Sort by appOrder if available
        if !appOrder.isEmpty {
            apps.sort { app1, app2 in
                let index1 = appOrder.firstIndex(of: app1.id) ?? Int.max
                let index2 = appOrder.firstIndex(of: app2.id) ?? Int.max
                return index1 < index2
            }
        }
        
        // Create taskbar items based on groupWindows setting
        if settings.groupWindows {
            // GROUPED MODE: One item per app
            for app in apps {
                items.append(TaskbarItem(id: app.id, app: app, window: nil))
            }
        } else {
            // SEPARATE MODE: One item per window
            for app in apps {
                if app.windows.isEmpty {
                    // No windows, show app anyway
                    items.append(TaskbarItem(id: app.id, app: app, window: nil))
                } else {
                    // Show each window separately
                    for window in app.windows {
                        items.append(TaskbarItem(id: window.id, app: app, window: window))
                    }
                }
            }
        }
        
        return items
    }
    
    // Compatibility: Keep this for drag & drop
    var filteredRunningApps: [RunningApp] {
        var apps: [RunningApp] = []
        for app in monitor.runningApps {
            let isPinnedToTray = trayManager.trayApps.contains(where: { $0.id == app.id })
            
            if isPinnedToTray {
                if let nsApp = app.nsApp, !nsApp.isHidden && hasVisibleWindows(nsApp) {
                    apps.append(app)
                }
            } else {
                apps.append(app)
            }
        }
        
        if !appOrder.isEmpty {
            apps.sort { app1, app2 in
                let index1 = appOrder.firstIndex(of: app1.id) ?? Int.max
                let index2 = appOrder.firstIndex(of: app2.id) ?? Int.max
                return index1 < index2
            }
        }
        
        return apps
    }
    
    // Check if app has any visible (non-minimized) windows
    private func hasVisibleWindows(_ nsApp: NSRunningApplication) -> Bool {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement] else {
            return false
        }
        
        for window in windows {
            var minimized: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success,
               let isMinimized = minimized as? Bool, !isMinimized {
                return true // At least one visible window
            }
        }
        return false // All windows minimized or none
    }
    
    var body: some View {
        ZStack {
            // Invisible overlay to catch clicks when menu is open
            if startMenuWindow != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        closeStartMenu()
                    }
            }
            
            HStack(spacing: 0) {
                // Start Menu Button
                ZStack {
                    // Background
                    Rectangle()
                        .fill(startMenuWindow != nil ? Color.white.opacity(0.15) : Color.clear)
                        .frame(width: 48, height: 48)
                    
                    // Icon
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                }
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
                .onTapGesture {
                    toggleStartMenu()
                }
            
            // Running Applications Area with Dynamic Width
            GeometryReader { geometry in
                let count = CGFloat(taskbarItems.count)
                let spacing: CGFloat = 2
                let totalSpacing = max(0, count - 1) * spacing
                let availableWidth = geometry.size.width
                
                // Standart genişlik 160px, ama sığmazsa küçülsün
                let standardWidth: CGFloat = 160
                let calculatedWidth = count > 0 ? (availableWidth - totalSpacing) / count : standardWidth
                let itemWidth = min(standardWidth, max(0, calculatedWidth))
                
                HStack(spacing: spacing) {
                    if settings.iconAlignment == .center {
                        Spacer(minLength: 0)
                    }
                    
                    ForEach(taskbarItems) { item in
                        TaskbarItemView(
                            item: item,
                            trayManager: trayManager,
                            monitor: monitor,
                            settings: settings,
                            draggingApp: $draggingApp,
                            itemWidth: itemWidth,
                            onDrop: { draggedApp, targetItem in
                                handleDrop(draggedApp: draggedApp, targetApp: targetItem.app)
                            }
                        )
                    }
                    
                    if settings.iconAlignment == .left || settings.iconAlignment == .center {
                        Spacer(minLength: 0)
                    }
                }
                .frame(width: geometry.size.width, height: 48)
            }
            // GeometryReader greedy olduğu için dışarıdaki Spacer'lara gerek yok
            
            // System Tray Area
            HStack(spacing: 8) {
                // Tray Icons
                ForEach(trayManager.trayApps.filter({ $0.isRunning })) { trayApp in
                    if let icon = trayApp.icon {
                        Button(action: {
                            activateTrayApp(trayApp)
                        }) {
                            Image(nsImage: icon)
                                .resizable()
                                .frame(width: 18, height: 18)
                                .padding(6)
                        }
                        .buttonStyle(.plain)
                        .help(trayApp.name)
                    }
                }
                
                if !trayManager.trayApps.filter({ $0.isRunning }).isEmpty {
                    Divider()
                        .frame(height: 20)
                        .background(Color.white.opacity(0.2))
                }
                
                // Clock (optional)
                if settings.showClock {
                    VStack(spacing: 1) {
                        Text(currentTime)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white)
                        Text(currentDate)
                            .font(.system(size: 9))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .frame(width: 60)
                    .padding(.horizontal, 6)
                }
                
                // Trash
                Button(action: {
                    openTrash()
                }) {
                    Image(systemName: "trash")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 48)
                }
                .buttonStyle(.plain)
                .help("Trash")
                
                // Show Desktop
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 6, height: 48)
                    .overlay(
                        Rectangle()
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                    )
                    .onTapGesture {
                        showDesktop()
                    }
                    .help("Show Desktop")
                }
            }
            .frame(height: 48)
        }
        .frame(height: 48)
        .background(
            settings.backgroundColor
                .opacity(settings.backgroundOpacity)
                .background(.ultraThinMaterial)
        )
        .contextMenu {
            Button(action: {
                toggleMacOSDock()
            }) {
                HStack {
                    Text("Show macOS Dock")
                    if !DockManager.shared.getDockInfo().isAutoHidden {
                        Image(systemName: "checkmark")
                    }
                }
            }
            
            Divider()
            
            Button("MacDock Ayarları...") {
                openSettings()
            }
            
            Divider()
            
            Button("Çıkış") {
                NSApplication.shared.terminate(nil)
            }
        }
        .onAppear {
            loadDockApps()
            if settings.showClock {
                startTimer()
            }
        }
        .onDisappear {
            stopTimer()
        }
        .onChange(of: settings.showClock) { showClock in
            if showClock {
                startTimer()
            } else {
                stopTimer()
            }
        }
    }
    
    private func toggleStartMenu() {
        if let window = startMenuWindow {
            window.orderOut(nil)
            window.close()
            startMenuWindow = nil
        } else {
            let window = StartMenuWindow(dockApps: dockApps, screen: targetScreen, onClose: closeStartMenu)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            startMenuWindow = window
        }
    }
    
    private func closeStartMenu() {
        DispatchQueue.main.async {
            if let window = self.startMenuWindow {
                window.orderOut(nil)
                window.close()
            }
            self.startMenuWindow = nil
        }
    }
    
    private func loadDockApps() {
        dockApps = DockReader.getPinnedApps()
    }
    
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        currentTime = formatter.string(from: Date())
        
        formatter.dateFormat = "dd/MM/yy"
        currentDate = formatter.string(from: Date())
    }
    
    private func handleDrop(draggedApp: RunningApp?, targetApp: RunningApp) {
        guard let draggedApp = draggedApp else { return }
        guard draggedApp.id != targetApp.id else { return }
        
        // Initialize appOrder if empty
        if appOrder.isEmpty {
            appOrder = filteredRunningApps.map { $0.id }
        }
        
        guard let fromIndex = appOrder.firstIndex(of: draggedApp.id),
              let toIndex = appOrder.firstIndex(of: targetApp.id) else {
            return
        }
        
        // Move item
        appOrder.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex)
    }
    
    private func openTrash() {
        // Open Trash in Finder
        NSWorkspace.shared.open(URL(fileURLWithPath: "/Users/\(NSUserName())/.Trash"))
    }
    
    private func showDesktop() {
        // Minimize all windows of all apps
        for app in NSWorkspace.shared.runningApplications {
            if app.activationPolicy == .regular {
                minimizeAllWindows(of: app)
            }
        }
        
        // Activate MacDock itself to clear all active indicators
        NSApp.activate(ignoringOtherApps: true)
    }
    
    private func minimizeAllWindows(of app: NSRunningApplication) {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        
        var windowList: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowList)
        
        guard result == .success, let windows = windowList as? [AXUIElement] else { return }
        
        for window in windows {
            var isMinimized: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &isMinimized)
            
            if let minimized = isMinimized as? Bool, !minimized {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef)
            }
        }
    }
    
    private func activateTrayApp(_ trayApp: SystemTrayManager.TrayApp) {
        if let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == trayApp.id }) {
            // If hidden, unhide first
            if app.isHidden {
                app.unhide()
            }
            
            // Restore all minimized windows using Accessibility API
            let pid = app.processIdentifier
            let appElement = AXUIElementCreateApplication(pid)
            
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let windows = windowsRef as? [AXUIElement] {
                for window in windows {
                    var minimized: CFTypeRef?
                    if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success,
                       let isMinimized = minimized as? Bool, isMinimized {
                        // Restore the window
                        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, false as CFTypeRef)
                    }
                }
            }
            
            // Activate the app
            app.activate(options: .activateIgnoringOtherApps)
        }
    }
    
    private func startTimer() {
        stopTimer() // Clear any existing timer
        updateTime()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            self.updateTime()
        }
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    private func toggleMacOSDock() {
        _ = DockManager.shared.toggleDockVisibility()
        
        // Update taskbar position after a delay (to let Dock animate)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let appDelegate = NSApp.delegate as? AppDelegate {
                appDelegate.multiMonitorManager?.updateTaskbarPositions()
            }
        }
    }
    
    private func openSettings() {
        if let appDelegate = NSApp.delegate as? AppDelegate {
            appDelegate.openSettings()
        }
    }
}

// Draggable App Button Wrapper
struct DraggableAppButton: View {
    let app: RunningApp
    let trayManager: SystemTrayManager
    @ObservedObject var monitor: WorkspaceMonitor
    @Binding var draggingApp: RunningApp?
    let onDrop: (RunningApp) -> Void
    
    @State private var isDropTarget = false
    @State private var isHovered = false
    
    private var isDragging: Bool {
        draggingApp?.id == app.id
    }
    
    private var buttonContent: some View {
        HStack(spacing: 6) {
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            }
            Text(app.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovered ? Color.white.opacity(0.15) : (app.isActive ? Color.white.opacity(0.1) : Color.clear))
        )
        .overlay(
            VStack {
                Spacer()
                Rectangle()
                    .fill(app.isActive ? Color.blue : Color.clear)
                    .frame(height: 3)
            }
        )
        .background(isDropTarget ? Color.blue.opacity(0.3) : Color.clear)
        .opacity(isDragging ? 0.3 : 1.0)  // Sürüklenirken soluklaş
        .scaleEffect(isDragging ? 0.95 : 1.0)  // Biraz küçült
        .onHover { hovering in
            isHovered = hovering
        }
    }
    
    var body: some View {
        buttonContent
            .draggable(app.id) {
// print("🎯 DRAG BAŞLADI: \(app.name)")
                draggingApp = app
                // BOŞ preview - cursor değişir ama kopya icon görünmez
                return Text("")
            }
            .dropDestination(for: String.self) { items, location in
// print("🎯 DROP ALGILAN DI: \(items.count) items")
            if let _ = items.first, let draggedApp = draggingApp {
// print("  → From: \(draggedApp.name), To: \(app.name)")
                onDrop(draggedApp)
                draggingApp = nil
                return true
            }
            draggingApp = nil
            return false
        } isTargeted: { targeted in
            isDropTarget = targeted
            if targeted {
// print("  → Target: \(app.name)")
            }
        }
        // Geçici: Tıklamalar için sağ tık menüsünü kullanın
        .contextMenu {
            Button("Close") {
                app.nsApp?.terminate()
            }
            Button(app.nsApp?.isHidden ?? false ? "Show" : "Minimize") {
                if let nsApp = app.nsApp {
                    if nsApp.isHidden {
                        nsApp.unhide()
                    } else {
                        minimizeAllWindowsOfApp(nsApp)
                    }
                }
            }
            
            Divider()
            
            if trayManager.trayApps.contains(where: { $0.id == app.id }) {
                Button("Unpin from System Tray") {
                    if let nsApp = app.nsApp {
                        trayManager.removeFromTray(bundleIdentifier: nsApp.bundleIdentifier ?? "")
                    }
                }
            } else {
                Button("Pin to System Tray") {
                    if let nsApp = app.nsApp {
                        trayManager.addToTray(app: nsApp)
                    }
                }
            }
        }
    }
    
    private func handleClick() {
        guard let nsApp = app.nsApp else { return }
        
        if nsApp.isActive {
            minimizeAllWindowsOfApp(nsApp)
        } else {
            if hasVisibleWindows(nsApp) {
                nsApp.activate(options: .activateIgnoringOtherApps)
            } else {
                if nsApp.isHidden {
                    nsApp.unhide()
                }
                openNewWindow(for: nsApp)
                nsApp.activate(options: .activateIgnoringOtherApps)
            }
        }
    }
    
    private func hasVisibleWindows(_ nsApp: NSRunningApplication) -> Bool {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement], !windows.isEmpty else {
            return false
        }
        
        for window in windows {
            var minimized: CFTypeRef?
            if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success {
                if let isMinimized = minimized as? Bool, !isMinimized {
                    return true
                }
            }
        }
        return false
    }
    
    private func openNewWindow(for nsApp: NSRunningApplication) {
        let bundleId = nsApp.bundleIdentifier ?? ""
        
        if bundleId.contains("com.apple.finder") {
            triggerKeyCommand(for: nsApp, key: "n")
        } else if bundleId.contains("Safari") || bundleId.contains("Chrome") || bundleId.contains("Firefox") {
            triggerKeyCommand(for: nsApp, key: "n")
        } else {
            triggerKeyCommand(for: nsApp, key: "n")
        }
    }
    
    private func triggerKeyCommand(for nsApp: NSRunningApplication, key: String) {
        let script = """
        tell application "System Events"
            tell process "\(nsApp.localizedName ?? "")"
                keystroke "\(key)" using {command down}
            end tell
        end tell
        """
        
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
            
            if let error = error {
// print("⚠️ AppleScript error: \(error)")
            }
        }
    }
    
    private func maximizeAboveTaskbar(_ nsApp: NSRunningApplication) {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement],
              let window = windows.first else {
            return
        }
        
        var posRef: CFTypeRef?
        AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef)
        
        var currentPos = CGPoint.zero
        if let posRef = posRef {
            AXValueGetValue(posRef as! AXValue, .cgPoint, &currentPos)
        }
        
        var screen = NSScreen.main!
        for s in NSScreen.screens {
            if s.frame.contains(currentPos) {
                screen = s
                break
            }
        }
        
        let x = screen.frame.minX
        let y = screen.frame.minY + 40
        let width = screen.frame.width
        let height = screen.frame.height - 90
        
        NSLog("🎯 MAXIMIZE (ÇİFT TIKLA): Screen[x=%.0f y=%.0f w=%.0f h=%.0f] -> Window[x=%.0f y=%.0f w=%.0f h=%.0f]", 
              screen.frame.minX, screen.frame.minY, screen.frame.width, screen.frame.height,
              x, y, width, height)
        
        var newPos = CGPoint(x: x, y: y)
        var newSize = CGSize(width: width, height: height)
        
        if let posValue = AXValueCreate(.cgPoint, &newPos),
           let sizeValue = AXValueCreate(.cgSize, &newSize) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
            NSLog("✅ Maximize completed")
        }
    }
    
    private func minimizeAllWindowsOfApp(_ nsApp: NSRunningApplication) {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        guard result == .success, let windows = windowsRef as? [AXUIElement] else {
            return
        }
        
        for window in windows {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef)
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            monitor.updateRunningApps()
        }
    }
}

// App Button Component
struct AppButton: View {
    let app: RunningApp
    let trayManager: SystemTrayManager
    @ObservedObject var monitor: WorkspaceMonitor
    
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: 6) {
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            }
            Text(app.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovered ? Color.white.opacity(0.15) : (app.isActive ? Color.white.opacity(0.1) : Color.clear))
        )
        .overlay(
            VStack {
                Spacer()
                Rectangle()
                    .fill(app.isActive ? Color.blue : Color.clear)
                    .frame(height: 3)
            }
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2) {
            // Double-click → Maximize above taskbar
            if let nsApp = app.nsApp {
                maximizeAboveTaskbar(nsApp)
            }
        }
        .onTapGesture(count: 1) {
            // Single-click → Activate/Minimize
            handleClick()
        }
        .contextMenu {
            Button("Close") {
                app.nsApp?.terminate()
            }
            Button(app.nsApp?.isHidden ?? false ? "Show" : "Minimize") {
                if let nsApp = app.nsApp {
                    if nsApp.isHidden {
                        nsApp.unhide()
                    } else {
                        minimizeAllWindowsOfApp(nsApp)
                    }
                }
            }
            
            Divider()
            
            if trayManager.isInTray(bundleIdentifier: app.id) {
                Button("Remove from System Tray") {
                    trayManager.removeFromTray(bundleIdentifier: app.id)
                }
            } else {
                Button("Pin to System Tray") {
                    if let nsApp = app.nsApp {
                        trayManager.addToTray(app: nsApp)
                    }
                }
            }
        }
    }
    
    private func handleClick() {
        guard let nsApp = app.nsApp else { return }
        
        // Check if app has windows
        let hasWindows = checkIfHasWindows(nsApp)
        
        if nsApp.isActive && !nsApp.isHidden && hasWindows {
            // App is active and has windows → minimize all windows (not hide app)
            minimizeAllWindowsOfApp(nsApp)
        } else {
            // Activate app
            if nsApp.isHidden {
                nsApp.unhide()
            }
            nsApp.activate(options: .activateIgnoringOtherApps)
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                // Check again if it has windows after activation
                if !self.checkIfHasWindows(nsApp) {
                    // No windows → open new window via File > New
                    self.openNewWindow(for: nsApp)
                } else {
                    // Has windows → bring them to front
                    let pid = nsApp.processIdentifier
                    let appElement = AXUIElementCreateApplication(pid)
                    
                    var windowsRef: CFTypeRef?
                    let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
                    
                    if result == .success, let windows = windowsRef as? [AXUIElement] {
                        for window in windows {
                            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
                        }
                    }
                }
            }
        }
    }
    
    private func minimizeAllWindowsOfApp(_ nsApp: NSRunningApplication) {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        guard result == .success, let windows = windowsRef as? [AXUIElement] else { return }
        
        // Minimize all windows
        for window in windows {
            var isMinimizedRef: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &isMinimizedRef)
            
            if let isMinimized = isMinimizedRef as? Bool, !isMinimized {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef)
            }
        }
        
        // Clear active indicator - activate MacDock momentarily
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSApp.activate(ignoringOtherApps: true)
            
            // Force WorkspaceMonitor to update
            self.monitor.updateRunningApps()
        }
    }
    
    private func checkIfHasWindows(_ nsApp: NSRunningApplication) -> Bool {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef)
        
        if result == .success, let windows = windowsRef as? [AXUIElement] {
            // Filter out special windows (like preference panes, dialogs without title)
            var visibleWindows: [AXUIElement] = []
            
            for window in windows {
                var roleRef: CFTypeRef?
                AXUIElementCopyAttributeValue(window, kAXRoleAttribute as CFString, &roleRef)
                
                if let role = roleRef as? String, role == kAXWindowRole as String {
                    visibleWindows.append(window)
                }
            }
            
            return !visibleWindows.isEmpty
        }
        
        return false
    }
    
    private func openNewWindow(for nsApp: NSRunningApplication) {
        // Try to trigger File > New Window using AppleScript or menu bar access
        let bundleId = nsApp.bundleIdentifier ?? ""
        
        // Common key combinations for new window
        if bundleId.contains("com.apple.finder") {
            // Finder: Cmd+N opens new window
            triggerKeyCommand(for: nsApp, key: "n")
        } else if bundleId.contains("Safari") || bundleId.contains("Chrome") || bundleId.contains("Firefox") {
            // Browsers: Cmd+N
            triggerKeyCommand(for: nsApp, key: "n")
        } else {
            // Generic: Try Cmd+N
            triggerKeyCommand(for: nsApp, key: "n")
        }
    }
    
    private func triggerKeyCommand(for nsApp: NSRunningApplication, key: String) {
        // Use AppleScript to send keyboard command
        let script = """
        tell application "System Events"
            tell process "\(nsApp.localizedName ?? "")"
                keystroke "\(key)" using {command down}
            end tell
        end tell
        """
        
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
            
            if let error = error {
// print("⚠️ AppleScript error: \(error)")
            }
        }
    }
    
    private func maximizeAboveTaskbar(_ nsApp: NSRunningApplication) {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement],
              let window = windows.first else {
            return
        }
        
        // Get which screen this window is on
        var posRef: CFTypeRef?
        AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef)
        
        var currentPos = CGPoint.zero
        if let posRef = posRef {
            AXValueGetValue(posRef as! AXValue, .cgPoint, &currentPos)
        }
        
        var screen = NSScreen.main!
        for s in NSScreen.screens {
            if s.frame.contains(currentPos) {
                screen = s
                break
            }
        }
        
        // Calculate new frame - CORRECT COORDINATES
        let x = screen.frame.minX
        let y = screen.frame.minY + 40  // screen bottom + taskbar adjusted
        let width = screen.frame.width
        let height = screen.frame.height - 90  // adjusted for Y=38
        
        NSLog("🎯 MAXIMIZE (ÇİFT TIKLA): Screen[x=%.0f y=%.0f w=%.0f h=%.0f] -> Window[x=%.0f y=%.0f w=%.0f h=%.0f]", 
              screen.frame.minX, screen.frame.minY, screen.frame.width, screen.frame.height,
              x, y, width, height)
        
        var newPos = CGPoint(x: x, y: y)
        var newSize = CGSize(width: width, height: height)
        
        if let posValue = AXValueCreate(.cgPoint, &newPos),
           let sizeValue = AXValueCreate(.cgSize, &newSize) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
            NSLog("✅ Maximize completed")
        }
    }
}

// MARK: - Drop Delegate
struct DropViewDelegate: DropDelegate {
    let destinationItem: RunningApp
    let items: [RunningApp]
    @Binding var draggedItem: RunningApp?
    let onDrop: (RunningApp, RunningApp) -> Void
    
    func performDrop(info: DropInfo) -> Bool {
        draggedItem = nil
        return true
    }
    
    func dropEntered(info: DropInfo) {
        guard let draggedItem = draggedItem else { return }
        
        if draggedItem.id != destinationItem.id {
// print("📦 DROP: \(draggedItem.name) → \(destinationItem.name)")
            onDrop(draggedItem, destinationItem)
        }
    }
    
    func dropExited(info: DropInfo) {
        // Optional: visual feedback when leaving
    }
}

// MARK: - Native Drag & Drop Wrapper
struct NativeDraggableApp: NSViewRepresentable {
    let app: RunningApp
    let trayManager: SystemTrayManager
    @ObservedObject var monitor: WorkspaceMonitor
    let onDrop: (RunningApp) -> Void
    
    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        // Will be populated in updateNSView
        return container
    }
    
    func updateNSView(_ nsView: NSView, context: Context) {
        // Clear existing subviews
        nsView.subviews.forEach { $0.removeFromSuperview() }
        
        // Create native draggable view (simplified for now - just the visual)
        let content = AppButtonContent(app: app)
        let hosting = NSHostingView(rootView: content)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        nsView.addSubview(hosting)
        
        NSLayoutConstraint.activate([
            hosting.topAnchor.constraint(equalTo: nsView.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: nsView.bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: nsView.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: nsView.trailingAnchor)
        ])
        
        // Add click handling
        let click = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleClick))
        nsView.addGestureRecognizer(click)
        
        // Add right-click
        let rightClick = NSClickGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleRightClick))
        rightClick.buttonMask = 0x2 // Right mouse button
        nsView.addGestureRecognizer(rightClick)
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(app: app, monitor: monitor, trayManager: trayManager)
    }
    
    class Coordinator: NSObject {
        let app: RunningApp
        let monitor: WorkspaceMonitor
        let trayManager: SystemTrayManager
        
        init(app: RunningApp, monitor: WorkspaceMonitor, trayManager: SystemTrayManager) {
            self.app = app
            self.monitor = monitor
            self.trayManager = trayManager
        }
        
        @objc func handleClick() {
            guard let nsApp = app.nsApp else { return }
            
            if nsApp.isActive {
                // Minimize all windows
                let pid = nsApp.processIdentifier
                let appElement = AXUIElementCreateApplication(pid)
                
                var windowsRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                   let windows = windowsRef as? [AXUIElement] {
                    for window in windows {
                        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef)
                    }
                }
            } else {
                nsApp.activate(options: .activateIgnoringOtherApps)
            }
        }
        
        @objc func handleRightClick() {
// print("Right click on \(app.name)")
            // TODO: Show context menu
        }
    }
}

// MARK: - TaskbarItemView (Supports both Grouped and Separate modes)
struct TaskbarItemView: View {
    let item: TaskbarItem
    let trayManager: SystemTrayManager
    @ObservedObject var monitor: WorkspaceMonitor
    @ObservedObject var settings: SettingsManager
    @Binding var draggingApp: RunningApp?
    let itemWidth: CGFloat
    let onDrop: (RunningApp, TaskbarItem) -> Void
    
    @State private var isHovered = false
    @State private var showWindowPreview = false
    
    // Item-specific button (handles both grouped and separate mode)
    private var itemButton: some View {
        HStack(spacing: 6) {
            if let icon = item.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            }
            Text(item.displayName)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 0) // Ensure left alignment of text/icon within the fixed width
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(width: itemWidth)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.white.opacity(item.isActive ? 0.4 : 0.15), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)
        )
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHovered ? Color.white.opacity(0.1) : Color.clear)
        )
        .overlay(
            VStack {
                Spacer()
                if item.isActive {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color.blue)
                        .frame(height: 3)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 2)
                }
            }
        )
        .onTapGesture(count: 2) {
            print("========================================")
            print("🖱️ DOUBLE-TAP: \(item.displayName)")
            print("========================================")
            handleDoubleClick()
        }
        .onTapGesture(count: 1) {
            print("========================================")
            print("🖱️ SINGLE-TAP: \(item.displayName)")
            print("========================================")
            handleClick()
        }
        .contextMenu {
            // Seçenekler - Dinamik menü
            if let nsApp = item.app.nsApp {
                let menuItems = getAppMenuItems(for: nsApp)
                
                // Yeni Pencere/Belge - Sadece destekleniyorsa göster
                if menuItems.supportsNewWindow {
                    Button(menuItems.newWindowLabel) {
                        openNewWindowOrDocument(for: nsApp)
                    }
                }
                
                // Tüm Pencereleri Göster
                if !item.app.windows.isEmpty && item.app.windows.count > 1 {
                    Button("Tüm Pencereleri Göster") {
                        showAllWindows(for: nsApp)
                    }
                }
            }
            
            if let window = item.window {
                // Separate mode - window-specific actions
                Divider()
                
                Button("Bu Pencereyi Kapat") {
                    closeWindow(window)
                }
                Button(window.isMinimized ? "Geri Yükle" : "Simge Durumuna Küçült") {
                    toggleWindowMinimize(window)
                }
            } else {
                // Grouped mode - app-wide actions
                Divider()
                
                Button("Tümünü Küçült") {
                    minimizeAllWindows()
                }
                Button("Tümünü Kapat") {
                    item.app.nsApp?.terminate()
                }
            }
            
            Divider()
            
            if trayManager.isInTray(bundleIdentifier: item.app.id) {
                Button("Sistem Tepsisinden Kaldır") {
                    trayManager.removeFromTray(bundleIdentifier: item.app.id)
                }
            } else {
                Button("Sistem Tepsisine Sabitle") {
                    if let nsApp = item.app.nsApp {
                        trayManager.addToTray(app: nsApp)
                    }
                }
            }
            
            Divider()
            
            Button("Gizle") {
                item.app.nsApp?.hide()
            }
            
            Button("Çıkmaya Zorla") {
                item.app.nsApp?.forceTerminate()
            }
        }
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            // Main button - custom for item-specific behavior
            itemButton
                .opacity(draggingApp?.id == item.app.id ? 0.3 : 1.0)
                .onHover { hovering in
                    isHovered = hovering
                    // Show window preview only in grouped mode with multiple windows
                    if settings.groupWindows && item.window == nil && item.app.windows.count > 1 {
                        showWindowPreview = hovering
                    }
                }
                .onDrag {
                    self.draggingApp = item.app
                    return NSItemProvider(object: item.app.id as NSString)
                } preview: {
                    dragPreview
                }
                .onDrop(of: [UTType.text], delegate: TaskbarItemDropDelegate(
                    item: item,
                    draggedApp: $draggingApp,
                    onDrop: onDrop
                ))
            
            // Window preview overlay (only in grouped mode)
            if showWindowPreview && settings.groupWindows && item.app.windows.count > 1 {
                WindowPreviewOverlay(app: item.app, monitor: monitor)
                    .offset(y: -8) // Above the button
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showWindowPreview)
    }
    
    private var dragPreview: some View {
        HStack(spacing: 6) {
            if let icon = item.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            }
            Text(item.displayName)
                .font(.system(size: 12))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.blue.opacity(0.8))
        )
        .shadow(radius: 8)
    }
    
    // MARK: - Actions
    
    private func handleClick() {
        print("   ↳ handleClick() ÇAĞRILDI")
        print("   - Mode: \(item.window != nil ? "SEPARATE" : "GROUPED")")
        print("   - App.isActive: \(item.app.isActive)")
        NSLog("🖱️ MacDock CLICK: \(item.displayName)")
        NSLog("   - Mode: \(item.window != nil ? "SEPARATE" : "GROUPED")")
        NSLog("   - Settings.groupWindows: \(settings.groupWindows)")
        NSLog("   - App.isActive: \(item.app.isActive)")
        
        if let window = item.window {
            // Separate mode: Handle specific window
            let appElement = AXUIElementCreateApplication(item.app.nsApp?.processIdentifier ?? 0)
            
            // 1. CANLI DURUM OKUMA (Live Status Reading)
            var isMinimizedNow = false
            var minRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(window.axElement, kAXMinimizedAttribute as CFString, &minRef) == .success,
               let minVal = minRef as? Bool {
                isMinimizedNow = minVal
            }
            
            // 2. Check Focused Window LIVE
            var focusedWindowRef: CFTypeRef?
            AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedWindowRef)
            
            // 3. Check Main Window LIVE
            var isMainRef: CFTypeRef?
            var isMainNow = false
            if AXUIElementCopyAttributeValue(window.axElement, kAXMainAttribute as CFString, &isMainRef) == .success,
               let mainVal = isMainRef as? Bool {
                isMainNow = mainVal
            }
            
            // Check if this window is the target
            var isFocusedWindow = false
            if let focused = focusedWindowRef {
                if CFEqual(focused, window.axElement) {
                    isFocusedWindow = true
                } else {
                    // Fallback: Görsel Eşleştirme (Title + Position + Size)
                    isFocusedWindow = areWindowsVisuallyEqual(w1: focused as! AXUIElement, w2: window.axElement)
                }
            }
            
            let isTargetActive = (isFocusedWindow || isMainNow) && item.app.isActive
            
// print("🖱️ CLICK: \(window.title)")
// print("   Element ID: \(window.id)") // ID varsa yazdır
// print("   Minimized: \(isMinimizedNow)")
// print("   Focused: \(isFocusedWindow)")
// print("   Main: \(isMainNow)")
// print("   App Active: \(item.app.isActive)")
            
            if isMinimizedNow {
                NSLog("   👉 ACTION: RESTORE window")
// print("   👉 ACTION: RESTORE")
                // Restore this window
                AXUIElementSetAttributeValue(window.axElement, kAXMinimizedAttribute as CFString, false as CFTypeRef)
                AXUIElementPerformAction(window.axElement, kAXRaiseAction as CFString)
                AXUIElementSetAttributeValue(window.axElement, kAXMainAttribute as CFString, true as CFTypeRef)
                item.app.nsApp?.activate(options: .activateIgnoringOtherApps)
            } else if isTargetActive {
                NSLog("   👉 ACTION: MINIMIZE window")
// print("   👉 ACTION: MINIMIZE")
                // Minimize this window ONLY if it is already active
                AXUIElementSetAttributeValue(window.axElement, kAXMinimizedAttribute as CFString, true as CFTypeRef)
                
                // ÖNEMLİ: Pencere minimize olunca macOS otomatik olarak uygulamanın diğer penceresini öne getirir.
                // Bunu engellemek için odağı MacDock'a (bize) alıyoruz.
                // Böylece Excel aktiflikten düşer ve diğer penceresi öne gelmez.
                NSApp.activate(ignoringOtherApps: true)
                
            } else {
                NSLog("   👉 ACTION: ACTIVATE window")
// print("   👉 ACTION: BRING TO FRONT")
                // Bring to front (activate specific window)
                AXUIElementSetAttributeValue(window.axElement, kAXMainAttribute as CFString, true as CFTypeRef)
                AXUIElementPerformAction(window.axElement, kAXRaiseAction as CFString)
                
                // Sadece uygulama aktif değilse activate çağır
                if !item.app.isActive {
                    item.app.nsApp?.activate(options: .activateIgnoringOtherApps)
                }
            }
        } else {
            // Grouped mode: Handle entire app
            guard let nsApp = item.app.nsApp else { return }
            
// print("🖱️ CLICK (GROUPED): \(item.app.name)")
// print("   App Active: \(nsApp.isActive)")
// print("   Windows Count: \(item.app.windows.count)")
            
            // Check for windows using cached data (Fast)
            let hasWindows = !item.app.windows.isEmpty
            
            if !hasWindows {
// print("   👉 ACTION: OPEN NEW WINDOW (no windows)")
                if nsApp.isHidden { nsApp.unhide() }
                nsApp.activate(options: .activateIgnoringOtherApps)
                openNewWindow(for: nsApp)
                return
            }
            
            if nsApp.isActive {
                NSLog("   👉 ACTION: MINIMIZE ALL (\(item.app.windows.count) windows)")
// print("   👉 ACTION: MINIMIZE ALL")
                // Minimize all windows
                minimizeAllWindows()
            } else {
// print("   👉 ACTION: ACTIVATE")
                // Activate app
                nsApp.activate(options: .activateIgnoringOtherApps)
            }
        }
        
        // Update UI
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            monitor.updateRunningApps()
        }
    }
    
    private func areWindowsVisuallyEqual(w1: AXUIElement, w2: AXUIElement) -> Bool {
        // 1. Title Check
        var t1Ref: CFTypeRef?
        var t2Ref: CFTypeRef?
        AXUIElementCopyAttributeValue(w1, kAXTitleAttribute as CFString, &t1Ref)
        AXUIElementCopyAttributeValue(w2, kAXTitleAttribute as CFString, &t2Ref)
        
        let t1 = t1Ref as? String ?? ""
        let t2 = t2Ref as? String ?? ""
        
        if t1 != t2 { return false }
        
        // 2. Position Check
        var p1Ref: CFTypeRef?
        var p2Ref: CFTypeRef?
        AXUIElementCopyAttributeValue(w1, kAXPositionAttribute as CFString, &p1Ref)
        AXUIElementCopyAttributeValue(w2, kAXPositionAttribute as CFString, &p2Ref)
        
        var p1 = CGPoint.zero
        var p2 = CGPoint.zero
        
        if let v1 = p1Ref, AXValueGetType(v1 as! AXValue) == .cgPoint {
            AXValueGetValue(v1 as! AXValue, .cgPoint, &p1)
        }
        if let v2 = p2Ref, AXValueGetType(v2 as! AXValue) == .cgPoint {
            AXValueGetValue(v2 as! AXValue, .cgPoint, &p2)
        }
        
        if abs(p1.x - p2.x) > 1 || abs(p1.y - p2.y) > 1 { return false }
        
        // 3. Size Check
        var s1Ref: CFTypeRef?
        var s2Ref: CFTypeRef?
        AXUIElementCopyAttributeValue(w1, kAXSizeAttribute as CFString, &s1Ref)
        AXUIElementCopyAttributeValue(w2, kAXSizeAttribute as CFString, &s2Ref)
        
        var s1 = CGSize.zero
        var s2 = CGSize.zero
        
        if let v1 = s1Ref, AXValueGetType(v1 as! AXValue) == .cgSize {
            AXValueGetValue(v1 as! AXValue, .cgSize, &s1)
        }
        if let v2 = s2Ref, AXValueGetType(v2 as! AXValue) == .cgSize {
            AXValueGetValue(v2 as! AXValue, .cgSize, &s2)
        }
        
        return abs(s1.width - s2.width) < 1 && abs(s1.height - s2.height) < 1
    }
    
    private func handleDoubleClick() {
        // Maximize (same for both modes)
        guard let nsApp = item.app.nsApp else { return }
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement],
              let window = windows.first else {
            return
        }
        
        // Get screen
        var posRef: CFTypeRef?
        AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef)
        
        var currentPos = CGPoint.zero
        if let posRef = posRef {
            AXValueGetValue(posRef as! AXValue, .cgPoint, &currentPos)
        }
        
        var screen = NSScreen.main!
        for s in NSScreen.screens {
            if s.frame.contains(currentPos) {
                screen = s
                break
            }
        }
        
        let x = screen.frame.minX
        let y = screen.frame.minY + 40
        let width = screen.frame.width
        let height = screen.frame.height - 90
        
        var newPos = CGPoint(x: x, y: y)
        var newSize = CGSize(width: width, height: height)
        
        if let posValue = AXValueCreate(.cgPoint, &newPos),
           let sizeValue = AXValueCreate(.cgSize, &newSize) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }
    }
    
    private func closeWindow(_ window: AppWindow) {
        // Try to find close button
        var closeButtonRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(window.axElement, kAXCloseButtonAttribute as CFString, &closeButtonRef) == .success,
           let closeButton = closeButtonRef as! AXUIElement? {
            AXUIElementPerformAction(closeButton, kAXPressAction as CFString)
        }
        
        // Update UI
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            monitor.updateRunningApps()
        }
    }
    
    private func toggleWindowMinimize(_ window: AppWindow) {
        let newState = !window.isMinimized
        AXUIElementSetAttributeValue(window.axElement, kAXMinimizedAttribute as CFString, newState as CFTypeRef)
        
        if !newState {
            // If restoring, bring to front
            AXUIElementPerformAction(window.axElement, kAXRaiseAction as CFString)
            item.app.nsApp?.activate(options: .activateIgnoringOtherApps)
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            monitor.updateRunningApps()
        }
    }
    
    private func minimizeAllWindows() {
        guard let nsApp = item.app.nsApp else { return }
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
// print("🔽 MINIMIZE ALL WINDOWS: \(item.app.name)")
        
        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement] {
// print("   Found \(windows.count) windows")
            for window in windows {
                let result = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, true as CFTypeRef)
// print("   Minimize result: \(result == .success ? "✅" : "❌")")
            }
            
            // MacDock'u focus al ki başka pencere öne gelmesin
            NSApp.activate(ignoringOtherApps: true)
        } else {
// print("   ❌ Could not get windows")
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            monitor.updateRunningApps()
        }
    }
    
    private func openNewWindow(for nsApp: NSRunningApplication) {
        triggerKeyCommand(for: nsApp, key: "n")
    }
    
    private func openNewWindowOrDocument(for nsApp: NSRunningApplication) {
        // Uygulamayı aktif et
        nsApp.activate(options: .activateIgnoringOtherApps)
        
        // Cmd+N tuşunu gönder (New Window veya New Document)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            triggerKeyCommand(for: nsApp, key: "n")
        }
    }
    
    private func showAllWindows(for nsApp: NSRunningApplication) {
        // Tüm pencereleri geri yükle ve göster
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement] {
            for window in windows {
                // Minimize'ı kaldır
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, false as CFTypeRef)
                // Pencereyi öne getir
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
        }
        
        nsApp.activate(options: .activateIgnoringOtherApps)
    }
    
    private func getAppMenuItems(for nsApp: NSRunningApplication) -> (supportsNewWindow: Bool, newWindowLabel: String) {
        let bundleId = nsApp.bundleIdentifier ?? ""
        
        // Yaygın uygulamaların menü davranışları
        let documentBasedApps = [
            "com.microsoft.Excel",
            "com.microsoft.Word",
            "com.microsoft.Powerpoint",
            "com.apple.iWork.Pages",
            "com.apple.iWork.Numbers",
            "com.apple.iWork.Keynote",
            "com.apple.TextEdit",
            "com.apple.Preview"
        ]
        
        let windowBasedApps = [
            "com.google.Chrome",
            "com.apple.Safari",
            "org.mozilla.firefox",
            "com.brave.Browser",
            "com.microsoft.edgemac",
            "com.apple.finder",
            "com.apple.Terminal",
            "com.microsoft.VSCode",
            "com.sublimetext.3",
            "com.sublimetext.4"
        ]
        
        let noNewWindowApps = [
            "com.apple.Music",
            "com.apple.TV",
            "com.apple.Photos",
            "com.apple.systempreferences",
            "com.apple.ActivityMonitor",
            "com.apple.calculator"
        ]
        
        // Menüyü desteklemiyor
        if noNewWindowApps.contains(bundleId) {
            return (false, "")
        }
        
        // Yeni Belge
        if documentBasedApps.contains(bundleId) {
            return (true, "Yeni Belge")
        }
        
        // Yeni Pencere
        if windowBasedApps.contains(bundleId) {
            return (true, "Yeni Pencere")
        }
        
        // Varsayılan: Yeni Pencere (çoğu uygulama destekler)
        return (true, "Yeni Pencere")
    }
    
    private func triggerKeyCommand(for nsApp: NSRunningApplication, key: String) {
        let script = """
        tell application "System Events"
            tell process "\(nsApp.localizedName ?? "")"
                keystroke "\(key)" using {command down}
            end tell
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }
}

// MARK: - Taskbar Item Drop Delegate
struct TaskbarItemDropDelegate: DropDelegate {
    let item: TaskbarItem
    @Binding var draggedApp: RunningApp?
    let onDrop: (RunningApp, TaskbarItem) -> Void
    
    func performDrop(info: DropInfo) -> Bool {
        draggedApp = nil
        return true
    }
    
    func dropEntered(info: DropInfo) {
        guard let draggedApp = draggedApp else { return }
        
        if draggedApp.id != item.app.id {
// print("📦 DROP: \(draggedApp.name) → \(item.app.name)")
            onDrop(draggedApp, item)
        }
    }
    
    func dropExited(info: DropInfo) {
        // Optional: visual feedback when leaving
    }
}

// MARK: - Window Preview Overlay (for grouped mode)
struct WindowPreviewOverlay: View {
    let app: RunningApp
    @ObservedObject var monitor: WorkspaceMonitor
    
    var body: some View {
        VStack(spacing: 4) {
            ForEach(app.windows) { window in
                WindowThumbnail(window: window, app: app, monitor: monitor)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.9))
                .shadow(radius: 10)
        )
    }
}

// MARK: - Window Thumbnail (Individual window in preview)
struct WindowThumbnail: View {
    let window: AppWindow
    let app: RunningApp
    @ObservedObject var monitor: WorkspaceMonitor
    
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: 8) {
            // Window icon
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 32, height: 32)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(window.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text(window.isMinimized ? "Minimized" : "Open")
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
            }
            
            Spacer()
            
            // Close button
            Button(action: {
                closeWindow(window)
            }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.white.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .frame(width: 250)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHovered ? Color.blue.opacity(0.3) : Color.white.opacity(0.1))
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            activateWindow(window)
        }
    }
    
    private func activateWindow(_ window: AppWindow) {
        // Restore if minimized
        if window.isMinimized {
            AXUIElementSetAttributeValue(window.axElement, kAXMinimizedAttribute as CFString, false as CFTypeRef)
        }
        
        // Bring to front
        AXUIElementPerformAction(window.axElement, kAXRaiseAction as CFString)
        
        // Activate app
        app.nsApp?.activate(options: .activateIgnoringOtherApps)
        
        // Update running apps to reflect changes
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            monitor.updateRunningApps()
        }
    }
    
    private func closeWindow(_ window: AppWindow) {
        // Close button action
        let closeButton = window.axElement
        AXUIElementPerformAction(closeButton, kAXPressAction as CFString)
        
        // Update running apps
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            monitor.updateRunningApps()
        }
    }
}
