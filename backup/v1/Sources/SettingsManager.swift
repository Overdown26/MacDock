import SwiftUI
import AppKit

class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    
    @Published var iconAlignment: IconAlignment {
        didSet {
            UserDefaults.standard.set(iconAlignment.rawValue, forKey: "iconAlignment")
        }
    }
    
    @Published var backgroundColor: Color {
        didSet {
            if let colorData = try? NSKeyedArchiver.archivedData(withRootObject: NSColor(backgroundColor), requiringSecureCoding: false) {
                UserDefaults.standard.set(colorData, forKey: "backgroundColor")
            }
        }
    }
    
    @Published var backgroundOpacity: Double {
        didSet {
            UserDefaults.standard.set(backgroundOpacity, forKey: "backgroundOpacity")
        }
    }
    
    @Published var showClock: Bool {
        didSet {
            UserDefaults.standard.set(showClock, forKey: "showClock")
        }
    }
    
    @Published var groupWindows: Bool {
        didSet {
            UserDefaults.standard.set(groupWindows, forKey: "groupWindows")
        }
    }
    
    enum IconAlignment: String, CaseIterable {
        case left = "left"
        case center = "center"
        
        var displayName: String {
            switch self {
            case .left: return "Sola Hizalı"
            case .center: return "Ortaya Hizalı"
            }
        }
    }
    
    private init() {
        // Load icon alignment
        if let alignmentString = UserDefaults.standard.string(forKey: "iconAlignment"),
           let alignment = IconAlignment(rawValue: alignmentString) {
            self.iconAlignment = alignment
        } else {
            self.iconAlignment = .center
        }
        
        // Load background color
        if let colorData = UserDefaults.standard.data(forKey: "backgroundColor"),
           let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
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
        if UserDefaults.standard.object(forKey: "showClock") != nil {
            self.showClock = UserDefaults.standard.bool(forKey: "showClock")
        } else {
            self.showClock = false // Default: hidden (macOS already has clock)
        }
        
        // Load window grouping preference
        if UserDefaults.standard.object(forKey: "groupWindows") != nil {
            self.groupWindows = UserDefaults.standard.bool(forKey: "groupWindows")
        } else {
            self.groupWindows = true // Default: grouped (like Windows)
        }
    }
    
    func resetToDefaults() {
        iconAlignment = .center
        backgroundColor = .black
        backgroundOpacity = 0.4
        showClock = false
        groupWindows = true
    }
}
