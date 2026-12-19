import Kit
import SwiftUI

/// Plays the skin's one-off overlays over the window: the theme chosen, an entry saved, the launch.
struct MomentHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var moment: SkinMoment?
    @State private var progress = 0.0

    static let milliseconds = 600

    func body(content: Content) -> some View {
        content
            .modifier(MomentFrame(moment: moment, progress: progress))
            .onChange(of: app.settings?.theme.id) { old, new in
                if old != nil, new != nil { play(.themeChosen) }
            }
            .onChange(of: app.journal?.flash) { _, flash in
                if flash != nil { play(.entrySaved) }
            }
            .onChange(of: app.phase) { _, phase in
                if phase == .ready { play(.launch) }
            }
    }

    private func play(_ next: SkinMoment) {
        moment = next
        progress = 0
        withAnimation(.linear(duration: Double(Self.milliseconds) / 1000)) {
            progress = 1
        } completion: {
            if moment == next { moment = nil }
        }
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
