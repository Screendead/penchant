import Kit
import SwiftUI

@main
struct PenchantApp: App {
    @State private var app: AppModel?

    init() {
        Fonts.register(in: .main)
        // Under the render tests the app is only a host: no backend, no window content.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        _app = State(initialValue: LiveBackend.emulators().map { AppModel(backend: $0, services: .live) })
    }

    var body: some Scene {
        WindowGroup {
            if let app {
                RootView().environment(app).environment(app.navigator).themed().task { app.start() }
            }
        }
    }
}
