import Kit
import SwiftUI

/// The Watch's screens at 46 mm, drawn by the iPhone render run from `WatchModel.preview`.
enum WatchRenders {
    static let size = CGSize(width: 208, height: 248)

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("watch-habits", size: size) { _ in WatchFrame(model: .preview()) },
            RenderCase("watch-check-in", size: size) { _ in WatchFrame(model: .preview(checkIn: true)) },
            RenderCase("watch-habits-terminal", size: size) { _ in WatchFrame(model: .preview(theme: Theme.terminal.id)) },
        ]
    }
}

/// A Watch screen on the Watch's black.
struct WatchFrame: View {
    let model: WatchModel

    var body: some View {
        WatchRoot()
            .environment(model)
            .padding(Space.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .scrollEdgeEffectHidden(true, for: .all)
            .environment(\.colorScheme, .dark)
    }
}
