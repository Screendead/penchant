import Store
import SwiftUI

enum AboutRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("settings-about") { _ in AboutSettingsScreen() },
            RenderCase("settings-licences") { _ in LicencesScreen() },
            RenderCase("settings-diagnostics") { _ in diagnostics(area: nil) },
            RenderCase("settings-diagnostics-filtered") { _ in diagnostics(area: .coach) },
            RenderCase("debug-bundle") { _ in DebugBundleFlow() },
            RenderCase("debug-bundle-full-warning") { _ in DebugBundleFlow(step: .fullWarning) },
        ]
    }

    @MainActor static func diagnostics(area: DiagArea?) -> some View {
        DiagnosticsScreen(area: area, timeZone: london, now: { at })
            .environment(\.diagnostics, PreviewDiagnostics(events: log))
    }

    static let london = TimeZone(identifier: "Europe/London")!
    static let at = PreviewDiagnostics.at

    /// A day of a phone's log, newest first as the page shows it.
    static let log: [DiagEvent] = [
        event(-60, .writeRejected, ["collection": .reason("activities"), "code": .reason("permission-denied")]),
        event(-340, .coachTurnFailed, ["reason": .reason("offline"), "ms": .milliseconds(8012)]),
        event(-360, .claudeCallFailed, ["function": .reason("coachTurn"), "code": .reason("unavailable")]),
        event(-2400, .coachOpen, ["ms": .milliseconds(412)]),
        event(-4200, .healthSync, ["days": .int(7), "ms": .milliseconds(1830)]),
        event(-9000, .claudeCall, ["function": .reason("coachTurn"), "ms": .milliseconds(5210)]),
        event(-86_400 - 3600, .sealedOpenFailed, ["collection": .reason("urges")]),
        event(-86_400 - 7200, .watchStartTimeout, ["ms": .milliseconds(15000)]),
    ]

    static func event(_ offset: TimeInterval, _ code: DiagCode, _ values: [String: DiagValue]) -> DiagEvent {
        DiagEvent(at: at.addingTimeInterval(offset), code: code, values: values)
    }
}
