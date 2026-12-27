import SwiftUI

/// One thing to answer over the page: a small card on the dimmed window, in the theme.
struct Popup<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    @ViewBuilder let card: () -> Card
    @Environment(\.look) private var look
    /// The window over the page, which stays until the card has faded.
    @State private var up = false
    @State private var shown = false

    private static var fade: Double { 0.16 }

    func body(content: Content) -> some View {
        content
            #if !os(macOS)
                .fullScreenCover(isPresented: $up) { window.presentationBackground(.clear) }
            #endif
            .onChange(of: isPresented, initial: true) { _, now in
                guard now != up || now != shown else { return }
                if now {
                    lift(true)
                } else {
                    withAnimation(.easeOut(duration: Self.fade)) { shown = false }
                    Task {
                        try? await Task.sleep(for: .seconds(Self.fade))
                        if !isPresented { lift(false) }
                    }
                }
            }
    }

    /// Without the system's slide, which is for pages.
    private func lift(_ now: Bool) {
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain) { up = now }
    }

    private var window: some View {
        ZStack {
            look.palette.scrim.color.opacity(shown ? 1 : 0).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { isPresented = false }
                .accessibilityHidden(true)
            if shown {
                ViewThatFits(in: .vertical) {
                    dressed
                    ScrollView { dressed }.scrollBounceBehavior(.basedOnSize)
                }
                .frame(maxWidth: 380)
                .padding(Space.gutter)
                .transition(look.transition(.scale(scale: 0.96).combined(with: .opacity)))
            }
        }
        .skinVeil()
        .environment(\.look, look)
        .foregroundStyle(look.palette.text.color)
        .tint(look.palette.accent.color)
        .accessibilityAddTraits(.isModal)
        .onAppear { withAnimation(look.change(milliseconds: 200)) { shown = true } }
    }

    private var dressed: some View {
        card().padding(Space.xl).frame(maxWidth: .infinity).card(.pane)
    }
}

/// An answer in `asks`, over its Cancel.
public struct AskAnswer {
    let title: String
    let danger: Bool
    let action: () -> Void

    /// `danger` is for one that cannot be taken back.
    public init(_ title: String, danger: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.danger = danger
        self.action = action
    }
}

extension View {
    /// A small card over the dimmed page. A tap beside it puts it away.
    public func popup(isPresented: Binding<Bool>, @ViewBuilder card: @escaping () -> some View) -> some View {
        modifier(Popup(isPresented: isPresented, card: card))
    }

    /// Asks before something that cannot be undone. Always offers Cancel.
    public func asks(_ title: String, isPresented: Binding<Bool>, _ answers: AskAnswer...) -> some View {
        asks(title, isPresented: isPresented, answers)
    }

    public func asks(_ title: String, isPresented: Binding<Bool>, _ answers: [AskAnswer]) -> some View {
        popup(isPresented: isPresented) {
            VStack(spacing: Space.s) {
                Text(title).type(TypeScale.displayL).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Space.xs)
                ForEach(answers.indices, id: \.self) { i in
                    let answer = answers[i]
                    PrimaryButton(answer.title, danger: answer.danger) {
                        isPresented.wrappedValue = false
                        answer.action()
                    }
                }
                SecondButton("Cancel") { isPresented.wrappedValue = false }
            }
        }
    }
}
