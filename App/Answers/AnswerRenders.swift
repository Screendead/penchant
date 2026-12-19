import Kit
import SwiftUI

/// The check-in's answer surfaces: the Next widget's circles at both Home Screen sizes and the Watch's row.
enum AnswerRenders {
    @MainActor static var cases: [RenderCase] {
        let now = SurfacePreview.now
        return [
            RenderCase("answer-next-small", size: WidgetRenders.small) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(), size: .small, now: now) }
            },
            RenderCase("answer-next-medium", size: WidgetRenders.medium) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(), size: .medium, now: now) }
            },
            RenderCase("answer-watch", size: WatchRenders.size) { _ in WatchFrame(model: .preview(checkIn: true)) },
            RenderCase("answer-watch-unreachable", size: WatchRenders.size) { _ in Unreachable() },
        ]
    }

    private struct Unreachable: View {
        let model = WatchModel.preview(checkIn: true)

        var body: some View {
            Group {
                if let due = model.checkIn { WatchCheckInRow(checkIn: due, unreachable: true) }
            }
            .environment(model)
            .padding(Space.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.black)
            .dressed(Theme.named(model.extras.theme))
            .environment(\.colorScheme, .dark)
        }
    }
}
