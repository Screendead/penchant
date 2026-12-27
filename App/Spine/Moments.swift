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

    @State private var owed = false
    static let coverLeaves = 420

    @MainActor private static var launched = false

    func body(content: Content) -> some View {
        content
            .modifier(MomentFrame(moment: moment, progress: progress))
            .overlay {
                if hiding {
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: skip).ignoresSafeArea().accessibilityHidden(true)
                }
            }
            .onChange(of: app.settings?.theme.id) { old, new in
                if old != nil, new != nil { play(.themeChosen) }
            }
            .onChange(of: app.journal?.flash) { _, flash in
                guard flash != nil else { return }
                if app.navigator.flow == nil { play(.entrySaved) } else { owed = true }
            }
            // An entry saved on a full page: its moment plays once that page has gone and the dial can be seen.
            .task(id: owed && app.navigator.flow == nil) {
                guard owed, app.navigator.flow == nil else { return }
                try? await Task.sleep(for: .milliseconds(Self.coverLeaves))
                guard !Task.isCancelled else { return }
                owed = false
                play(.entrySaved)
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

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View { content.skinMoment(moment, progress: progress) }
}
