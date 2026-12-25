import Kit
import SwiftUI

@main
struct PenchantApp: App {
    @State private var app: AppModel?

    init() {
        Fonts.register(in: .main)
        Themes.register()
        // Under the render tests the app is only a host: no backend, no window content.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        #if DEBUG
            guard LatencyHarness.theme == nil else { return }
        #endif
        PlainFiles.clear()
        let app = LiveBackend.forThisBuild().map { AppModel(backend: $0, services: .live, clock: Self.clock) }
        _app = State(initialValue: app)
        // Here, not in the window's task: an intent may launch the process with no window.
        if let app { SurfaceHost.shared.attach(app) }
    }

    private static var clock: @Sendable () -> Date {
        #if DEBUG
            // Opens the app on a later day, to see what waits for one: a week's grade, a check-in coming due.
            if let ahead = ProcessInfo.processInfo.environment["PENCHANT_CLOCK_AHEAD"].flatMap(TimeInterval.init) {
                return { Date().addingTimeInterval(ahead) }
            }
        #endif
        return Date.init
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
                if let theme = LatencyHarness.theme { LatencyHarness.Root(theme: theme) }
            #endif
            if let app {
                RootView().environment(app).environment(app.navigator).themed().task { app.start() }
                    #if DEBUG
                        .background { if LatencyHarness.probesLiveApp { LatencyHarness.WindowHook() } }
                    #endif
            }
        }
    }
}
