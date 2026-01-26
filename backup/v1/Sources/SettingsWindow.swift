import SwiftUI
import AppKit
import ServiceManagement

class SettingsWindow: NSWindow {
    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        
        self.title = "MacDock Ayarları"
        self.center()
        self.isReleasedWhenClosed = false
        
        let settingsView = SettingsView()
        let hostingView = NSHostingView(rootView: settingsView)
        self.contentView = hostingView
    }
}

struct SettingsView: View {
    @ObservedObject var settings = SettingsManager.shared
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.blue)
                Text("MacDock Ayarları")
                    .font(.title2)
                    .fontWeight(.bold)
                Spacer()
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
            
            Divider()
            
            // Settings content
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Icon Alignment
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Simge Hizalaması", systemImage: "rectangle.3.group")
                            .font(.headline)
                        
                        Picker("", selection: $settings.iconAlignment) {
                            ForEach(SettingsManager.IconAlignment.allCases, id: \.self) { alignment in
                                Text(alignment.displayName).tag(alignment)
                            }
                        }
                        .pickerStyle(.segmented)
                        
                        Text("Açık uygulamaların görev çubuğunda nasıl hizalanacağını seçin.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Background Color
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Arkaplan Rengi", systemImage: "paintpalette")
                            .font(.headline)
                        
                        ColorPicker("Renk Seçin", selection: $settings.backgroundColor)
                        
                        Text("Görev çubuğunun arkaplan rengini seçin.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Background Opacity
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Saydamlık", systemImage: "circle.lefthalf.filled")
                            .font(.headline)
                        
                        HStack {
                            Slider(value: $settings.backgroundOpacity, in: 0...1, step: 0.05)
                            Text("\(Int(settings.backgroundOpacity * 100))%")
                                .frame(width: 50)
                                .monospacedDigit()
                        }
                        
                        Text("Görev çubuğunun saydamlık oranını ayarlayın. 0% tamamen saydam, 100% tamamen opak.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Show Clock
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Saat Göster", systemImage: "clock")
                            .font(.headline)
                        
                        Toggle("Görev çubuğunda saat göster", isOn: $settings.showClock)
                        
                        Text("macOS zaten üstte saat gösterdiği için kapalı tutulması önerilir. Kapalıyken performans daha iyidir.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Window Grouping
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Pencere Gruplama", systemImage: "square.stack.3d.up")
                            .font(.headline)
                        
                        Toggle("Aynı uygulamanın pencerelerini grupla", isOn: $settings.groupWindows)
                        
                        Text(settings.groupWindows 
                            ? "Açık: Her uygulama tek simge gösterir. Simgenin üzerine gelince tüm pencereler görünür (Windows gibi)."
                            : "Kapalı: Her pencere ayrı simge olarak gösterilir.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Launch at Login
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Otomatik Başlatma", systemImage: "power")
                            .font(.headline)
                        
                        Toggle("Sistem açılışında otomatik başlat", isOn: Binding(
                            get: { isLaunchAtLoginEnabled() },
                            set: { setLaunchAtLogin(enabled: $0) }
                        ))
                        
                        Text("MacDock'u Mac açıldığında otomatik olarak başlatır.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Preview
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Önizleme", systemImage: "eye")
                            .font(.headline)
                        
                        HStack(spacing: 8) {
                            Image(systemName: "square.grid.2x2.fill")
                                .font(.system(size: 18))
                            Image(systemName: "app.fill")
                                .font(.system(size: 18))
                            Image(systemName: "app.fill")
                                .font(.system(size: 18))
                            Spacer()
                            Text("12:34")
                                .font(.caption)
                        }
                        .foregroundColor(.white)
                        .padding()
                        .frame(height: 48)
                        .background(
                            settings.backgroundColor
                                .opacity(settings.backgroundOpacity)
                                .background(.ultraThinMaterial)
                        )
                        .cornerRadius(8)
                    }
                }
                .padding()
            }
            
            Divider()
            
            // Footer buttons
            HStack {
                Button("Varsayılana Dön") {
                    settings.resetToDefaults()
                }
                
                Spacer()
                
                Button("Kapat") {
                    NSApplication.shared.keyWindow?.close()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
            .background(Color(NSColor.controlBackgroundColor))
        }
        .frame(width: 500, height: 400)
    }
}

// MARK: - Launch at Login Functions

func isLaunchAtLoginEnabled() -> Bool {
    // Check if MacDock is in login items
    if #available(macOS 13.0, *) {
        return SMAppService.mainApp.status == .enabled
    } else {
        // Fallback for older macOS versions
        let appleScript = """
        tell application "System Events"
            get the name of every login item
        end tell
        """
        
        if let script = NSAppleScript(source: appleScript) {
            var error: NSDictionary?
            let output = script.executeAndReturnError(&error)
            if error == nil, let items = output.stringValue {
                return items.contains("MacDock")
            }
        }
        return false
    }
}

func setLaunchAtLogin(enabled: Bool) {
    if #available(macOS 13.0, *) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                print("✅ Launch at login enabled")
            } else {
                try SMAppService.mainApp.unregister()
                print("✅ Launch at login disabled")
            }
        } catch {
            print("❌ Failed to set launch at login: \(error)")
            
            // Show error alert
            let alert = NSAlert()
            alert.messageText = "Otomatik Başlatma Hatası"
            alert.informativeText = "Otomatik başlatma ayarı değiştirilemedi. Lütfen Sistem Ayarları > Genel > Giriş Öğeleri'nden manuel olarak ekleyin."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Tamam")
            alert.runModal()
        }
    } else {
        // Fallback for older macOS versions
        let appPath = Bundle.main.bundlePath
        let script = enabled
            ? """
            tell application "System Events"
                make login item at end with properties {path:"\(appPath)", hidden:false}
            end tell
            """
            : """
            tell application "System Events"
                delete login item "MacDock"
            end tell
            """
        
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
            if let error = error {
                print("❌ AppleScript error: \(error)")
            } else {
                print("✅ Launch at login \(enabled ? "enabled" : "disabled")")
            }
        }
    }
}
