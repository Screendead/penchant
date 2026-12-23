import AppIntents

enum SessionControl: String, AppEnum {
    case done, next, pause, resume

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Session button"
    static let caseDisplayRepresentations: [SessionControl: DisplayRepresentation] = [
        .done: "Done", .next: "Next", .pause: "Pause", .resume: "Go on",
    ]
}

/// The Lock Screen player's buttons. It runs in the app's process, which holds the session.
struct SessionControlIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Control the session"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Button") var control: SessionControl

    init() {}
    init(_ control: SessionControl) { self.control = control }

    func perform() async throws -> some IntentResult {
        await IntentBridge.session?(control)
        return .result()
    }
}
