import Kit
import SwiftUI

/// Terminal's contact sheet: the main screens, three moments mid-play, the Watch and the widget faces.
enum TerminalRenders {
    /// The beam at one o'clock, between refresh bands.
    static let time: TimeInterval = 5.5

    @MainActor static var cases: [RenderCase] {
        let today = { @MainActor in Placed(.today) { RootView() } }
        let screens: [RenderCase] = [
            RenderCase("terminal-today", theme: .terminal, time: time) { _ in today() },
            RenderCase("terminal-coach", theme: .terminal, time: time) { _ in RootView() },
            RenderCase("terminal-flow-page", theme: .terminal, time: time) { _ in SpineRenders.flowPage },
            RenderCase("terminal-moment-launch", theme: .terminal, time: time) { _ in
                today().skinMoment(.launch, progress: 0.6)
            },
            RenderCase("terminal-moment-theme", theme: .terminal, time: time) { _ in
                today().skinMoment(.themeChosen, progress: 0.4)
            },
            RenderCase("terminal-moment-saved", theme: .terminal, time: time) { _ in
                today().skinMoment(.entrySaved, progress: 0.35)
            },
        ]
        let borrowed =
            again(CoachRenders.cases, ["coach-saved", "coach-blocks-a"]) + again(LogRenders.cases, ["log", "log-habit-wine"])
            + again(NeedsRenders.cases, ["needs"]) + again(CheckInRenders.cases, ["check-in"])
            + again(SettingsRenders.cases, ["settings", "settings-appearance"])
        return screens + borrowed + watch + widgets
    }

    /// Other pieces' screens, drawn again in Terminal.
    @MainActor private static func again(_ cases: [RenderCase], _ names: [String]) -> [RenderCase] {
        cases.filter { names.contains($0.name) }.map { c in
            RenderCase(
                "terminal-" + c.name, seed: c.seed, phase: c.phase, theme: .terminal, size: c.size, time: time,
                prepare: c.prepare
            ) { journal in c.view(journal) }
        }
    }

    @MainActor private static var watch: [RenderCase] {
        [
            RenderCase("terminal-watch-habits", theme: .terminal, size: WatchRenders.size) { _ in
                WatchFrame(model: .preview(theme: Theme.terminal.id))
            },
            RenderCase("terminal-watch-check-in", theme: .terminal, size: WatchRenders.size) { _ in
                WatchFrame(model: .preview(checkIn: true, theme: Theme.terminal.id))
            },
        ]
    }

    @MainActor private static var widgets: [RenderCase] {
        let snapshot = SurfacePreview.snapshot
        let now = SurfacePreview.now
        let id = Theme.terminal.id
        return [
            RenderCase("terminal-widget-log-small", theme: .terminal, size: WidgetRenders.small) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(theme: id), size: .small, now: now) }
            },
            RenderCase("terminal-widget-log-medium", theme: .terminal, size: WidgetRenders.medium) { _ in
                WidgetFrame {
                    LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(theme: id, justLogged: true), size: .medium, now: now)
                }
            },
            RenderCase("terminal-widget-log-large", theme: .terminal, size: WidgetRenders.large) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(theme: id), size: .large, now: now) }
            },
            RenderCase("terminal-widget-next-small", theme: .terminal, size: WidgetRenders.small) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(theme: id), size: .small, now: now) }
            },
            RenderCase("terminal-widget-next-medium", theme: .terminal, size: WidgetRenders.medium) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(theme: id), size: .medium, now: now) }
            },
        ]
    }
}
