import SwiftUI
import AppKit
import Combine

struct AppWindow: Identifiable, Equatable {
    let id: String
    let title: String
    let axElement: AXUIElement
    let isMinimized: Bool
    
    static func == (lhs: AppWindow, rhs: AppWindow) -> Bool {
        return lhs.id == rhs.id && lhs.title == rhs.title && lhs.isMinimized == rhs.isMinimized
    }
}

struct RunningApp: Identifiable, Equatable {
    let id: String
    let nsApp: NSRunningApplication?
    let name: String
    let icon: NSImage?
    var isActive: Bool
    var windows: [AppWindow]
    
    init(nsApp: NSRunningApplication) {
        self.id = nsApp.bundleIdentifier ?? UUID().uuidString
        self.nsApp = nsApp
        self.name = nsApp.localizedName ?? "Unknown"
        self.icon = nsApp.icon
        self.isActive = nsApp.isActive
        self.windows = RunningApp.fetchWindows(for: nsApp)
    }
    
    static func == (lhs: RunningApp, rhs: RunningApp) -> Bool {
        return lhs.id == rhs.id && lhs.isActive == rhs.isActive && lhs.windows == rhs.windows
    }
    
    static func fetchWindows(for nsApp: NSRunningApplication) -> [AppWindow] {
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let axWindows = windowsRef as? [AXUIElement] else {
            return []
        }
        
        var windows: [AppWindow] = []
        for (index, axWindow) in axWindows.enumerated() {
            var titleRef: CFTypeRef?
            let title: String
            if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success,
               let windowTitle = titleRef as? String {
                title = windowTitle.isEmpty ? "Untitled" : windowTitle
            } else {
                title = "Window \(index + 1)"
            }
            
            var minimizedRef: CFTypeRef?
            var isMinimized = false
            if AXUIElementCopyAttributeValue(axWindow, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
               let minimized = minimizedRef as? Bool {
                isMinimized = minimized
            }
            
            let windowId = "\(nsApp.bundleIdentifier ?? "unknown")_\(index)"
            windows.append(AppWindow(id: windowId, title: title, axElement: axWindow, isMinimized: isMinimized))
        }
        
        return windows
    }
}

class WorkspaceMonitor: ObservableObject {
    @Published var runningApps: [RunningApp] = []
    
    private var observers: [NSObjectProtocol] = []
    private var knownWindows: [String: [AppWindow]] = [:] // AppBundleID -> Ordered Windows
    var trayManager: SystemTrayManager?
    
    init() {
        setupObservers()
        updateRunningApps()
    }
    
    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }
    
    func setTrayManager(_ manager: SystemTrayManager) {
        self.trayManager = manager
    }
    
    private func setupObservers() {
        let workspace = NSWorkspace.shared
        let notificationCenter = workspace.notificationCenter
        
        // App events
        let notifications: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        
        for name in notifications {
            observers.append(
                notificationCenter.addObserver(
                    forName: name,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.updateRunningApps()
                }
            )
        }
    }
    
    func updateRunningApps() {
        let workspace = NSWorkspace.shared
        let apps = workspace.runningApplications.filter { app in
            app.activationPolicy == .regular
        }
        
        var newRunningApps: [RunningApp] = []
        
        for app in apps {
            let windows = fetchWindowsPreservingOrder(for: app)
            var runningApp = RunningApp(nsApp: app)
            runningApp.windows = windows // Override static fetch
            newRunningApps.append(runningApp)
        }
        
        self.runningApps = newRunningApps.sorted { $0.name < $1.name }
        
        // Update tray manager
        trayManager?.updateRunningStatus(runningApps: apps)
    }
    
    private func fetchWindowsPreservingOrder(for nsApp: NSRunningApplication) -> [AppWindow] {
        guard let bundleId = nsApp.bundleIdentifier else { return [] }
        
        let pid = nsApp.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)
        
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let axWindows = windowsRef as? [AXUIElement] else {
            knownWindows[bundleId] = []
            return []
        }
        
        print("📊 \(nsApp.localizedName ?? "App"): Found \(axWindows.count) total windows")
        
        // Mevcut pencereleri "geçici" AppWindow objelerine dönüştür (ID olmadan)
        var currentWindows: [AppWindow] = []
        var filteredCount = 0
        
        for axWindow in axWindows {
            // FİLTRE: Bildirim/Alert pencerelerini atla
            if !isValidWindow(axWindow) {
                filteredCount += 1
                continue
            }
            
            var titleRef: CFTypeRef?
            var title = "Window"
            if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success,
               let t = titleRef as? String {
                title = t.isEmpty ? "Untitled" : t
            }
            
            var minimizedRef: CFTypeRef?
            var isMinimized = false
            if AXUIElementCopyAttributeValue(axWindow, kAXMinimizedAttribute as CFString, &minimizedRef) == .success,
               let m = minimizedRef as? Bool {
                isMinimized = m
            }
            
            // Temporary ID, will be resolved later
            currentWindows.append(AppWindow(id: UUID().uuidString, title: title, axElement: axWindow, isMinimized: isMinimized))
        }
        
