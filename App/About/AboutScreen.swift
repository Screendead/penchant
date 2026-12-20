import Kit
import Store
import SwiftUI

/// Settings › About: the version and build, Licences, Diagnostics.
struct AboutSettingsScreen: View {
    @Environment(Navigator.self) private var navigator

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        SettingsPage(title: "About") {
            VStack(spacing: 0) {
                LinkRow("Version", value: version, chevron: false) {}.disabled(true)
                LinkRow("Licences") { navigator.open(.settingsLicences) }
                LinkRow("Diagnostics") { navigator.open(.settingsDiagnostics) }
            }
            .padding(.top, Space.xxl)
        }
    }
}

/// A page one step inside About: Back to About, the page's name, then its content.
struct AboutPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("About", back: { navigator.back() }) {
            Text(title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// Licences: the OFL fonts travel with their licence.
struct LicencesScreen: View {
    var body: some View {
        AboutPage(title: "Licences") {
            VStack(spacing: 0) {
                ForEach(Licences.all, id: \.name) { licence in
                    LinkRow(licence.name, value: licence.kind, chevron: false) {}.disabled(true)
                }
            }
            .padding(.top, Space.xxl)
        }
    }
}

/// What the app ships under someone else's licence. The About owner fills this from the bundled licence files and
/// the Swift packages the app links.
enum Licences {
    struct Licence: Equatable, Sendable {
        let name: String
        /// "SIL Open Font License 1.1", "Apache 2.0".
        let kind: String
    }

    static let all: [Licence] = []
}

/// Diagnostics: "What happened recently", newest first, filterable by area, and Send a debug bundle.
struct DiagnosticsScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.diagnostics) private var diagnostics
    @State private var events: [DiagEvent] = []

    var body: some View {
        AboutPage(title: "Diagnostics") {
            VStack(spacing: 0) {
                LinkRow("Send a debug bundle") { navigator.start(.debugBundle) }
            }
            .padding(.top, Space.xxl)
            Text("What happened recently").type(TypeScale.label, .muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Space.xxl)
            VStack(spacing: 0) {
                ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                    LinkRow(event.code.wire, value: DiagnosticsWords.time(event.at), chevron: false) {}.disabled(true)
                }
            }
            .padding(.top, Space.s)
        }
        .task { events = await diagnostics.recent(area: nil) }
    }
}

enum DiagnosticsWords {
    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = TimeZone(identifier: "Europe/London")
        f.dateFormat = "d MMM HH:mm"
        return f.string(from: date)
    }

    static let fullWarning = "Everything, unencrypted, for your own Mac."
}

/// Send a debug bundle: State only, or Full behind its warning; then the share sheet. A coach card offers State
/// only (`diagnostics.bundle`); Full is this page's own button and nothing else's.
struct DebugBundleFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("Send a debug bundle", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("State only", selected: true) {}
                ChoiceRow("Full", selected: false) {}
            }
            .disabled(true)
        }
    }
}
