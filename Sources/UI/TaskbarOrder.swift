import SwiftUI

/// The order the user gave to the app icons by dragging them
final class TaskbarOrder: ObservableObject {
    static let shared = TaskbarOrder()
    private static let key = "taskbarOrder"

    @Published private(set) var apps: [String]

    private init() {
        apps = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
    }

    /// Moves one of the icons now showing by a number of places
    func move(_ app: String, by places: Int, showing: [String]) {
        let result = Self.saved(apps, moving: app, by: places, showing: showing)
        guard result != apps else { return }
        apps = result
        UserDefaults.standard.set(result, forKey: Self.key)
    }

    /// Apps with a saved place follow that order; new ones go after them as they came
    static func arrange<T>(_ items: [T], order: [String], app: (T) -> String) -> [T] {
        items.enumerated().sorted { a, b in
            let x = order.firstIndex(of: app(a.element)) ?? Int.max
            let y = order.firstIndex(of: app(b.element)) ?? Int.max
            return x != y ? x < y : a.offset < b.offset
        }.map(\.element)
    }

    /// The new saved order. Apps not showing now keep their place for when they come back.
    static func saved(_ order: [String], moving app: String, by places: Int, showing: [String]) -> [String] {
        guard let from = showing.firstIndex(of: app) else { return order }
        var visible = showing
        visible.remove(at: from)
        visible.insert(app, at: min(max(from + places, 0), visible.count))

        var result = order
        for id in showing where !result.contains(id) { result.append(id) }
        var next = visible.makeIterator()
        return result.map { showing.contains($0) ? next.next() ?? $0 : $0 }
    }
}

/// Lets an icon be dragged sideways among the others, which make room as it passes
struct ReorderableIcon: ViewModifier {
    let app: String
    /// Apps of the movable icons, left to right
    let showing: [String]
    /// Distance from one icon to the next
    let slot: CGFloat
    @Binding var drag: Drag?

    struct Drag: Equatable {
        let app: String
        var distance: CGFloat
    }

    private var offset: CGFloat {
        guard let drag = drag, let from = showing.firstIndex(of: drag.app),
              let own = showing.firstIndex(of: app) else { return 0 }
        if drag.app == app { return drag.distance }
        let to = min(max(from + Int((drag.distance / slot).rounded()), 0), showing.count - 1)
        if from < own && own <= to { return -slot }
        if to <= own && own < from { return slot }
        return 0
    }

    func body(content: Content) -> some View {
        let isDragged = drag?.app == app
        content
            .offset(x: offset)
            .zIndex(isDragged ? 1 : 0)
            .animation(isDragged ? nil : .easeOut(duration: 0.12), value: offset)
            // Beyond a few points it is a drag and no longer a click
            .highPriorityGesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .global)
                    .onChanged { value in
                        if drag == nil { ThumbnailPreviewController.shared.hideImmediately() }
                        drag = Drag(app: app, distance: value.translation.width)
                    }
                    .onEnded { value in
                        let places = Int((value.translation.width / slot).rounded())
                        drag = nil
                        TaskbarOrder.shared.move(app, by: places, showing: showing)
                    }
            )
    }
}
