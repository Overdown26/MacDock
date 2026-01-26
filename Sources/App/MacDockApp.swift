import SwiftUI
import AppKit

@main
struct MacDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        // Empty scene - we manage windows manually
        Settings {
            SettingsView()
        }
    }
}
