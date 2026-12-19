import Kit
import SwiftUI
import WidgetKit
import Wire

/// The Watch's screens at 46 mm, drawn by the iPhone render run from `WatchModel.preview`.
enum WatchRenders {
    static let size = CGSize(width: 208, height: 248)

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("watch-habits", size: size) { _ in WatchFrame(model: .preview()) },
            RenderCase("watch-check-in", size: size) { _ in WatchFrame(model: .preview(checkIn: true)) },
            RenderCase("watch-habits-terminal", size: size) { _ in WatchFrame(model: .preview(theme: Theme.terminal.id)) },
            RenderCase("watch-habits-neon", size: size) { _ in WatchFrame(model: .preview(theme: Theme.neon.id)) },
            RenderCase("watch-habits-logged", size: size) { _ in WatchFrame(model: logged(waiting: false)) },
            RenderCase("watch-habits-waiting", size: size) { _ in WatchFrame(model: logged(waiting: true)) },
            RenderCase("watch-habits-stale", size: size) { _ in WatchFrame(model: stale()) },
            RenderCase("watch-habits-eight", size: size) { _ in WatchFrame(model: eight()) },
            RenderCase("watch-habits-signed-out", size: size) { _ in
                WatchFrame(model: WatchModel(context: .signedOut(day: "2026-12-19"), sender: PreviewWatchSender()))
            },
            RenderCase("watch-habits-no-phone", size: size) { _ in WatchFrame(model: WatchModel(sender: PreviewWatchSender())) },
            RenderCase("watch-habits-focus", size: size) { _ in WatchFrame(model: focused()) },
            RenderCase("watch-faces", size: size) { _ in WatchFaces(model: .preview()) },
            RenderCase("watch-faces-terminal", size: size) { _ in WatchFaces(model: .preview(theme: Theme.terminal.id)) },
            RenderCase("watch-faces-signed-out", size: size) { _ in
                WatchFaces(model: WatchModel(context: .signedOut(day: "2026-12-19"), sender: PreviewWatchSender()))
            },
        ]
    }

    private static let now = Date(timeIntervalSince1970: 1_797_674_400)

    /// A tap on Coffee just now, or 30 s ago and not yet counted by the phone.
    @MainActor private static func logged(waiting: Bool) -> WatchModel {
        let preview = WatchModel.preview()
        let clock = Clock(now.addingTimeInterval(waiting ? -30 : 0))
        let model = WatchModel(context: preview.context, extras: preview.extras, sender: PreviewWatchSender()) { clock.now }
        if let coffee = model.habits.first { model.log(coffee) }
        clock.now = now
        return model
    }

    /// Opened from Vape's complication.
    @MainActor private static func focused() -> WatchModel {
        let model = WatchModel.preview()
        model.focus = "vape"
        return model
    }

    @MainActor private static func stale() -> WatchModel {
        let preview = WatchModel.preview()
        guard var context = preview.context else { return preview }
        context.day = "2026-12-18"
        let clock = Clock(now)
        let model = WatchModel(context: context, extras: preview.extras, sender: PreviewWatchSender()) { clock.now }
        if let coffee = model.habits.first { model.log(coffee) }
        clock.now = now.addingTimeInterval(60)
        return model
    }

    @MainActor private static func eight() -> WatchModel {
        let names = ["Coffee", "Wine", "Vape", "Late snacks", "Cola", "Beer", "Chocolate", "Doomscrolling", "Tea"]
        let styles = ["filled", "filled", "filled", "filled", "filled", "ring", "ring", "dotted", "ring"]
        let habits = names.enumerated().map { index, name in
            WatchContext.Habit(
                id: "h\(index)", name: name, unitOne: "time", unitOther: "times", slot: Int32(index), style: styles[index],
                today: Double(index % 4))
        }
        return WatchModel(
            context: WatchContext(uid: "preview", day: "2026-12-19", habits: habits, received: []),
            sender: PreviewWatchSender(), clock: { now })
    }

    private final class Clock: @unchecked Sendable {
        var now: Date
        init(_ now: Date) { self.now = now }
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

/// The complication in its three iPhone-drawable families, the Log control and the Smart Stack card. The corner
/// family is watchOS only.
private struct WatchFaces: View {
    let model: WatchModel

    var body: some View {
        let habit = model.signedIn ? model.habits.first : nil
        let entry = WatchContextEntry(
            date: model.clock(), context: model.context, extras: model.extras, habit: habit)
        VStack(alignment: .leading, spacing: Space.s) {
            HabitComplicationView(entry: entry, family: .accessoryRectangular).frame(height: 50)
            HStack(spacing: Space.s) {
                HabitComplicationView(entry: entry, family: .accessoryCircular).frame(width: 50, height: 50)
                WatchLogControlLabel(name: habit?.name)
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, Space.s)
                    .frame(height: 44)
                    .background(Color.white.opacity(0.18), in: Capsule())
            }
            HabitComplicationView(entry: entry, family: .accessoryInline).font(.system(size: 15, weight: .semibold))
            CheckInRelevantView()
                .padding(Space.s)
                .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
        }
        .dressed(Theme.named(model.extras.theme))
        .padding(Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }
}
