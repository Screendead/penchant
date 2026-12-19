import Kit
import SwiftUI
import Wire

@main
struct PenchantWatchApp: App {
    @State private var model: WatchModel

    init() {
        Fonts.register(in: .main)
        let saved = WatchFiles.load()
        let model = WatchModel(context: saved.context, extras: saved.extras, sender: WatchSession.shared)
        _model = State(initialValue: model)
        WatchSession.shared.start(into: model)
    }

    var body: some Scene {
        WindowGroup {
            WatchRoot().environment(model)
        }
    }
}
