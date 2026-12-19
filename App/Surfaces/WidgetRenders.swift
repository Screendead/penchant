import Kit
import SwiftUI
import Wire

/// The widgets' faces at their iPhone sizes, drawn from `SurfacePreview`.
enum WidgetRenders {
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)
    static let large = CGSize(width: 364, height: 382)
    static let lock = CGSize(width: 172, height: 76)

    @MainActor static var cases: [RenderCase] {
        let snapshot = SurfacePreview.snapshot
        let eight = eightHabits
        let now = SurfacePreview.now
        let justLogged = logged("vape", secondsAgo: 2)
        let asking = logged("vape", secondsAgo: 60)
        let terminal = logged("coffee", secondsAgo: 2, theme: Theme.terminal.id)
        return [
            RenderCase("widget-log-small", size: small) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), size: .small, now: now) }
            },
            RenderCase("widget-log-small-undo", size: small) { _ in
                WidgetFrame {
                    LogWidgetView(snapshot: snapshot, state: justLogged, size: .small, now: now)
                }
            },
            RenderCase("widget-log-medium", size: medium) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), size: .medium, now: now) }
            },
            RenderCase("widget-log-medium-asking", size: medium) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: asking, size: .medium, now: now) }
            },
            RenderCase("widget-log-large", size: large) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), size: .large, now: now) }
            },
            RenderCase("widget-log-large-eight", size: large) { _ in
                WidgetFrame { LogWidgetView(snapshot: eight, state: justLogged, size: .large, now: now) }
            },
            RenderCase("widget-log-large-terminal", theme: .terminal, size: large) { _ in
                WidgetFrame(state: terminal) { LogWidgetView(snapshot: snapshot, state: terminal, size: .large, now: now) }
            },
            RenderCase("widget-log-small-signed-out", size: small) { _ in
                WidgetFrame { LogWidgetView(snapshot: nil, state: nil, size: .small, now: now) }
            },
            RenderCase("widget-next-small", size: small) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(), size: .small, now: now) }
            },
            RenderCase("widget-next-medium", size: medium) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(), size: .medium, now: now) }
            },
            RenderCase("widget-next-medium-terminal", theme: .terminal, size: medium) { _ in
                WidgetFrame(state: terminal) { NextWidgetView(state: terminal, size: .medium, now: now) }
            },
            RenderCase("widget-next-medium-plan", size: medium) { _ in
                WidgetFrame { NextWidgetView(state: plan(checkIn: false), size: .medium, now: now) }
            },
            RenderCase("widget-next-medium-plan-check-in", size: medium) { _ in
                WidgetFrame { NextWidgetView(state: plan(checkIn: true), size: .medium, now: now) }
            },
            RenderCase("widget-next-small-upcoming", size: small) { _ in
                WidgetFrame { NextWidgetView(state: upcoming, size: .small, now: now) }
            },
            RenderCase("widget-next-small-empty", size: small) { _ in
                WidgetFrame { NextWidgetView(state: SurfaceState(), size: .small, now: now) }
            },
            RenderCase("widget-next-lock", size: lock) { _ in
                NextWidgetView(state: SurfacePreview.state(), size: .lock, now: now).padding(Space.xxs)
                    .background(WidgetGround(state: nil))
            },
        ]
    }

    /// A plan in its fourth week with two sessions still owed; the Need is the next session.
    private static func plan(checkIn: Bool) -> SurfaceState {
        var state = SurfacePreview.state()
        state.next = NextNeed(kind: "todaysSession", words: "Session today", more: 1)
        state.weekStreak = 3
        state.owed = 2
        if !checkIn { state.checkIn = nil }
        return state
    }

    /// A check-in asked for in ten minutes: no answers yet.
    private static var upcoming: SurfaceState {
        var state = SurfacePreview.state()
        let at = SurfacePreview.now.timeIntervalSince1970 + 600
        state.checkIn = DueCheckIn(id: "preview-check-in", promptedAt: at, closesAt: at + 3600)
        state.next = NextNeed(kind: "todaysSession", words: "Session today", more: 0)
        return state
    }

    private static func logged(_ habit: String, secondsAgo: Double, theme: String = Theme.paper.id) -> SurfaceState {
        var state = SurfacePreview.state(theme: theme)
        state.lastLog = LastLog(
            requestId: "AAAAAAAAAAAAAAAAAAAA", habitId: habit, at: SurfacePreview.now.timeIntervalSince1970 - secondsAgo)
        return state
    }

    /// A full large widget: eight habits, so every slot and all three shapes show.
    private static var eightHabits: WidgetSnapshot {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        let now = SurfacePreview.now
        let names = ["Vape", "Coffee", "Wine", "Beer", "Sugar", "Phone", "Snus", "Takeaway"]
        let habits = names.enumerated().map { index, name in
            WidgetSnapshot.Source(
                id: name.lowercased(), name: name, unitOne: "one", unitOther: "ones",
                createdAt: now.addingTimeInterval(Double(index) - 9e6), archived: false, locked: false)
        }
        let entries = names.enumerated().flatMap { index, name in
            (0..<(8 - index)).map {
                WidgetSnapshot.Entry(viceID: name.lowercased(), measure: 1, at: now.addingTimeInterval(Double(-600 * ($0 + 1))))
            }
        }
        return WidgetSnapshot.build(uid: "preview", habits: habits, entries: entries, today: now, calendar: calendar)
    }
}

/// A widget's face with the system's padding, on its ground.
struct WidgetFrame<Content: View>: View {
    var state: SurfaceState? = nil
    @ViewBuilder let content: Content

    var body: some View {
        content.padding(Space.m).background(WidgetGround(state: state))
    }
}
