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
            RowGroup {
                ValueRow("Version", value: version)
                LinkRow("Licences") { navigator.open(.settingsLicences) }
                LinkRow("Diagnostics") { navigator.open(.settingsDiagnostics) }
            }
        }
    }
}

/// A page one step inside About: Back to About (or `back`), the page's name, then its content.
struct AboutPage<Content: View>: View {
    let title: String
    var eyebrow = "About"
    var back: (() -> Void)?
    @ViewBuilder let content: Content
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page(eyebrow, back: { if let back { back() } else { navigator.back() } }) {
            Text(title).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// Licences: each bundled licence by what it covers, and its full text one tap in.
struct LicencesScreen: View {
    var licences = Licences.all
    @State private var open: Licences.Licence?

    var body: some View {
        if let open {
            AboutPage(title: open.name, eyebrow: "Licences", back: { self.open = nil }) {
                Text(open.text)
                    .type(TypeScale.monoS, .muted)
                    .textSelection(.enabled)
                    .padding(.top, RowGroup<EmptyView>.gap)
            }
        } else {
            AboutPage(title: "Licences") {
                RowGroup {
                    ForEach(licences, id: \.name) { licence in
                        LinkRow(licence.name, value: licence.kind) { open = licence }
                    }
                }
            }
        }
    }
}

/// What the app ships under someone else's licence: the `.licence` files in the bundle, one per font family and per
/// Swift package the app links, each the licence's own text. The name is the file's.
enum Licences {
    struct Licence: Equatable, Sendable {
        let name: String
        /// "SIL Open Font License 1.1", "Apache 2.0".
        let kind: String
        let text: String
    }

    static let fileExtension = "licence"

    static var all: [Licence] { load(Bundle.main.urls(forResourcesWithExtension: fileExtension, subdirectory: nil) ?? []) }

    /// The fonts first, then the packages by name.
    static func load(_ urls: [URL]) -> [Licence] {
        let read: [Licence] = urls.compactMap { url in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return Licence(name: url.deletingPathExtension().lastPathComponent, kind: kind(of: text), text: text)
        }
        return read.sorted { a, b in
            let fontA = a.kind.hasPrefix("SIL")
            let fontB = b.kind.hasPrefix("SIL")
            if fontA != fontB { return fontA }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    /// Which licence a text is, from its own words.
    static func kind(of text: String) -> String {
        let head = text.prefix(1200).lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if head.contains("sil open font license") { return "SIL Open Font License 1.1" }
        if head.contains("apache license") && head.contains("version 2.0") { return "Apache 2.0" }
        if head.contains("permission is hereby granted, free of charge") { return "MIT" }
        if head.contains("provided 'as-is', without any express or implied warranty") { return "zlib" }
        if head.contains("redistribution and use in source and binary forms") {
            return head.contains("neither the name") ? "BSD 3-Clause" : "BSD 2-Clause"
        }
        return "Licence"
    }
}

/// Diagnostics: Send a debug bundle, then "What happened recently", newest first, filterable by area.
struct DiagnosticsScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.diagnostics) private var diagnostics
    @State private var events: [DiagEvent] = []
    @State private var area: DiagArea?
    @State private var areas: [DiagArea] = []
    @State private var findings = false
    let timeZone: TimeZone
    let now: () -> Date

    init(area: DiagArea? = nil, timeZone: TimeZone = .current, now: @escaping () -> Date = Date.init) {
        _area = State(initialValue: area)
        self.timeZone = timeZone
        self.now = now
    }

    var body: some View {
        if findings { FindingsPreview { findings = false } } else { page }
    }

    private var page: some View {
        AboutPage(title: "Diagnostics") {
            RowGroup {
                LinkRow("Send a debug bundle") { navigator.start(.debugBundle) }
                LinkRow("What goes with what", value: "Preview") { findings = true }
            }
            RowGroup("What happened recently") {
                if areas.count > 1 {
                    AreaFilter(areas: areas, chosen: $area).padding(.vertical, Space.xs)
                }
            }
            if events.isEmpty {
                Text("Nothing yet").type(TypeScale.body, .muted).padding(.top, Space.s)
            } else {
                let shownAt = now()
                LazyVStack(spacing: 0) {
                    ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                        EventRow(event: event, time: DiagnosticsWords.time(event.at, now: shownAt, timeZone: timeZone))
                    }
                }
            }
        }
        .task(id: area) {
            let all = await diagnostics.recent(area: nil)
            areas = DiagArea.allCases.filter { a in all.contains { $0.code.area == a } }
            events = area == nil ? all : await diagnostics.recent(area: area)
        }
    }
}

/// All, then each area the log holds, as capsules in a row that scrolls.
private struct AreaFilter: View {
    let areas: [DiagArea]
    @Binding var chosen: DiagArea?
    @Environment(\.look) private var look

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    pill("All", on: chosen == nil) { chosen = nil }
                    ForEach(areas, id: \.self) { a in
                        pill(DiagnosticsWords.area(a), on: chosen == a) { chosen = a }.id(a)
                    }
                }
            }
            .scrollClipDisabled()
            .onAppear { if let chosen { reader.scrollTo(chosen, anchor: .center) } }
        }
    }

    private func pill(_ words: String, on: Bool, action: @escaping () -> Void) -> some View {
        let fill: Color = on ? look.palette.accent.color : look.palette.surface.color
        let edge: Color = on ? look.palette.accent.color : look.palette.line.color
        return Button(action: action) {
            Text(words)
                .type(TypeScale.label, on ? .onAccent : .text)
                .padding(.horizontal, Space.m)
                .frame(minHeight: Sizes.hitTarget)
                .background(fill, in: Capsule())
                .overlay(Capsule().strokeBorder(edge, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One event: its time, what happened in words, and what it carried in the mono face.
private struct EventRow: View {
    let event: DiagEvent
    let time: String
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            AdaptiveRow(spacing: Space.s) {
                Text(time).type(TypeScale.monoM, .muted)
                Text(DiagnosticsWords.what(event.code)).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            if let carried = DiagnosticsWords.carried(event.values) {
                Text(carried).type(TypeScale.monoS, .muted).multilineTextAlignment(.leading)
            }
        }
        .padding(.vertical, Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

enum DiagnosticsWords {
    /// "09:12" today, "Yesterday 22:40", else "3 Dec 18:05".
    static func time(_ date: Date, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        let clock = f.string(from: date)
        if calendar.isDate(date, inSameDayAs: now) { return clock }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "Yesterday \(clock)"
        }
        f.dateFormat = "d MMM HH:mm"
        return f.string(from: date)
    }

    static func area(_ area: DiagArea) -> String {
        switch area {
        case .watch: "Watch"
        case .health: "Health"
        case .scheduler: "Workout schedule"
        case .claude: "Claude"
        case .coach: "Coach"
        case .writes: "Saving"
        case .sync: "Sync"
        case .sealing: "Encryption"
        case .insights: "Insights"
        case .account: "Account"
        case .export: "Export"
        case .appLock: "App lock"
        }
    }

    static func what(_ code: DiagCode) -> String {
        switch code {
        case .watchStartAsked: "Asked the Watch to start"
        case .watchStarted: "Watch started"
        case .watchStartRefused: "Watch wouldn't start"
        case .watchStartTimeout: "Watch didn't answer"
        case .watchFailed: "Watch workout failed"
        case .watchState: "Watch workout changed"
        case .watchEnd: "Watch workout ended"
        case .healthSync: "Read from Health"
        case .healthSyncFailed: "Couldn't read from Health"
        case .healthUnavailable: "Health not available"
        case .schedulerResult: "Workouts sent to the Watch"
        case .schedulerError: "Couldn't send workouts to the Watch"
        case .claudeCall: "Asked Claude"
        case .claudeCallFailed: "Claude didn't answer"
        case .coachTurnFailed: "Coach reply failed"
        case .coachReplyRefused: "Coach reply refused"
        case .coachActionRefused: "Coach change refused"
        case .coachOpen: "Coach opened"
        case .coachStateWrite: "Coach plan saved"
        case .writeRejected: "Change refused by the server"
        case .writeHeldRefused: "Held change refused"
        case .readFailed: "Couldn't read from the server"
        case .sealedOpenFailed: "Couldn't open an entry"
        case .sealedFileUnreadable: "Couldn't open a file on this phone"
        case .insightsStage: "Insights step"
        case .signedOut: "Signed out"
        case .eraseStarted: "Delete account started"
        case .eraseStep: "Delete account step"
        case .eraseStopped: "Delete account stopped"
        case .exportStarted: "Export started"
        case .exportFinished: "Export ready"
        case .exportFailed: "Export failed"
        case .appLockAsked: "App lock asked"
        case .appLockRefused: "App lock refused"
        case .appLockTurnedItselfOff: "App lock turned off"
        }
    }

    /// `collection activities · code permission-denied · 840 ms`; nil when the event carried nothing.
    static func carried(_ values: [String: DiagValue]) -> String? {
        guard !values.isEmpty else { return nil }
        return values.keys.sorted().map { key in
            let value = values[key]!
            if key == "ms", case .milliseconds = value { return words(value) }
            return "\(key) \(words(value))"
        }.joined(separator: " · ")
    }

    static func words(_ value: DiagValue) -> String {
        switch value {
        case .bool(let b): b ? "yes" : "no"
        case .int(let n): "\(n)"
        case .number(let d): d.formatted(.number.precision(.fractionLength(0...2)))
        case .milliseconds(let ms): "\(ms) ms"
        case .id(let s), .reason(let s): s
        }
    }

    static let fullWarning = "Everything, unencrypted, for your own Mac"
}

/// Send a debug bundle: State only, or Full behind its warning; then the share sheet, and the bundle is deleted from
/// this phone once the sheet answers. A coach card offers State only (`diagnostics.bundle`); Full is this flow's own
/// choice and nothing else's.
struct DebugBundleFlow: View {
    enum Step: Hashable {
        case choose, fullWarning, making(DiagScope), failed(DiagScope)
    }

    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.diagnostics) private var diagnostics
    @State private var step: Step

    init(step: Step = .choose) { _step = State(initialValue: step) }

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View { FlowSteps(step, content: page) }

    @ViewBuilder private func page(_ step: Step) -> some View {
        switch step {
        case .choose:
            FlowPage("Send a debug bundle", page: 0, of: 2, leave: close) {
                VStack(spacing: ChoiceRow.gap) {
                    ChoiceRow("State only") { make(.state) }
                    ChoiceRow("Full") { self.step = .fullWarning }
                }
            }
        case .fullWarning:
            FlowPage(
                DiagnosticsWords.fullWarning, page: 1, of: 2, back: { self.step = .choose }, leave: close,
                primary: FlowAction("Make the full bundle") { make(.full) })
        case .making:
            FlowPage("Making the bundle", page: 1, of: 2, leave: close) {
                ProgressView().padding(.top, Space.xl)
            }
        case .failed(let scope):
            FlowPage(
                "Couldn't make the bundle", page: 1, of: 2, back: { self.step = .choose }, leave: close,
                primary: FlowAction("Try again") { make(scope) })
        }
    }

    private func make(_ scope: DiagScope) {
        step = .making(scope)
        Task {
            guard let url = await diagnostics.bundle(scope, journal: journal) else {
                step = .failed(scope)
                return
            }
            ShareSheet.present(url) {
                Task {
                    await diagnostics.discard(url)
                    navigator.endFlow()
                }
            }
        }
    }
}
