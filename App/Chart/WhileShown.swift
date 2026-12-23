import SwiftUI

/// Hands `content` what `read` makes of the journal while this place is on screen, and the last of it while another is.
/// Hidden, the body reads nothing, so nothing in the journal calls it: a log costs no more for a page nobody sees.
struct WhileShown<Value, Content: View>: View {
    let read: @MainActor () -> Value
    @ViewBuilder let content: (Value) -> Content
    @Environment(\.placeShown) private var shown
    @State private var held = Held()

    @MainActor private final class Held {
        var value: Value?
        nonisolated init() {}
    }

    init(_ read: @escaping @MainActor () -> Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.read = read
        self.content = content
    }

    var body: some View {
        let value = (shown ? nil : held.value) ?? read()
        let _ = held.value = value
        content(value)
    }
}
