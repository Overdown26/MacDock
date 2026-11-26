import Foundation
import AppKit

// MARK: - Window Model

struct AppWindow: Identifiable, Equatable {
    let id: String
    let title: String
    let axElement: AXUIElement
    let isMinimized: Bool
    let size: CGSize
    let position: CGPoint
    
    init(id: String, title: String, axElement: AXUIElement, isMinimized: Bool = false, size: CGSize = .zero, position: CGPoint = .zero) {
        self.id = id
        self.title = title
        self.axElement = axElement
        self.isMinimized = isMinimized
        self.size = size
        self.position = position
    }
    
    static func == (lhs: AppWindow, rhs: AppWindow) -> Bool {
        return lhs.id == rhs.id
    }
    
    /// Same identity and same visible state
    func looksLike(_ other: AppWindow) -> Bool {
        return id == other.id && title == other.title && isMinimized == other.isMinimized
            && size == other.size && position == other.position
    }
}

// MARK: - Running App Model

struct RunningApp: Identifiable, Equatable {
    let id: String // Bundle identifier
    let name: String
    /// Read when drawn, on the main thread: apps are scanned in the background
    var icon: NSImage? { nsApp?.icon }
    let nsApp: NSRunningApplication?
    var isActive: Bool
    var windows: [AppWindow]
    /// Window receiving input, when this app is the active one
    var focusedWindow: CGWindowID = 0
    let isHidden: Bool
    
    init(nsApp: NSRunningApplication) {
        self.id = nsApp.bundleIdentifier ?? UUID().uuidString
        self.name = nsApp.localizedName ?? "Unknown"
        self.nsApp = nsApp
        self.isActive = nsApp.isActive
        self.isHidden = nsApp.isHidden
        self.windows = []
    }
    
    static func == (lhs: RunningApp, rhs: RunningApp) -> Bool {
        return lhs.id == rhs.id && lhs.isActive == rhs.isActive && lhs.isHidden == rhs.isHidden
            && lhs.focusedWindow == rhs.focusedWindow
            && lhs.windows.count == rhs.windows.count
            && zip(lhs.windows, rhs.windows).allSatisfy { $0.looksLike($1) }
    }
}

// MARK: - Taskbar Item Model

struct TaskbarItem: Identifiable, Equatable {
    let id: String
    let app: RunningApp
    let window: AppWindow?
    
    var displayName: String {
        if let window = window {
            return window.title.isEmpty ? app.name : window.title
        }
        return app.name
    }
    
    var icon: NSImage? {
        return app.icon
    }
    
    var isActive: Bool {
        return app.isActive
    }
    
    var isMinimized: Bool {
        return window?.isMinimized ?? false
    }
    
    static func == (lhs: TaskbarItem, rhs: TaskbarItem) -> Bool {
        return lhs.id == rhs.id && lhs.app == rhs.app
    }
}

// MARK: - Dock App Model (for pinned apps)

struct DockApp: Identifiable, Equatable {
    let id: String
    let name: String
    let path: String
    let icon: NSImage?
    var isRunning: Bool
    
    static func == (lhs: DockApp, rhs: DockApp) -> Bool {
        return lhs.id == rhs.id
    }
}
