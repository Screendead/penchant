import Kit
import SwiftUI
import Wire

/// The widgets' faces at their iPhone sizes, drawn from `SurfacePreview`.
enum WidgetRenders {
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)
    static let large = CGSize(width: 364, height: 382)

    @MainActor static var cases: [RenderCase] {
        let snapshot = SurfacePreview.snapshot
        let now = SurfacePreview.now
        return [
            RenderCase("widget-log-small", size: small) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), count: 1, now: now) }
            },
            RenderCase("widget-log-medium", size: medium) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(justLogged: true), count: 3, now: now) }
            },
            RenderCase("widget-log-large", size: large) { _ in
                WidgetFrame { LogWidgetView(snapshot: snapshot, state: SurfacePreview.state(), count: 8, now: now) }
            },
            RenderCase("widget-next-small", size: small) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(), now: now) }
            },
            RenderCase("widget-next-medium-terminal", size: medium) { _ in
                WidgetFrame { NextWidgetView(state: SurfacePreview.state(theme: Theme.terminal.id), now: now) }
            },
        ]
    }
}

/// A widget's face with the system's padding, on the theme's surface.
struct WidgetFrame<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.look) private var look

    var body: some View {
        content.padding(Space.l).background(look.palette.surface.color)
    }
}
