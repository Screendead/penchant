import Kit
import SwiftUI
import WatchConnectivity
import WatchKit
import Wire

@main
struct PenchantWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate
    @State private var model: WatchModel
    @State private var train: WatchTrainModel

    init() {
        Fonts.register(in: .main)
        let saved = WatchFiles.load()
        let model = WatchModel(context: saved.context, extras: saved.extras, sender: WatchSession.shared)
        _model = State(initialValue: model)
        let train = WatchTrainModel()
        _train = State(initialValue: train)
        WatchWorkout.shared.attach(train)
        WatchSession.shared.start(into: model)
    }

    var body: some Scene {
        WindowGroup {
            ScrollViewReader { proxy in
                WatchRoot().environment(model).environment(train)
                    .onOpenURL { url in model.focus = Self.habitID(url) }
                    .onChange(of: model.focus, initial: true) { _, id in
                        guard let id else { return }
                        withAnimation { proxy.scrollTo(id, anchor: .center) }
                        model.focus = nil
                    }
            }
        }
        // The session's delegate takes a context that wakes the app; the task holds the wake until it has.
        .backgroundTask(.watchConnectivity) {
            await Self.settle()
        }
    }

    /// The complication's `com.screendead.penchant://log/<habitId>`.
    static func habitID(_ url: URL) -> String? {
        guard url.scheme == "com.screendead.penchant", url.host() == "log" else { return nil }
        let id = url.lastPathComponent
        return id.isEmpty || id == "/" ? nil : id
    }

    /// Waits up to 5 s for WatchConnectivity to hand over what it holds.
    @MainActor static func settle() async {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        for _ in 0..<50 {
            if session.activationState == .activated && !session.hasContentPending { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
