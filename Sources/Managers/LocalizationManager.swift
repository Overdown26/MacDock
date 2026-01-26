import Foundation
import SwiftUI

/// Manages app localization with external JSON language files
/// Language files can be added to ~/Library/Application Support/MacDock/Languages/
class LocalizationManager: ObservableObject {
    static let shared = LocalizationManager()
    
    @Published var currentLanguage: String {
        didSet {
            UserDefaults.standard.set(currentLanguage, forKey: "appLanguage")
            loadStrings()
            objectWillChange.send()
        }
    }
    
    @Published var availableLanguages: [LanguageInfo] = []
    
    private var strings: [String: String] = [:]
    private let bundledLanguagesPath: URL?
    private let userLanguagesPath: URL
    
    struct LanguageInfo: Identifiable, Hashable {
        let id: String // language code (e.g., "en", "tr")
        let name: String // native name (e.g., "English", "Türkçe")
        let isBuiltIn: Bool
    }
    
    private init() {
        // Bundled languages in app resources
        if let resourcePath = Bundle.main.resourcePath {
            bundledLanguagesPath = URL(fileURLWithPath: resourcePath).appendingPathComponent("Languages")
        } else {
            bundledLanguagesPath = nil
        }
        
        // User languages in Application Support
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        userLanguagesPath = appSupport.appendingPathComponent("MacDock/Languages")
        
        // Create user languages directory if needed
        try? FileManager.default.createDirectory(at: userLanguagesPath, withIntermediateDirectories: true)
        
        // Load saved language or detect system language
        if let saved = UserDefaults.standard.string(forKey: "appLanguage") {
            currentLanguage = saved
        } else {
            // Detect system language
            let systemLang = Locale.current.language.languageCode?.identifier ?? "en"
            currentLanguage = systemLang
        }
        
        loadAvailableLanguages()
        loadStrings()
    }
    
    // MARK: - Public API
    
    /// Get localized string for key
    func string(_ key: String) -> String {
        return strings[key] ?? key
    }
    
    /// Get localized string with format arguments
    func string(_ key: String, _ args: CVarArg...) -> String {
        let format = strings[key] ?? key
        return String(format: format, arguments: args)
    }
    
    /// Refresh available languages (call after adding new language files)
    func refreshLanguages() {
        loadAvailableLanguages()
    }
    
    /// Get path where user can add custom language files
    func getUserLanguagesPath() -> URL {
        return userLanguagesPath
    }
    
    // MARK: - Private Methods
    
    private func loadAvailableLanguages() {
        var languages: [LanguageInfo] = []
        
        // Load bundled languages
        if let bundledPath = bundledLanguagesPath {
            languages.append(contentsOf: loadLanguagesFrom(path: bundledPath, isBuiltIn: true))
        }
        
        // Load user languages
        languages.append(contentsOf: loadLanguagesFrom(path: userLanguagesPath, isBuiltIn: false))
        
        // Remove duplicates (user languages override bundled)
        var seen = Set<String>()
        languages = languages.filter { lang in
            if seen.contains(lang.id) { return false }
            seen.insert(lang.id)
            return true
        }
        
        // If no languages found, add defaults
        if languages.isEmpty {
            languages = [
                LanguageInfo(id: "en", name: "English", isBuiltIn: true),
                LanguageInfo(id: "tr", name: "Türkçe", isBuiltIn: true)
            ]
        }
        
        availableLanguages = languages.sorted { $0.name < $1.name }
        
        // Ensure current language is valid
        if !availableLanguages.contains(where: { $0.id == currentLanguage }) {
            currentLanguage = availableLanguages.first?.id ?? "en"
        }
    }
    
    private func loadLanguagesFrom(path: URL, isBuiltIn: Bool) -> [LanguageInfo] {
        var languages: [LanguageInfo] = []
        
        guard let files = try? FileManager.default.contentsOfDirectory(at: path, includingPropertiesForKeys: nil) else {
            return languages
        }
        
        for file in files where file.pathExtension == "json" {
            let langCode = file.deletingPathExtension().lastPathComponent
            if let data = try? Data(contentsOf: file),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let meta = json["_meta"] as? [String: String],
               let langName = meta["name"] {
                languages.append(LanguageInfo(id: langCode, name: langName, isBuiltIn: isBuiltIn))
            }
        }
        
        return languages
    }
    
