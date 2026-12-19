import Kit
import SwiftUI
import Wire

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
            RenderCase("answer-next-upcoming", size: WidgetRenders.medium) { _ in
                WidgetFrame { NextWidgetView(state: upcoming(now), size: .medium, now: now) }
            },
            RenderCase("answer-watch-upcoming", size: WatchRenders.size) { _ in WatchFrame(model: upcomingWatch()) },
            RenderCase("answer-watch", size: WatchRenders.size) { _ in WatchFrame(model: .preview(checkIn: true)) },
            RenderCase("answer-watch-unreachable", size: WatchRenders.size) { _ in Unreachable() },
        ]
    }

    /// A check-in drawn for an hour from now: no surface may offer its answers yet.
    private static func upcoming(_ now: Date) -> SurfaceState {
        var state = SurfacePreview.state()
        state.checkIn = DueCheckIn(
            id: "preview-check-in", promptedAt: now.timeIntervalSince1970 + 3600,
            closesAt: now.timeIntervalSince1970 + 7200)
        return state
    }

    @MainActor private static func upcomingWatch() -> WatchModel {
        let shown = WatchModel.preview(checkIn: true)
        var extras = shown.extras
        extras.checkIn = extras.checkIn.map { DueCheckIn(id: $0.id, promptedAt: $0.closesAt, closesAt: $0.closesAt + 3600) }
        return WatchModel(context: shown.context, extras: extras, sender: PreviewWatchSender(), clock: shown.clock)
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
