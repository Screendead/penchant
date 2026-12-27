import Engine
import Kit
import Store
import SwiftUI
import UniformTypeIdentifiers

/// Save a backup: made from the server's copy, opened again with this phone's key, then the save panel. The page
/// always says to keep the file somewhere other than this phone.
struct BackupFlow: View {
    @Environment(Navigator.self) private var navigator
    var start: BackupStep = .making

    var body: some View {
        BackupMaker(start: start, leave: { navigator.endFlow() }, saved: { navigator.endFlow() })
    }
}

/// The Needs walk-through's "Save a backup" page.
struct SaveBackupPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @State private var making = false

    var body: some View {
        if making {
            BackupMaker(start: .making, leave: done, saved: done)
        } else {
            FlowPage(
                need.title, centered: true, leave: FlowAction("Close", action: done),
                primary: FlowAction("Save one") { making = true },
                secondary: FlowAction("Not this month") {
                    journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 30)))
                    done()
                })
        }
    }
}

enum BackupStep: Equatable {
    case making
    case problem(BackupProblem)
    case ready(BackupDraft)
    case saved

    fileprivate var page: Int {
        switch self {
        case .making: 0
        case .problem: 1
        case .ready: 2
        case .saved: 3
        }
    }
}

struct BackupMaker: View {
    @State private var step: BackupStep
    let leave: () -> Void
    let saved: () -> Void
    @Environment(JournalModel.self) private var journal
    @State private var exporting = false
    @State private var saveFailed = false

    init(start: BackupStep, leave: @escaping () -> Void, saved: @escaping () -> Void) {
        _step = State(initialValue: start)
        self.leave = leave
        self.saved = saved
    }

    var body: some View {
        FlowSteps(step, id: step.page, content: page)
            .task(id: step == .making) {
                guard step == .making, let backups = journal.backups else { return }
                switch await backups.make() {
                case .success(let draft): step = .ready(draft)
                case .failure(let problem): step = .problem(problem)
                }
            }
    }

    @ViewBuilder private func page(_ step: BackupStep) -> some View {
        let close = FlowAction("Close", action: leave)
        switch step {
        case .making:
            FlowPage("Making your backup", centered: true, leave: close) {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity)
            }
        case .problem(let problem):
            FlowPage(
                Self.title(problem), lead: Self.lead(problem), centered: true, leave: close,
                primary: problem == .noRecoveryKey ? nil : FlowAction("Try again") { self.step = .making })
        case .ready(let draft):
            FlowPage(
                "Your backup is ready", eyebrow: BackupWords.made(draft.createdAt), leave: close,
                primary: FlowAction("Save") { exporting = true }
            ) {
                VStack(alignment: .leading, spacing: Space.m) {
                    Text(BackupWords.counts(draft.counts)).type(TypeScale.bodyL)
                    if let missing = BackupWords.newerOnly(draft.counts) {
                        Text("An older Penchant restores this file without \(missing).").type(TypeScale.body, .muted)
                    }
                    if let photos = BackupWords.photos(journal.coachState.album.count) { Text(photos).type(TypeScale.body, .muted) }
                    if saveFailed {
                        Text("It wasn't saved. Try again.").type(TypeScale.body, .danger)
                    }
                }
            }
            .fileExporter(
                isPresented: $exporting, document: BackupDocument(data: draft.file), contentType: BackupDocument.type,
                defaultFilename: draft.fileName
            ) { result in
                switch result {
                case .success:
                    journal.backupSaved()
                    self.step = .saved
                case .failure: saveFailed = true
                }
            }
        case .saved:
            FlowPage(
                "Backup saved", lead: "Keep a copy off this phone.", centered: true,
                primary: FlowAction("Done", action: saved))
        }
    }

    static func title(_ p: BackupProblem) -> String {
        switch p {
        case .offline: "You're offline"
        case .unsynced(let n): n == 1 ? "1 change hasn't synced" : "\(n) changes haven't synced"
        case .noRecoveryKey: "Save your recovery key first"
        case .failed: "The backup couldn't be made"
        }
    }

    static func lead(_ p: BackupProblem) -> String? {
        switch p {
        case .offline: "Connect, then try again."
        case .unsynced: "Connect, then try again."
        case .noRecoveryKey: nil
        case .failed: nil
        }
    }
}

struct BackupDocument: FileDocument {
    static let type = UTType(filenameExtension: "penchant", conformingTo: .data) ?? .data
    static var readableContentTypes: [UTType] { [type, .data] }
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum BackupWords {
    /// The old app's nouns, in its order, then this app's.
    static let nouns: [(collection: String, one: String, other: String)] = [
        ("vices", "habit", "habits"), ("activities", "entry", "entries"), ("dayNotes", "day note", "day notes"),
        ("urges", "urge", "urges"), ("checkIns", "check-in", "check-ins"), ("moods", "mood record", "mood records"),
        ("trainingProfiles", "training plan", "training plans"),
        ("trainingSessions", "training session", "training sessions"), ("coachState", "coach record", "coach records"),
        ("coachMessages", "coach message", "coach messages"), ("meals", "meal", "meals"),
        ("weighIns", "weigh-in", "weigh-ins"), ("kitchenItems", "kitchen item", "kitchen items"),
        ("mealPlans", "meal plan", "meal plans"), ("foodSpend", "food shop", "food shops"),
        ("dependents", "child", "children"), ("dayStates", "saved day", "saved days"),
        ("screenDays", "day of screen time", "days of screen time"), ("appState", "app record", "app records"),
        ("dateMarkers", "marked date", "marked dates"), ("calls", "week of guesses", "weeks of guesses"),
    ]

    static func noun(_ collection: String, _ n: Int) -> String {
        guard let w = nouns.first(where: { $0.collection == collection }) else { return collection }
        return n == 1 ? w.one : w.other
    }

    /// "3 habits, 41 entries"
    static func counts(_ counts: [BackupCount]) -> String {
        let order = nouns.map(\.collection)
        let held = counts.filter { $0.documents > 0 }.sorted {
            (order.firstIndex(of: $0.collection) ?? order.count) < (order.firstIndex(of: $1.collection) ?? order.count)
        }
        if held.isEmpty { return "Nothing yet." }
        return held.map { "\($0.documents.formatted()) \(noun($0.collection, $0.documents))" }.joined(separator: ", ")
    }

    /// What only this app restores, as "saved days"; nil when the old app restores all of it.
    static func newerOnly(_ counts: [BackupCount]) -> String? {
        let names = counts.filter { $0.documents > 0 && !BackupFile.oldAppCollections.contains($0.collection) }
            .map { noun($0.collection, 2) }
        return names.isEmpty ? nil : names.formatted(.list(type: .and))
    }

    /// The coach's photos, which no backup holds.
    static func photos(_ n: Int) -> String? {
        n == 0 ? nil : n == 1 ? "The photo you've sent your coach isn't in it." : "The \(n.formatted()) photos you've sent your coach aren't in it."
    }

    static func made(_ date: Date) -> String {
        "Made \(date.formatted(.dateTime.day().month(.wide).year())), \(date.formatted(date: .omitted, time: .shortened))"
    }
}
