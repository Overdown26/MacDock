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
}

// MARK: - Running App Model

struct RunningApp: Identifiable, Equatable {
    let id: String // Bundle identifier
    let name: String
    let icon: NSImage?
    let nsApp: NSRunningApplication?
    var isActive: Bool
    var windows: [AppWindow]
    
    init(nsApp: NSRunningApplication) {
        self.id = nsApp.bundleIdentifier ?? UUID().uuidString
        self.name = nsApp.localizedName ?? "Unknown"
        self.icon = nsApp.icon
        self.nsApp = nsApp
        self.isActive = nsApp.isActive
        self.windows = []
    }
    
    static func == (lhs: RunningApp, rhs: RunningApp) -> Bool {
        return lhs.id == rhs.id && lhs.isActive == rhs.isActive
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
        return lhs.id == rhs.id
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
