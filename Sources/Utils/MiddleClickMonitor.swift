import AppKit
import SwiftUI

/// Monitors middle-click events for closing windows
class MiddleClickMonitor {
    static let shared = MiddleClickMonitor()
    
    struct TargetWindow {
        let window: AppWindow
        let frame: CGRect
    }
    
    private var eventMonitor: Any?
    private var targetWindows: [String: TargetWindow] = [:]
    
    private init() {}
    
    /// Start monitoring middle-click events
    func startMonitoring() {
        guard eventMonitor == nil else { return }
        
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.otherMouseDown]) { [weak self] event in
            // Button 2 is the middle button
            if event.buttonNumber == 2 {
                self?.handleMiddleClick(at: event.locationInWindow)
            }
            return event
        }
    }
    
    /// Stop monitoring
    func stopMonitoring() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
    
    /// Register a window target for middle-click closing
    func registerTarget(window: AppWindow, frame: CGRect) {
        targetWindows[window.id] = TargetWindow(window: window, frame: frame)
    }
    
    /// Remove a target
    func unregisterTarget(windowId: String) {
        targetWindows.removeValue(forKey: windowId)
    }
    
    /// Clear all targets
    func clearTargets() {
        targetWindows.removeAll()
    }
    
    private func handleMiddleClick(at point: NSPoint) {
        guard SettingsManager.shared.middleClickCloses else { return }
        
        // Find the window under the click
        for (_, target) in targetWindows {
            if target.frame.contains(point) {
                // Close the window
                WindowManager.shared.close(window: target.window.axElement)
                break
            }
        }
    }
}

// MARK: - View Modifier for Middle Click

struct MiddleClickModifier: ViewModifier {
    let window: AppWindow?
    let onMiddleClick: () -> Void
    
    @State private var frame: CGRect = .zero
    
    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear {
                            frame = geometry.frame(in: .global)
                            if let window = window {
                                MiddleClickMonitor.shared.registerTarget(window: window, frame: frame)
                            }
                        }
                        .onDisappear {
                            if let window = window {
                                MiddleClickMonitor.shared.unregisterTarget(windowId: window.id)
                            }
                        }
                }
            )
    }
}

extension View {
    func onMiddleClick(window: AppWindow?, action: @escaping () -> Void) -> some View {
        modifier(MiddleClickModifier(window: window, onMiddleClick: action))
    }
}
