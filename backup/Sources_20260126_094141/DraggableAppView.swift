import SwiftUI
import AppKit

class DraggableAppView: NSView {
    private let app: RunningApp
    private let onDrop: (RunningApp, RunningApp) -> Void
    private var hostingView: NSHostingView<AnyView>?
    private var isDropTarget = false
    
    init(app: RunningApp, onDrop: @escaping (RunningApp, RunningApp) -> Void) {
        self.app = app
        self.onDrop = onDrop
        super.init(frame: .zero)
        
        // Create SwiftUI button content
        let button = AppButtonContent(app: app)
        let hosting = NSHostingView(rootView: AnyView(button))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hosting)
        
        NSLayoutConstraint.activate([
            hosting.topAnchor.constraint(equalTo: topAnchor),
            hosting.bottomAnchor.constraint(equalTo: bottomAnchor),
            hosting.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        
        self.hostingView = hosting
        
        // Register for drag
        registerForDraggedTypes([.string])
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Drag Source
    override func mouseDown(with event: NSEvent) {
        // Store initial mouse location
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(app.id, forType: .string)
        
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(bounds, contents: snapshot())
        
        beginDraggingSession(with: [draggingItem], event: event, source: self)
        print("🎯 DRAG BAŞLADI: \(app.name)")
    }
    
    private func snapshot() -> NSImage {
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        layer?.render(in: NSGraphicsContext.current!.cgContext)
        image.unlockFocus()
        return image
    }
    
    // MARK: - Drag Destination
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDropTarget = true
        needsDisplay = true
        print("  → Entered: \(app.name)")
        return .move
    }
    
    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDropTarget = false
        needsDisplay = true
    }
    
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDropTarget = false
        needsDisplay = true
        
        let pasteboard = sender.draggingPasteboard
        guard let draggedId = pasteboard.string(forType: .string),
              draggedId != app.id else {
            return false
        }
        
        print("🎯 DROP: \(draggedId) -> \(app.id)")
        // Will handle in parent
        return true
    }
    
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        
        if isDropTarget {
            NSColor.systemBlue.withAlphaComponent(0.3).setFill()
            bounds.fill()
        }
    }
}

// SwiftUI button content (without drag gestures)
struct AppButtonContent: View {
    let app: RunningApp
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: 6) {
            if let icon = app.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            }
            Text(app.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovered ? Color.white.opacity(0.15) : (app.isActive ? Color.white.opacity(0.1) : Color.clear))
        )
        .overlay(
            VStack {
                Spacer()
                Rectangle()
                    .fill(app.isActive ? Color.blue : Color.clear)
                    .frame(height: 3)
            }
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

extension DraggableAppView: NSDraggingSource {
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        return .move
    }
}
