import SwiftUI
import AppKit

/// Manages user preferences
class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    
    // MARK: - Appearance
    
    @Published var iconAlignment: IconAlignment {
        didSet { UserDefaults.standard.set(iconAlignment.rawValue, forKey: "iconAlignment") }
    }
    
    @Published var backgroundColor: Color {
        didSet {
            if let data = try? NSKeyedArchiver.archivedData(withRootObject: NSColor(backgroundColor), requiringSecureCoding: false) {
                UserDefaults.standard.set(data, forKey: "backgroundColor")
            }
        }
    }
    
    @Published var backgroundOpacity: Double {
        didSet { UserDefaults.standard.set(backgroundOpacity, forKey: "backgroundOpacity") }
    }
    
    @Published var showClock: Bool {
        didSet { UserDefaults.standard.set(showClock, forKey: "showClock") }
    }
    
    @Published var taskbarItemWidth: Double {
        didSet { UserDefaults.standard.set(taskbarItemWidth, forKey: "taskbarItemWidth") }
    }
    
    @Published var taskbarItemMinWidth: Double {
        didSet { UserDefaults.standard.set(taskbarItemMinWidth, forKey: "taskbarItemMinWidth") }
    }
    
    // MARK: - Behavior
    
    @Published var groupWindows: Bool {
        didSet { UserDefaults.standard.set(groupWindows, forKey: "groupWindows") }
    }
    
    @Published var clickBehavior: ClickBehavior {
        didSet { UserDefaults.standard.set(clickBehavior.rawValue, forKey: "clickBehavior") }
    }
    
    @Published var showThumbnails: Bool {
        didSet { UserDefaults.standard.set(showThumbnails, forKey: "showThumbnails") }
    }
    
    @Published var autoResizeWindows: Bool {
        didSet { UserDefaults.standard.set(autoResizeWindows, forKey: "autoResizeWindows") }
    }
    
    @Published var middleClickCloses: Bool {
        didSet { UserDefaults.standard.set(middleClickCloses, forKey: "middleClickCloses") }
    }
    
    @Published var showAppBadges: Bool {
        didSet { UserDefaults.standard.set(showAppBadges, forKey: "showAppBadges") }
    }
    
    @Published var hideDockWhileRunning: Bool {
        didSet { UserDefaults.standard.set(hideDockWhileRunning, forKey: "hideDockWhileRunning") }
    }
    
    @Published var launchAtLogin: Bool {
        didSet { UserDefaults.standard.set(launchAtLogin, forKey: "launchAtLogin") }
    }
    
    @Published var showWindowsOnCurrentMonitorOnly: Bool {
        didSet { UserDefaults.standard.set(showWindowsOnCurrentMonitorOnly, forKey: "showWindowsOnCurrentMonitorOnly") }
    }
    
    // MARK: - Enums
    
    enum IconAlignment: String, CaseIterable {
        case left = "left"
        case center = "center"
        
        var displayName: String {
            switch self {
            case .left: return "Sol"
            case .center: return "Orta"
            }
        }
    }
    
    enum ClickBehavior: String, CaseIterable {
        case minimize = "minimize"
        case hide = "hide"
        
        var displayName: String {
            switch self {
            case .minimize: return "Pencereyi Küçült"
            case .hide: return "Uygulamayı Gizle"
            }
        }
    }
    
    // MARK: - Init
    
    private init() {
        // Load icon alignment
        if let str = UserDefaults.standard.string(forKey: "iconAlignment"),
           let alignment = IconAlignment(rawValue: str) {
            self.iconAlignment = alignment
        } else {
            self.iconAlignment = .center
        }
        
        // Load background color
        if let data = UserDefaults.standard.data(forKey: "backgroundColor"),
           let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            self.backgroundColor = Color(nsColor)
        } else {
            self.backgroundColor = Color.black
        }
        
        // Load opacity
        if UserDefaults.standard.object(forKey: "backgroundOpacity") != nil {
            self.backgroundOpacity = UserDefaults.standard.double(forKey: "backgroundOpacity")
        } else {
            self.backgroundOpacity = 0.4
        }
        
        // Load clock preference
        self.showClock = UserDefaults.standard.object(forKey: "showClock") != nil 
            ? UserDefaults.standard.bool(forKey: "showClock") 
            : false
        
        // Load taskbar item width settings
        self.taskbarItemWidth = UserDefaults.standard.object(forKey: "taskbarItemWidth") != nil
            ? UserDefaults.standard.double(forKey: "taskbarItemWidth")
            : 160.0  // Default standard width
        
        self.taskbarItemMinWidth = UserDefaults.standard.object(forKey: "taskbarItemMinWidth") != nil
            ? UserDefaults.standard.double(forKey: "taskbarItemMinWidth")
            : 48.0   // Default minimum width (icon only)
        
        // Load grouping preference
        self.groupWindows = UserDefaults.standard.object(forKey: "groupWindows") != nil
            ? UserDefaults.standard.bool(forKey: "groupWindows")
            : true
        
        // Load click behavior
        if let str = UserDefaults.standard.string(forKey: "clickBehavior"),
           let behavior = ClickBehavior(rawValue: str) {
            self.clickBehavior = behavior
        } else {
            self.clickBehavior = .minimize
        }
        
        // Load feature toggles
        self.showThumbnails = UserDefaults.standard.object(forKey: "showThumbnails") != nil
            ? UserDefaults.standard.bool(forKey: "showThumbnails")
            : true
        
        self.autoResizeWindows = UserDefaults.standard.object(forKey: "autoResizeWindows") != nil
            ? UserDefaults.standard.bool(forKey: "autoResizeWindows")
            : true
        
        self.middleClickCloses = UserDefaults.standard.object(forKey: "middleClickCloses") != nil
            ? UserDefaults.standard.bool(forKey: "middleClickCloses")
            : true
        
        self.showAppBadges = UserDefaults.standard.object(forKey: "showAppBadges") != nil
            ? UserDefaults.standard.bool(forKey: "showAppBadges")
            : true
        
        self.hideDockWhileRunning = UserDefaults.standard.object(forKey: "hideDockWhileRunning") != nil
            ? UserDefaults.standard.bool(forKey: "hideDockWhileRunning")
            : true
        
        self.launchAtLogin = UserDefaults.standard.object(forKey: "launchAtLogin") != nil
            ? UserDefaults.standard.bool(forKey: "launchAtLogin")
            : false
        
        self.showWindowsOnCurrentMonitorOnly = UserDefaults.standard.object(forKey: "showWindowsOnCurrentMonitorOnly") != nil
            ? UserDefaults.standard.bool(forKey: "showWindowsOnCurrentMonitorOnly")
            : true // Default: each taskbar shows only its monitor's windows
    }
    
    // MARK: - Reset
    
    func resetToDefaults() {
        iconAlignment = .center
        backgroundColor = .black
        backgroundOpacity = 0.4
        showClock = false
        taskbarItemWidth = 160.0
        taskbarItemMinWidth = 48.0
        groupWindows = true
        clickBehavior = .minimize
        showThumbnails = true
        autoResizeWindows = true
        middleClickCloses = true
        showAppBadges = true
        hideDockWhileRunning = true
        launchAtLogin = false
        showWindowsOnCurrentMonitorOnly = true
    }
}
