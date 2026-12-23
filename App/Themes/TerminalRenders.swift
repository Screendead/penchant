import Charts
import Kit
import SwiftUI

/// Terminal's contact sheet: the main screens, three moments mid-play, the Watch and the widget faces.
enum TerminalRenders {
    /// The beam at one o'clock, between refresh bands, with the cursor lit.
    static let time: TimeInterval = 5.25

    @MainActor static var cases: [RenderCase] {
        let today = { @MainActor in Placed(.today) { RootView() } }
        let screens: [RenderCase] = [
            RenderCase("terminal-today", theme: .terminal, time: time) { _ in today() },
            RenderCase("terminal-coach", theme: .terminal, time: time) { _ in Coached { RootView() } },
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
            RenderCase("terminal-kit-press", theme: .terminal, time: time) { _ in TerminalKitPress() },
            RenderCase("terminal-kit-thread", theme: .terminal, time: time) { _ in TerminalKitThread() },
        ]
        let borrowed =
            again(CoachRenders.cases, ["coach-saved", "coach-blocks-a"]) + again(LogRenders.cases, ["log", "log-habit-wine"])
            + again(NeedsRenders.cases, ["needs"]) + again(CheckInRenders.cases, ["check-in"])
            + again(SettingsRenders.cases, ["settings", "settings-appearance"]) + again(WordsRenders.cases, ["words-claude-review"])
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

/// Press frames held still: the tear, the particles after a tap, a row's refresh scan, and the same press under
/// Dim Flashing Lights and Reduce Motion.
private struct TerminalKitPress: View {
    @Environment(\.look) private var look

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Text("Press").type(TypeScale.displayL)
                caption("tear, 70 ms")
                PrimaryButton("Log 2 glasses") {}.environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.07))
                caption("bits, 260 ms")
                PrimaryButton("Log 2 glasses") {}
                    .environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.26, sinceUp: 0.16))
                HStack(spacing: Space.l) {
                    Chip("wine").environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.2, sinceUp: 0.1))
                    LogButton {}.environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.05))
                }
                caption("scan, 120 ms")
                ChoiceRow("Wine", habitSlot: 0) {}.environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.12))
                caption("dim flashing lights, 70 ms")
                PrimaryButton("Log 2 glasses") {}
                    .environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.07))
                    .environment(\.look, variant(dim: true))
                caption("reduce motion, held")
                PrimaryButton("Log 2 glasses") {}
                    .environment(\.skinPressPhase, SkinPressPhase(sinceDown: 0.07))
                    .environment(\.look, variant(reduce: true))
            }
            .padding(Space.gutter)
        }
    }

    private func caption(_ words: String) -> some View { Text(words).type(TypeScale.monoS, .muted) }

    private func variant(dim: Bool = false, reduce: Bool = false) -> Look {
        Look(
            theme: look.theme, brightness: look.brightness, faces: look.faces, reduceMotion: reduce,
            dimFlashingLights: dim)
    }
}

/// The coach's thread with the spinner and status tags, a glowing heading and a chart in the theme's ChartLook.
private struct TerminalKitThread: View {
    @Environment(\.look) private var look

    var body: some View {
        let chart = look.chartLook
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Week").type(TypeScale.displayXL)
            Chart(Array([3, 5, 2, 6, 4, 7, 5].enumerated()), id: \.offset) { day, value in
                LineMark(x: .value("Day", day), y: .value("Drinks", value))
                    .interpolationMethod(chart.interpolation)
                    .symbol(chart.symbol)
                    .symbolSize(chart.pointSize * chart.pointSize)
                    .lineStyle(StrokeStyle(lineWidth: chart.lineWidth))
                    .foregroundStyle(chart.line)
            }
            .chartXAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel().font(look.font(chart.axis)).foregroundStyle(chart.axisInk)
                }
            }
            .chartYAxis {
                AxisMarks { _ in
                    AxisGridLine(stroke: chart.gridStroke).foregroundStyle(chart.grid)
                    AxisValueLabel().font(look.font(chart.axis)).foregroundStyle(chart.axisInk)
                }
            }
            .shadow(color: chart.glow.first?.color ?? .clear, radius: chart.glow.first?.radius ?? 0)
            .frame(height: 180)
            TranscriptLine("Move Thursday's run to Friday", role: .person)
            TranscriptLine("Moving it.", role: .coach)
            TranscriptLine("working", role: .working)
            TranscriptLine("run moved to Friday", role: .action, status: .ok)
            TranscriptLine("Friday is already a long day", role: .action, status: .warn)
            TranscriptLine("calendar not shared", role: .action, status: .fail)
            Spacer(minLength: 0)
        }
        .padding(Space.gutter)
    }
}
