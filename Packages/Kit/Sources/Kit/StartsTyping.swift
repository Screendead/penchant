import SwiftUI

/// For the one field a page asks for: the keyboard is up as the page arrives.
private struct StartsTyping: ViewModifier {
    let when: Bool
    @FocusState private var typing: Bool

    func body(content: Content) -> some View { content.focused($typing).onAppear { typing = when } }
}

/// For a field that takes one thing after another: Return sends the words and the keyboard stays for the next. An
/// empty Return puts it away.
private struct KeepsTyping: ViewModifier {
    let send: () -> Bool
    @FocusState private var typing: Bool

    func body(content: Content) -> some View {
        content.focused($typing).submitLabel(.next).onSubmit { if send() { typing = true } }
    }
}

public extension View {
    /// `when` is false where the page has something to pick from above the field.
    func startsTyping(_ when: Bool = true) -> some View { modifier(StartsTyping(when: when)) }

    /// `send` answers whether there was anything to send.
    func keepsTyping(_ send: @escaping () -> Bool) -> some View { modifier(KeepsTyping(send: send)) }
}
