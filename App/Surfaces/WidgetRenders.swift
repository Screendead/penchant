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
        let now = SurfacePreview.now
        var asking = SurfacePreview.state(justLogged: true)
        asking.lastLog?.at = now.timeIntervalSince1970 - 60
        let terminal = SurfacePreview.state(theme: Theme.terminal.id, justLogged: true)
        return [
            RenderCase("widget-log-small", size: small) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), size: .small, now: now) }
            },
            RenderCase("widget-log-small-undo", size: small) { _ in
                WidgetFrame {
                    LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(justLogged: true), size: .small, now: now)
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
            RenderCase("widget-next-small-empty", size: small) { _ in
                WidgetFrame { NextWidgetView(state: SurfaceState(), size: .small, now: now) }
            },
            RenderCase("widget-next-lock", size: lock) { _ in
                NextWidgetView(state: SurfacePreview.state(), size: .lock, now: now).padding(Space.xxs)
            },
        ]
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
