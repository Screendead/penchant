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
        let app = LiveBackend.forThisBuild().map { AppModel(backend: $0, services: .live) }
        _app = State(initialValue: app)
        // Here, not in the window's task: an intent may launch the process with no window.
        if let app { SurfaceHost.shared.attach(app) }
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
