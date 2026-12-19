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
            RenderCase("watch-train-list", size: size) { _ in WatchFrame(model: .preview(), train: train(), page: .train) },
            RenderCase("watch-train-empty", size: size) { _ in
                WatchFrame(model: .preview(), train: train(sessions: []), page: .train)
            },
            RenderCase("watch-train-health", size: size) { _ in
                WatchFrame(model: .preview(), train: train(problem: .health), page: .train)
            },
            RenderCase("watch-train-running", size: size) { _ in WatchFrame(model: .preview(), train: running(.timed)) },
            RenderCase("watch-train-set", size: size) { _ in WatchFrame(model: .preview(), train: running(.set)) },
            RenderCase("watch-train-paused", size: size) { _ in WatchFrame(model: .preview(), train: running(.paused)) },
            RenderCase("watch-train-starting", size: size) { _ in WatchFrame(model: .preview(), train: running(.starting)) },
            RenderCase("watch-train-stop", size: size) { _ in WatchFrame(model: .preview(), train: running(.stop)) },
            RenderCase("watch-train-saved", size: size) { _ in WatchFrame(model: .preview(), train: summary(.saved)) },
            RenderCase("watch-train-short", size: size) { _ in WatchFrame(model: .preview(), train: summary(.short)) },
            RenderCase("watch-faces", size: size) { _ in WatchFaces(model: .preview()) },
            RenderCase("watch-faces-terminal", size: size) { _ in WatchFaces(model: .preview(theme: Theme.terminal.id)) },
            RenderCase("watch-faces-signed-out", size: size) { _ in
                WatchFaces(model: WatchModel(context: .signedOut(day: "2026-12-19"), sender: PreviewWatchSender()))
            },
        ]
    }

    private static let now = Date(timeIntervalSince1970: 1_797_674_400)

    private static let sessions = [
        TrainToday.Session(
            id: "s1", title: "Brisk walk", kind: "walk", activity: "walking", minutes: 30, at: 7 * 60 + 30, stop: 165),
        TrainToday.Session(id: "s2", title: "Strength A", kind: "strength", activity: nil, minutes: 40, at: 18 * 60, stop: nil),
    ]

    @MainActor private static func train(
        sessions: [TrainToday.Session] = sessions, problem: WatchTrainModel.Problem? = nil
    ) -> WatchTrainModel {
        let model = WatchTrainModel(today: TrainToday(day: "2026-12-19", max: 185, sessions: sessions)) { now }
        model.problem = problem
        return model
    }

    private enum Moment { case timed, set, paused, starting, stop }

    @MainActor private static func running(_ moment: Moment) -> WatchTrainModel {
        let model = train()
        var face = TrainFace(
            phase: .running, title: "Brisk walk", kind: "walk", started: now.addingTimeInterval(-754), bpm: 128,
            kcal: 61, max: 185, ceiling: 165, linked: true)
        switch moment {
        case .timed:
            face.cue = TrainCue.make(
                n: 1, title: "Brisk walk", label: "Interval 2 of 4", endsAtMs: Int64((now.timeIntervalSince1970 + 107) * 1000),
                totalSeconds: 180, bpmLow: 110, bpmHigh: 140, next: "Easy walk", step: "3.0")
        case .set:
            face.title = "Strength A"
            face.kind = "strength"
            face.bpm = 104
            face.cue = TrainCue.make(n: 1, title: "Goblet squat", label: "12 reps · 16 kg", set: 2, sets: 3, next: "Rest", step: "4.1")
        case .paused:
            face.phase = .paused
            face.held = 754
            face.cue = TrainCue.make(n: 1, title: "Brisk walk", secondsLeft: 107, totalSeconds: 180, next: "Easy walk", paused: true, step: "3.0")
        case .starting:
            face = TrainFace(phase: .starting, title: "Brisk walk", kind: "walk", max: 185, ceiling: 165)
        case .stop:
            face.bpm = 168
            face.stopped = 167
        }
        model.face = face
        return model
    }

    @MainActor private static func summary(_ outcome: TrainSummary.Outcome) -> WatchTrainModel {
        let model = train()
        model.summary = TrainSummary(
            title: "Brisk walk", outcome: outcome, seconds: outcome == .short ? 42 : 1_812, avg: outcome == .short ? nil : 131,
            peak: outcome == .short ? nil : 152, kcal: outcome == .short ? nil : 164)
        return model
    }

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
    var train = WatchTrainModel()
    var page = WatchRoot.Page.habits

    var body: some View {
        WatchRoot(page: page)
            .environment(model)
            .environment(train)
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
