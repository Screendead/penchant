import Kit
import SwiftUI
import Wire

/// Neon's contact sheet: every main screen in Neon, the Watch and the widget faces, and the bare ground at three
/// times for the contrast check.
enum NeonRenders {
    @MainActor static var cases: [RenderCase] {
        let snapshot = SurfacePreview.snapshot
        let now = SurfacePreview.now
        let neonState = { (logged: Bool) in SurfacePreview.state(theme: Theme.neon.id, justLogged: logged) }
        var cases = [
            RenderCase("neon-today", theme: .neon, time: 2.3) { _ in Placed(.today) { RootView() } },
            RenderCase("neon-coach", theme: .neon, time: 2.3) { _ in RootView() },
            RenderCase("neon-flow-page", theme: .neon, time: 2.3) { _ in SpineRenders.flowPage },
            RenderCase("neon-ground-a", theme: .neon, time: 0) { _ in NeonBareGround() },
            RenderCase("neon-ground-b", theme: .neon, time: 0.8) { _ in NeonBareGround() },
            RenderCase("neon-ground-c", theme: .neon, time: 7.1) { _ in NeonBareGround() },
            RenderCase("neon-watch-habits", size: WatchRenders.size) { _ in
                WatchFrame(model: .preview(theme: Theme.neon.id))
            },
            RenderCase("neon-watch-check-in", size: WatchRenders.size) { _ in
                WatchFrame(model: .preview(checkIn: true, theme: Theme.neon.id))
            },
            RenderCase("neon-widget-log-small", size: WidgetRenders.small) { _ in
                NeonWidgetFrame { LogWidgetView(snapshot: snapshot, state: neonState(false), size: .small, now: now) }
            },
            RenderCase("neon-widget-log-medium", size: WidgetRenders.medium) { _ in
                NeonWidgetFrame { LogWidgetView(snapshot: snapshot, state: neonState(true), size: .medium, now: now) }
            },
            RenderCase("neon-widget-next-small", size: WidgetRenders.small) { _ in
                NeonWidgetFrame { NextWidgetView(state: neonState(false), size: .small, now: now) }
            },
            RenderCase("neon-widget-next-medium", size: WidgetRenders.medium) { _ in
                NeonWidgetFrame { NextWidgetView(state: neonState(false), size: .medium, now: now) }
            },
        ]
        let borrowed: [(String, String)] = [
            ("neon-today-logged", "today-logged"), ("neon-coach-thread", "coach-saved"), ("neon-needs", "needs"),
            ("neon-log", "log"), ("neon-log-habit", "log-habit-wine"), ("neon-habit", "habit-wine"),
            ("neon-settings", "settings"), ("neon-appearance", "settings-appearance"), ("neon-sign-in", "sign-in"),
        ]
        let sources =
            TodayRenders.cases + CoachRenders.cases + NeedsRenders.cases + LogRenders.cases + HabitRenders.cases
            + SettingsRenders.cases + SignInRenders.cases
        for (name, source) in borrowed {
            guard let c = sources.first(where: { $0.name == source }) else { continue }
            let today = source.hasPrefix("today")
            cases.append(
                RenderCase(name, seed: c.seed, phase: c.phase, theme: .neon, time: 2.3, prepare: c.prepare) { journal in
                    if today { Placed(.today) { c.view(journal) } } else { c.view(journal) }
                })
        }
        return cases
    }
}

/// A widget face with the system's padding on Neon's surface, as the widget extension draws it.
private struct NeonWidgetFrame<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content.padding(Space.l).background(Palette.neonDark.surface.color).environment(\.colorScheme, .dark)
    }
}

/// The ground and veil alone, for measuring the brightest backdrop text can sit on.
private struct NeonBareGround: View {
    var body: some View { Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity).ground().skinVeil() }
}
