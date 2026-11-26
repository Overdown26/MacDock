import AppKit
import SwiftUI

/// Alt+Tab between individual windows (Option+Tab). Command+Tab keeps its macOS behaviour.
///
/// Hold Option and press Tab to move forward, Shift+Tab or the arrows to move, release Option
/// to switch, Escape to cancel.
final class SwitcherController {
    static let shared = SwitcherController()

    private enum Key {
        static let tab: Int64 = 48, escape: Int64 = 53, enter: Int64 = 36
        static let left: Int64 = 123, right: Int64 = 124
    }

    // Tap thread state
    private let lock = NSLock()
    private var sessionOpen = false
    private var swallowedKeys: Set<Int64> = []

    // Main thread state
    private let model = SwitcherModel()
    private var panel: NSPanel?
    private var session = 0
    private var steps = 0
    private var loaded = false
    private var commitWhenLoaded = false
    private var releaseCheck: Timer?
    private let listQueue = DispatchQueue(label: "com.macdock.switcher", qos: .userInteractive)

    private lazy var tap = EventTap(types: [.keyDown, .keyUp, .flagsChanged]) { [weak self] type, event in
        self?.handle(type, event) ?? false
    }

    @discardableResult
    func start() -> Bool { tap.start() }

    // MARK: - Keyboard (tap thread)

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        lock.lock(); defer { lock.unlock() }

        switch type {
        case .flagsChanged:
            if sessionOpen && !flags.contains(.maskAlternate) {
                sessionOpen = false
                DispatchQueue.main.async { self.commit() }
            }
            return false
        case .keyUp:
            return swallowedKeys.remove(code) != nil
        case .keyDown:
            let optionTab = code == Key.tab && flags.contains(.maskAlternate)
                && flags.intersection([.maskCommand, .maskControl]).isEmpty
            if !sessionOpen {
                guard optionTab else { return false }
                sessionOpen = true
                swallowedKeys.insert(code)
                let step = flags.contains(.maskShift) ? -1 : 1
                DispatchQueue.main.async { self.begin(step: step) }
                return true
            }
            let action: () -> Void
            switch code {
            case Key.tab: let step = flags.contains(.maskShift) ? -1 : 1; action = { self.move(step) }
            case Key.right: action = { self.move(1) }
            case Key.left: action = { self.move(-1) }
            case Key.escape: sessionOpen = false; action = { self.close() }
            case Key.enter: sessionOpen = false; action = { self.commit() }
            default: return false
            }
            swallowedKeys.insert(code)
            DispatchQueue.main.async(execute: action)
            return true
        default:
            return false
        }
    }

    // MARK: - Session (main thread)

    private func begin(step: Int) {
        close()
        steps = step
        let current = session
        listQueue.async {
            let windows = WindowList.current()
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            DispatchQueue.main.async {
                guard current == self.session else { return }
                self.model.windows = windows
                // If the first window is not the one in use (all minimized, for instance), start on it
                self.model.base = windows.first?.app.processIdentifier == front ? 0 : -1
                self.loaded = true
                self.select()
                if self.commitWhenLoaded { self.commit() }
            }
        }
        // A quick Alt+Tab switches without flashing the panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            guard current == self.session else { return }
            self.showPanelWhenLoaded(current)
        }
        // In case the key release is missed (secure input, tap disabled)
        releaseCheck = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            if !CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) {
                self?.endTapSession()
                self?.commit()
            }
        }
    }

    private func showPanelWhenLoaded(_ current: Int) {
        guard current == session, !commitWhenLoaded else { return }
        guard loaded else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { self.showPanelWhenLoaded(current) }
            return
        }
        if !model.windows.isEmpty { showPanel() }
    }

    private func move(_ step: Int) {
        steps += step
        if loaded { select() }
    }

    private func select() {
        let count = model.windows.count
        guard count > 0 else { return }
        var index = model.base + steps
        if model.base < 0 && steps < 0 { index = steps }
        model.selection = ((index % count) + count) % count
    }

    private func commit() {
        guard session > 0, releaseCheck != nil else { return }
        guard loaded else { commitWhenLoaded = true; return }
        let target = model.windows.indices.contains(model.selection) ? model.windows[model.selection] : nil
        close()
        if let target = target {
            WindowManager.shared.activate(window: target.element, app: target.app)
        }
    }

    private func choose(_ index: Int) {
        model.selection = index
        endTapSession()
        commit()
    }

    private func endTapSession() {
        lock.lock(); sessionOpen = false; lock.unlock()
    }

    private func close() {
        session += 1
        loaded = false
        commitWhenLoaded = false
        releaseCheck?.invalidate()
        releaseCheck = nil
        panel?.orderOut(nil)
        model.windows = []
        model.selection = 0
    }

    private func showPanel() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.screens.first else { return }
        let columns = min(model.windows.count, max(1, Int(screen.visibleFrame.width * 0.8 / SwitcherView.cellWidth)))
        let view = NSHostingView(rootView: SwitcherView(model: model, columns: columns) { [weak self] in self?.choose($0) })
        let size = view.fittingSize
        let panel = self.panel ?? NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = view
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }
}

final class SwitcherModel: ObservableObject {
    @Published var windows: [SwitchableWindow] = []
    @Published var selection = 0
    /// Index of the window in use, or -1 if none of the listed windows is
    var base = 0
}

struct SwitcherView: View {
    static let cellWidth: CGFloat = 128

    @ObservedObject var model: SwitcherModel
    let columns: Int
    let onChoose: (Int) -> Void

    var body: some View {
        let grid = Array(repeating: GridItem(.fixed(Self.cellWidth), spacing: 4), count: max(columns, 1))
        LazyVGrid(columns: grid, spacing: 4) {
            ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                VStack(spacing: 6) {
                    if let icon = window.app.icon {
                        Image(nsImage: icon).resizable().interpolation(.high)
                            .frame(width: 48, height: 48)
                            .opacity(window.isMinimized ? 0.5 : 1)
                    }
                    Text(window.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(8)
                .frame(width: Self.cellWidth, height: 92)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(index == model.selection ? 0.22 : 0)))
                .contentShape(Rectangle())
                .onTapGesture { onChoose(index) }
            }
        }
        .padding(12)
        .fixedSize()
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.82)))
    }
}
