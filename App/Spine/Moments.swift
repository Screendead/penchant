import Kit
import SwiftUI

/// Plays the skin's one-off overlays over the window, each for as long as it was made to last: the theme chosen, an
/// entry saved, the launch. The launch plays once a process. A tap ends the launch or a theme's own show.
struct MomentHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look
    /// Set in a render, which would catch the window mid-moment.
    @Environment(\.ambientTime) private var fixed
    @State private var moment: SkinMoment?
    @State private var progress = 0.0
    /// The moment still hides the app, so a tap must end it and never reach what is under it.
    @State private var hiding = false
    @State private var waiting = false
    @State private var closedAt: Date?

    /// How long the system takes to put a full-window page away.
    private static let closing: TimeInterval = 0.42

    @MainActor private static var launched = false

    func body(content: Content) -> some View {
        content
            .modifier(MomentFrame(moment: moment, progress: progress, leaving: moment == .themeChosen ? Leaving.shared.oldTheme : nil))
            .overlay {
                if hiding {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: skip).ignoresSafeArea().accessibilityHidden(true)
                }
            }
            .onChange(of: app.settings?.theme.id) { old, new in
                if old != nil, new != nil { play(.themeChosen) }
            }
            .onChange(of: app.journal?.flash) { _, flash in if flash != nil { save() } }
            .onChange(of: app.journal?.savedByHand) { old, now in if let old, let now, now > old { save() } }
            .onChange(of: app.navigator.flow == nil) { _, closed in
                closedAt = closed ? Date() : nil
                if closed, waiting { save() }
            }
            .onChange(of: app.phase, initial: true) { old, phase in
                guard phase == .ready, old == .starting || old == .ready, !Self.launched else { return }
                Self.launched = true
                play(.launch)
            }
            .task(id: hiding) {
                guard hiding, let moment else { return }
                try? await Task.sleep(for: .seconds(0.9 * Skins.skin(for: app.settings?.theme ?? .paper).momentSpan(moment)))
                if !Task.isCancelled { hiding = false }
            }
    }

    /// The page it was logged on covers the window: the moment waits until that has gone, or it plays to nobody.
    private func save() {
        waiting = app.navigator.flow != nil
        guard !waiting else { return }
        let going = closedAt.map { max(0, Self.closing - Date().timeIntervalSince($0)) } ?? 0
        guard going > 0 else { return play(.entrySaved) }
        Task {
            try? await Task.sleep(for: .seconds(going))
            play(.entrySaved)
        }
    }

    private func play(_ next: SkinMoment) {
        // From the settings, not the look: at a theme change the look is still the old theme's.
        let span = Skins.skin(for: app.settings?.theme ?? .paper).momentSpan(next)
        guard span > 0, fixed == nil, !look.reduceMotion else { return }
        AmbientClock.shared.touch()
        moment = next
        progress = 0
        hiding = next != .entrySaved
        withAnimation(.linear(duration: span)) {
            progress = 1
        } completion: {
            if moment == next { moment = nil }
        }
    }

    private func skip() {
        hiding = false
        withAnimation(.easeOut(duration: 0.18)) { moment = nil }
    }
}

private struct MomentFrame: ViewModifier, Animatable {
    let moment: SkinMoment?
    var progress: Double
    let leaving: Image?

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View { content.skinMoment(moment, progress: progress, leaving: leaving) }
}