        print("   ✅ Kept \(currentWindows.count) valid windows (filtered \(filteredCount))")
        
        // SIRA KORUMA MANTIĞI
        var finalWindows: [AppWindow] = []
        let oldWindows = knownWindows[bundleId] ?? []
        
        // 1. Eski pencereleri kontrol et: Hala varlar mı?
        for oldWindow in oldWindows {
            // Eşleşme kontrolü: AXUIElement (CFEqual) veya Title eşleşmesi
            if let index = currentWindows.firstIndex(where: {
                CFEqual($0.axElement, oldWindow.axElement) || ($0.title == oldWindow.title && oldWindow.title != "Untitled")
            }) {
                // Eşleşen güncel pencereyi al (durumu güncellenmiş olabilir: minimized vs.)
                let matchedWindow = currentWindows[index]
                
                // ID'yi koru!
                let preservedWindow = AppWindow(
                    id: oldWindow.id,
                    title: matchedWindow.title,
                    axElement: matchedWindow.axElement,
                    isMinimized: matchedWindow.isMinimized
                )
                finalWindows.append(preservedWindow)
                
                // Listeden çıkar ki tekrar eklemeyelim
                currentWindows.remove(at: index)
            }
        }
        
        // 2. Kalan (yeni) pencereleri sona ekle
        for newWindow in currentWindows {
            // Yeni ID ver
            let uniqueId = "\(bundleId)_\(UUID().uuidString)"
            let finalNewWindow = AppWindow(
                id: uniqueId,
                title: newWindow.title,
                axElement: newWindow.axElement,
                isMinimized: newWindow.isMinimized
            )
            finalWindows.append(finalNewWindow)
        }
        
        // Cache'i güncelle
        knownWindows[bundleId] = finalWindows
        return finalWindows
    }
    
    // MARK: - Window Filtering
    
    private func isValidWindow(_ axWindow: AXUIElement) -> Bool {
        // Debug: Get window title
        var titleRef: CFTypeRef?
        var debugTitle = "Unknown"
        if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef) == .success,
           let title = titleRef as? String {
            debugTitle = title.isEmpty ? "(empty)" : title
        }
        
        // 1. Pencere boyutu kontrolü (EN ÖNEMLİ - çok küçük pencereler bildirim)
        var sizeRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
           let sizeValue = sizeRef {
            var size = CGSize.zero
            if AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) {
                // 200x200 pikselden küçük pencereler kesinlikle bildirim
                if size.width < 200 || size.height < 200 {
                    print("   ❌ Filtered '\(debugTitle)': too small (\(Int(size.width))x\(Int(size.height)))")
                    return false
                }
                
                // Çok küçük pencereler (400x300'den küçük) ve başlığı yoksa bildirim
                if size.width < 400 && size.height < 300 {
                    if debugTitle == "(empty)" {
                        print("   ❌ Filtered: small and no title (\(Int(size.width))x\(Int(size.height)))")
                        return false
                    }
                }
            }
        }
        
        // 2. Subrole kontrolü (Alert, Dialog, Sheet gibi özel pencereler)
        var subroleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(axWindow, kAXSubroleAttribute as CFString, &subroleRef) == .success,
           let subrole = subroleRef as? String {
            // Bildirim/Alert pencerelerini filtrele
            let excludedSubroles = [
                kAXFloatingWindowSubrole as String,
                kAXDialogSubrole as String,
                "AXSystemDialog",
                "AXSystemFloatingWindow",
                "AXUnknown" // Bilinmeyen subrole'lar genelde bildirim
            ]
            
            if excludedSubroles.contains(subrole) {
                return false
            }
        }
        
        // 3. Başlık kontrolü - bildirim anahtar kelimeleri
        var titleRef2: CFTypeRef?
        if AXUIElementCopyAttributeValue(axWindow, kAXTitleAttribute as CFString, &titleRef2) == .success,
           let title = titleRef2 as? String, !title.isEmpty {
            let lowercaseTitle = title.lowercased()
            
            // Yaygın bildirim başlıkları (daha geniş liste)
            let notificationKeywords = [
                "reminder", "notification", "alert", 
                "anımsatıcı", "bildirim", "uyarı",
                "hatırlatma", "reminder popup"
            ]
            
            for keyword in notificationKeywords {
                if lowercaseTitle.contains(keyword) {
                    print("   ❌ Filtered '\(title)': contains '\(keyword)'")
                    return false
                }
            }
            
            // Outlook özel: "1 Anımsatıcı", "2 Anımsatıcı" gibi
            if lowercaseTitle.contains("anımsatıcı") && title.count < 50 {
                print("   ❌ Filtered '\(title)': Outlook reminder format")
                return false
            }
        }
        
        return true
    }
}