    private func loadStrings() {
        strings = [:]
        
        // Try to load from user languages first
        let userFile = userLanguagesPath.appendingPathComponent("\(currentLanguage).json")
        if FileManager.default.fileExists(atPath: userFile.path) {
            loadStringsFrom(url: userFile)
            return
        }
        
        // Then try bundled languages
        if let bundledPath = bundledLanguagesPath {
            let bundledFile = bundledPath.appendingPathComponent("\(currentLanguage).json")
            if FileManager.default.fileExists(atPath: bundledFile.path) {
                loadStringsFrom(url: bundledFile)
                return
            }
        }
        
        // Fallback to embedded strings
        loadEmbeddedStrings()
    }
    
    private func loadStringsFrom(url: URL) {
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            loadEmbeddedStrings()
            return
        }
        
        // Flatten nested structure
        flattenJSON(json, prefix: "", into: &strings)
    }
    
    private func flattenJSON(_ json: [String: Any], prefix: String, into result: inout [String: String]) {
        for (key, value) in json {
            let fullKey = prefix.isEmpty ? key : "\(prefix).\(key)"
            
            if key == "_meta" { continue } // Skip metadata
            
            if let stringValue = value as? String {
                result[fullKey] = stringValue
            } else if let nested = value as? [String: Any] {
                flattenJSON(nested, prefix: fullKey, into: &result)
            }
        }
    }
    
    private func loadEmbeddedStrings() {
        // Embedded fallback strings (English)
        if currentLanguage == "tr" {
            strings = turkishStrings
        } else {
            strings = englishStrings
        }
    }
    
    // MARK: - Embedded Strings (Fallback)
    
    private let englishStrings: [String: String] = [
        // General
        "app.name": "MacDock",
        "app.settings": "Settings",
        "app.quit": "Quit MacDock",
        
        // Taskbar
        "taskbar.pinToTaskbar": "Pin to Taskbar",
        "taskbar.unpinFromTaskbar": "Unpin from Taskbar",
        "taskbar.addToTray": "Add to Tray",
        "taskbar.removeFromTray": "Remove from Tray",
        "taskbar.addToBlacklist": "Hide from Taskbar",
        "taskbar.close": "Close",
        "taskbar.closeAll": "Close All Windows",
        "taskbar.showDesktop": "Show Desktop",
        
        // Start Menu
        "startMenu.title": "Start",
        "startMenu.search": "Search...",
        "startMenu.allApps": "All Applications",
        "startMenu.back": "Back",
        "startMenu.launch": "Launch",
        
        // Power Menu
        "power.sleep": "Sleep",
        "power.restart": "Restart",
        "power.shutdown": "Shut Down",
        "power.lock": "Lock Screen",
        "power.logout": "Log Out",
        
        // Settings Tabs
        "settings.general": "General",
        "settings.appearance": "Appearance",
        "settings.behavior": "Behavior",
        "settings.shortcuts": "Shortcuts",
        "settings.blacklist": "Blacklist",
        "settings.about": "About",
        
        // General Settings
        "settings.general.launchAtLogin": "Launch at Login",
        "settings.general.hideDock": "Hide macOS Dock while running",
        "settings.general.language": "Language",
        
        // Appearance Settings
        "settings.appearance.backgroundColor": "Background Color",
        "settings.appearance.opacity": "Opacity",
        "settings.appearance.iconAlignment": "Icon Alignment",
        "settings.appearance.alignment.left": "Left",
        "settings.appearance.alignment.center": "Center",
        "settings.appearance.itemWidth": "Item Width",
        "settings.appearance.minItemWidth": "Minimum Item Width",
        "settings.appearance.showClock": "Show Clock",
        
        // Behavior Settings
        "settings.behavior.groupWindows": "Group Windows by Application",
        "settings.behavior.clickBehavior": "Click Behavior",
        "settings.behavior.clickBehavior.minimize": "Minimize",
        "settings.behavior.clickBehavior.hide": "Hide",
        "settings.behavior.showThumbnails": "Show Window Thumbnails on Hover",
        "settings.behavior.autoResize": "Auto-resize Windows Above Taskbar",
        "settings.behavior.middleClickClose": "Middle-click to Close Windows",
        "settings.behavior.showBadges": "Show App Notification Badges",
        "settings.behavior.currentMonitorOnly": "Show Windows on Current Monitor Only",
        
        // Shortcuts Settings
        "settings.shortcuts.description": "Use keyboard shortcuts for quick access.",
        "settings.shortcuts.title": "KEYBOARD SHORTCUTS",
        "settings.shortcuts.undefined": "Not set",
        "settings.shortcuts.recording": "Press keys...",
        "settings.shortcuts.hint1": "• Click the box and press a key combination to set a shortcut",
        "settings.shortcuts.hint2": "• Click ✕ to remove a shortcut",
        "settings.shortcuts.hint3": "• At least one modifier key (⌘, ⌥, ⌃, ⇧) is required",
        
        // Shortcut Actions
        "action.lockScreen": "Lock Screen",
        "action.showDesktop": "Show Desktop",
        "action.showStartMenu": "Start Menu",
        "action.sleepDisplay": "Sleep Display",
        
        // Blacklist Settings
        "settings.blacklist.description": "Blacklisted apps won't appear in the taskbar.",
        "settings.blacklist.current": "BLACKLISTED APPS",
        "settings.blacklist.add": "ADD APPLICATION",
        "settings.blacklist.clear": "Clear All",
        "settings.blacklist.remove": "Remove",
        
        // About
        "about.version": "Version",
        "about.description": "A Windows-style taskbar for macOS",
        "about.reset": "Reset to Defaults",
        
        // Preview
        "preview.minimized": "Minimized",
        
        // Accessibility
        "accessibility.required": "Accessibility Permission Required",
        "accessibility.description": "MacDock needs Accessibility permission to manage windows.\n\nGo to System Settings → Privacy & Security → Accessibility and add MacDock.",
        "accessibility.openSettings": "Open Settings",
        "accessibility.later": "Later"
    ]
    
    private let turkishStrings: [String: String] = [
        // General
        "app.name": "MacDock",
        "app.settings": "Ayarlar",
        "app.quit": "MacDock'tan Çık",
        
        // Taskbar
        "taskbar.pinToTaskbar": "Taskbar'a Sabitle",
        "taskbar.unpinFromTaskbar": "Taskbar'dan Kaldır",
        "taskbar.addToTray": "Tepsiye Ekle",
        "taskbar.removeFromTray": "Tepsiden Kaldır",
        "taskbar.addToBlacklist": "Taskbar'da Gizle",
        "taskbar.close": "Kapat",
        "taskbar.closeAll": "Tüm Pencereleri Kapat",
        "taskbar.showDesktop": "Masaüstünü Göster",
        
        // Start Menu
        "startMenu.title": "Başlat",
        "startMenu.search": "Ara...",
        "startMenu.allApps": "Tüm Uygulamalar",
        "startMenu.back": "Geri",
        "startMenu.launch": "Başlat",
        
        // Power Menu
        "power.sleep": "Uyut",
        "power.restart": "Yeniden Başlat",
        "power.shutdown": "Kapat",
        "power.lock": "Ekranı Kilitle",
        "power.logout": "Oturumu Kapat",
        
        // Settings Tabs
        "settings.general": "Genel",
        "settings.appearance": "Görünüm",
        "settings.behavior": "Davranış",
        "settings.shortcuts": "Kısayollar",
        "settings.blacklist": "Kara Liste",
        "settings.about": "Hakkında",
        
        // General Settings
        "settings.general.launchAtLogin": "Oturum Açıldığında Başlat",
        "settings.general.hideDock": "Çalışırken macOS Dock'u Gizle",
        "settings.general.language": "Dil",
        
        // Appearance Settings
        "settings.appearance.backgroundColor": "Arkaplan Rengi",
        "settings.appearance.opacity": "Saydamlık",
        "settings.appearance.iconAlignment": "İkon Hizalama",
        "settings.appearance.alignment.left": "Sol",
        "settings.appearance.alignment.center": "Orta",
        "settings.appearance.itemWidth": "Öğe Genişliği",
        "settings.appearance.minItemWidth": "Minimum Öğe Genişliği",
        "settings.appearance.showClock": "Saati Göster",
        
        // Behavior Settings
        "settings.behavior.groupWindows": "Pencereleri Uygulamaya Göre Grupla",
        "settings.behavior.clickBehavior": "Tıklama Davranışı",
        "settings.behavior.clickBehavior.minimize": "Küçült",
        "settings.behavior.clickBehavior.hide": "Gizle",
        "settings.behavior.showThumbnails": "Üzerine Gelindiğinde Önizleme Göster",
        "settings.behavior.autoResize": "Pencereleri Taskbar Üstünde Otomatik Boyutlandır",
        "settings.behavior.middleClickClose": "Orta Tuşla Pencere Kapat",
        "settings.behavior.showBadges": "Uygulama Bildirim Rozetlerini Göster",
        "settings.behavior.currentMonitorOnly": "Sadece Mevcut Monitördeki Pencereleri Göster",
        
        // Shortcuts Settings
        "settings.shortcuts.description": "Klavye kısayolları ile hızlı erişim sağlayabilirsiniz.",
        "settings.shortcuts.title": "KLAVYE KISAYOLLARI",
        "settings.shortcuts.undefined": "Tanımsız",
        "settings.shortcuts.recording": "Tuşlara basın...",
        "settings.shortcuts.hint1": "• Kısayol tanımlamak için kutuya tıklayın ve tuş kombinasyonuna basın",
        "settings.shortcuts.hint2": "• Kısayolu kaldırmak için ✕ butonuna tıklayın",
        "settings.shortcuts.hint3": "• En az bir değiştirici tuş (⌘, ⌥, ⌃, ⇧) kullanılmalıdır",
        
        // Shortcut Actions
        "action.lockScreen": "Ekranı Kilitle",
        "action.showDesktop": "Masaüstünü Göster",
        "action.showStartMenu": "Başlat Menüsü",
        "action.sleepDisplay": "Ekranı Uyut",
        
        // Blacklist Settings
        "settings.blacklist.description": "Kara listeye eklenen uygulamalar görev çubuğunda görünmez.",
        "settings.blacklist.current": "KARA LİSTEDEKİ UYGULAMALAR",
        "settings.blacklist.add": "UYGULAMA EKLE",
        "settings.blacklist.clear": "Tüm Listeyi Temizle",
        "settings.blacklist.remove": "Kaldır",
        
        // About
        "about.version": "Sürüm",
        "about.description": "macOS için Windows tarzı görev çubuğu",
        "about.reset": "Varsayılanlara Sıfırla",
        
        // Preview
        "preview.minimized": "Küçültülmüş",
        
        // Accessibility
        "accessibility.required": "Erişilebilirlik İzni Gerekli",
        "accessibility.description": "MacDock'un pencereleri yönetebilmesi için Erişilebilirlik izni gerekli.\n\nSistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik bölümünden MacDock'u ekleyin ve etkinleştirin.",
        "accessibility.openSettings": "Ayarları Aç",
        "accessibility.later": "Daha Sonra"
    ]
}

// MARK: - SwiftUI Extension

extension View {
    /// Localized string helper
    func L(_ key: String) -> String {
        return LocalizationManager.shared.string(key)
    }
}

/// Global localization function
func L(_ key: String) -> String {
    return LocalizationManager.shared.string(key)
}

func L(_ key: String, _ args: CVarArg...) -> String {
    return LocalizationManager.shared.string(key, args)
}
