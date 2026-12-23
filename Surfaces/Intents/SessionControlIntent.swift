import AppIntents

enum SessionControl: String { case done, next, pause, resume }

/// The Lock Screen player's buttons. It runs in the app's process, which holds the session.
struct SessionControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Control the session"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background

    /// `SessionControl`'s name. An enum parameter reaches the app from the widget's process with no value, and iOS then
    /// drops the press.
    @Parameter(title: "Button") var control: String

    init() {}
    init(_ control: SessionControl) { self.control = control.rawValue }

    func perform() async throws -> some IntentResult {
        if let control = SessionControl(rawValue: control) { await IntentBridge.session?(control) }
        return .result()
    }
}
