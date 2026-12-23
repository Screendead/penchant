import SwiftUI

/// For the one field a page asks for: the keyboard is up as the page arrives.
private struct StartsTyping: ViewModifier {
    @FocusState private var typing: Bool

    func body(content: Content) -> some View { content.focused($typing).onAppear { typing = true } }
}

public extension View {
    func startsTyping() -> some View { modifier(StartsTyping()) }
}
