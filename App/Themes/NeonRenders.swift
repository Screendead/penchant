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
            RenderCase("neon-coach", theme: .neon, time: 2.3) { _ in Coached { RootView() } },
            RenderCase("neon-flow-page", theme: .neon, time: 2.3) { _ in SpineRenders.flowPage },
            RenderCase("neon-ground-a", theme: .neon, time: 0) { _ in NeonBareGround() },
            RenderCase("neon-ground-b", theme: .neon, time: 0.8) { _ in NeonBareGround() },
            RenderCase("neon-ground-c", theme: .neon, time: 7.1) { _ in NeonBareGround() },
            RenderCase("neon-ground-star", theme: .neon, time: 1.053) { _ in NeonBareGround() },
            RenderCase("neon-press-flicker", theme: .neon, size: pressSize, time: 2.3) { _ in
                NeonPressStill(phase: SkinPressPhase(sinceDown: 0.02))
            },
            RenderCase("neon-press-flash", theme: .neon, size: pressSize, time: 2.3) { _ in
                NeonPressStill(phase: SkinPressPhase(sinceDown: 0.2))
            },
            RenderCase("neon-press-release", theme: .neon, size: pressSize, time: 2.3) { _ in
                NeonPressStill(phase: SkinPressPhase(sinceDown: 0.42, sinceUp: 0.2))
            },
            RenderCase("neon-press-dim", theme: .neon, size: pressSize, time: 2.3) { _ in
                NeonPressStill(phase: SkinPressPhase(sinceDown: 0.2), dim: true)
            },
            RenderCase("neon-press-reduce-motion", theme: .neon, size: pressSize, time: 2.3) { _ in
                NeonPressStill(phase: SkinPressPhase(sinceDown: 0.2), reduce: true)
            },
            RenderCase("neon-moment-saved-a", theme: .neon, time: 2.3) { _ in
                Placed(.today) { RootView() }.skinMoment(.entrySaved, progress: 0.3)
            },
            RenderCase("neon-moment-saved-b", theme: .neon, time: 2.3) { _ in
                Placed(.today) { RootView() }.skinMoment(.entrySaved, progress: 0.5)
            },
            RenderCase("neon-push", theme: .neon, time: 2.3) { _ in
                SpineRenders.flowPage.skinTransitionFrame(.pagePushed, progress: 0.45).environment(\.neonTransitionStill, true)
            },
            RenderCase("neon-pop", theme: .neon, time: 2.3) { _ in
                SpineRenders.flowPage.skinTransitionFrame(.pagePopped, progress: 0.45).environment(\.neonTransitionStill, true)
            },
            RenderCase("neon-turn", theme: .neon, time: 2.3) { _ in
                SpineRenders.flowPage.skinTransitionFrame(.pageTurned, progress: 0.4).environment(\.neonTransitionStill, true)
            },
            RenderCase("neon-turn-back", theme: .neon, time: 2.3) { _ in
                SpineRenders.flowPage.skinTransitionFrame(.pageTurnedBack, progress: 0.4)
                    .environment(\.neonTransitionStill, true)
            },
            RenderCase("neon-place-switch", theme: .neon, time: 2.3) { _ in
                Placed(.today) { RootView() }.skinTransitionFrame(.placeSwitched, progress: 0.55)
                    .environment(\.neonTransitionStill, true)
            },
            RenderCase("neon-chart", theme: .neon, size: pressSize, time: 2.3) { _ in NeonChartStill() },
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

private let pressSize = CGSize(width: 402, height: 340)

/// Kit's pressable parts at one press phase, on the ground.
private struct NeonPressStill: View {
    let phase: SkinPressPhase
    var dim = false
    var reduce = false
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: Space.xl) {
            PrimaryButton("Save") {}
            HStack(spacing: 48) {
                LogButton {}
                RoundButton("+", says: "More") {}
            }
            ChoiceRow("Wine", habitSlot: 0) {}
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ground()
        .environment(\.skinPressPhase, phase)
        .environment(
            \.look, Look(theme: look.theme, brightness: look.brightness, faces: look.faces, reduceMotion: reduce, dimFlashingLights: dim))
    }
}

/// A line over a grid in Neon's `ChartLook`.
private struct NeonChartStill: View {
    @Environment(\.look) private var look

    var body: some View {
        let chart = look.chartLook
        let pad = chart.glow + Array(repeating: SkinShadow(.clear, radius: 0), count: max(0, 1 - chart.glow.count))
        Canvas { context, size in
            var grid = Path()
            for y in stride(from: 40.0, to: size.height, by: 50) {
                grid.move(to: CGPoint(x: 24, y: y))
                grid.addLine(to: CGPoint(x: size.width - 24, y: y))
            }
            context.stroke(grid, with: .color(chart.grid), style: chart.gridStroke)
            let points = [0.3, 0.55, 0.42, 0.78, 0.6, 0.7].enumerated().map {
                CGPoint(x: 40 + Double($0.offset) * (size.width - 80) / 5, y: size.height * (1 - $0.element))
            }
            var line = Path()
            line.addLines(points)
            context.stroke(line, with: .color(chart.line), lineWidth: chart.lineWidth)
            for p in points {
                let r = chart.pointSize / 2
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(chart.line))
            }
        }
        .shadow(color: pad[0].color, radius: pad[0].radius)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ground()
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
