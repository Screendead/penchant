import Kit
import Store
import SwiftUI

/// Restore from a backup: the account is empty, pick the file, when it was made, the recovery key, what it holds,
/// confirm, progress.
struct RestoreFlow: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @State private var step: RestoreStep
    @State private var picking = false
    @State private var keyText = ""
    @State private var problem: String?
    /// Came past "This account already has a journal" to finish a restore that stopped.
    @State private var finishing = false

    init(start: RestoreStep = .checking) { _step = State(initialValue: start) }

    var body: some View {
        FlowSteps(step, id: step.page, content: page).task(id: step == .checking) {
            guard step == .checking, let backups = journal.backups else { return }
            switch await backups.accountIsEmpty() {
            case .success(true): step = .pick
            case .success(false): step = .notEmpty
            case .failure(.offline): step = .offline
            case .failure: step = .unchecked
            }
        }
    }

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    @ViewBuilder private func page(_ step: RestoreStep) -> some View {
        switch step {
        case .checking:
            FlowPage("Restore from a backup", centered: true, leave: close) {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity)
            }
        case .offline:
            FlowPage(
                "You're offline", lead: "Connect, then try again.", centered: true, leave: close,
                primary: FlowAction("Try again") { self.step = .checking })
        case .unchecked:
            FlowPage(
                "Your account couldn't be read", centered: true, leave: close,
                primary: FlowAction("Try again") { self.step = .checking })
        case .notEmpty:
            FlowPage(
                "This account already has a journal", centered: true, leave: close,
                primary: FlowAction("Finish a stopped restore") {
                    finishing = true
                    self.step = .pick
                })
        case .pick:
            FlowPage(
                "Choose the backup file", page: 0, of: 4, leave: close,
                primary: FlowAction("Choose file") { picking = true }
            ) {
                if let problem { Text(problem).type(TypeScale.body, .danger) }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: BackupDocument.readableContentTypes) { result in
                guard case .success(let url) = result else { return }
                read(url)
            }
        case .key(let file, let header):
            FlowPage(
                "Type the recovery key", eyebrow: BackupWords.made(Date(timeIntervalSince1970: Double(header.createdAtMs) / 1000)),
                page: 1, of: 4, back: { self.step = .pick }, leave: close,
                primary: FlowAction("Open", enabled: !keyText.isEmpty) { open(file) }
            ) {
                VStack(alignment: .leading, spacing: Space.s) {
                    KitField("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX", text: $keyText, kind: .code).startsTyping()
                    if let problem { Text(problem).type(TypeScale.body, .danger) }
                }
            }
        case .confirm(let backup):
            let blocked = BackupRestore.unsupported(backup)
            FlowPage(
                blocked.isEmpty ? "Restore this?" : "This file can't be restored here yet",
                page: 2, of: 4, back: { self.step = .pick }, leave: close,
                primary: blocked.isEmpty ? FlowAction("Restore") { run(backup) } : nil
            ) {
                VStack(alignment: .leading, spacing: Space.m) {
                    Text(BackupWords.counts(Self.counts(backup))).type(TypeScale.bodyL)
                    if !blocked.isEmpty {
                        Text("It holds \(blocked.map { BackupWords.noun($0, 2) }.formatted(.list(type: .and))), which this version can't restore yet.")
                            .type(TypeScale.body, .muted)
                    }
                }
            }
        case .running(let done, let total):
            FlowPage("Restoring", page: 3, of: 4) {
                VStack(alignment: .leading, spacing: Space.s) {
                    RestoreBar(fraction: Double(done) / Double(max(total, 1)))
                    Text("\(done.formatted()) of \(total.formatted())").type(TypeScale.body, .muted).monospacedDigit()
                }
            }
        case .finished(let restored, let skipped):
            FlowPage(
                "Restored", centered: true,
                primary: FlowAction("Done") { navigator.endFlow() }
            ) {
                VStack(spacing: Space.s) {
                    Text(restored == 1 ? "1 record" : "\(restored.formatted()) records").type(TypeScale.bodyL)
                    ForEach(skipped.sorted { $0.key < $1.key }, id: \.key) { reason, n in
                        Text(
                            reason == RestoreEvent.trimmedKey
                                ? "\(n.formatted()) restored without fields this version no longer uses"
                                : "\(n.formatted()) left out \(reason)"
                        )
                        .type(TypeScale.body, .muted).multilineTextAlignment(.center)
                    }
                }
            }
        case .failed(.offline):
            FlowPage(
                "The restore stopped", lead: "Connect, then choose the same file.", centered: true,
                leave: close)
        case .failed:
            FlowPage(
                "The restore stopped", lead: finishing ? "This account holds records that aren't from this file." : nil,
                centered: true, leave: close)
        }
    }

    private func read(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let file = try? Data(contentsOf: url) else {
            problem = "That file couldn't be read."
            return
        }
        do {
            let header = try BackupFile.readHeader(file)
            problem = nil
            step = .key(file, header)
        } catch {
            problem = Self.words(error)
        }
    }

    private func open(_ file: Data) {
        let parsed = RecoveryKeyText.parse(keyText)
        guard case .ok(let bytes) = parsed, let key = try? RecoveryKey(bytes) else {
            problem = "That isn't a recovery key. Check it and try again."
            return
        }
        do {
            let backup = try BackupFile.open(file, recoveryKey: key)
            problem = nil
            step = .confirm(backup)
        } catch {
            problem = Self.words(error)
        }
    }

    private func run(_ backup: OpenedBackup) {
        guard let backups = journal.backups else { return }
        step = .running(done: 0, total: Self.counts(backup).reduce(0) { $0 + $1.documents })
        Task {
            for await event in backups.restore(backup) {
                switch event {
                case .progress(let done, let total): step = .running(done: done, total: total)
                case .finished(let restored, let skipped): step = .finished(restored: restored, skipped: skipped)
                case .failed(let why): step = .failed(why)
                }
            }
        }
    }

    static func counts(_ backup: OpenedBackup) -> [BackupCount] {
        (backup.collections + backup.more).map { BackupCount(collection: $0.name, documents: $0.documents.count) }
    }

    static func words(_ failure: BackupFailure) -> String {
        switch failure {
        case .notABackup: "That isn't a Penchant backup."
        case .newerFormat: "That backup was saved by a newer version of Penchant. Update, then try again."
        case .incomplete: "That file is incomplete. Copy it again and retry."
        case .damaged: "That file is damaged."
        case .wrongRecoveryKey: "That recovery key doesn't open this backup."
        case .keyMismatch, .modified: "That file has been changed since it was saved."
        }
    }
}

enum RestoreStep: Equatable {
    case checking, offline, unchecked, notEmpty, pick
    case key(Data, BackupHeader)
    case confirm(OpenedBackup)
    case running(done: Int, total: Int)
    case finished(restored: Int, skipped: [String: Int])
    case failed(BackupProblem)

    fileprivate var page: Int {
        switch self {
        case .checking: 0
        case .offline, .unchecked: 1
        case .notEmpty: 2
        case .pick: 3
        case .key: 4
        case .confirm: 5
        case .running: 6
        case .finished: 7
        case .failed: 8
        }
    }

    static func == (a: RestoreStep, b: RestoreStep) -> Bool {
        switch (a, b) {
        case (.checking, .checking), (.offline, .offline), (.unchecked, .unchecked), (.notEmpty, .notEmpty), (.pick, .pick): true
        case (.failed(let x), .failed(let y)): x == y
        case (.key(let x, _), .key(let y, _)): x == y
        case (.confirm(let x), .confirm(let y)): x.payload == y.payload
        case (.running(let a1, let b1), .running(let a2, let b2)): a1 == a2 && b1 == b2
        case (.finished(let r1, let s1), .finished(let r2, let s2)): r1 == r2 && s1 == s2
        default: false
        }
    }
}

/// Drawn, not a ProgressView: the render run's snapshot cannot draw UIKit-backed views.
struct RestoreBar: View {
    let fraction: Double
    @Environment(\.look) private var look

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(look.palette.line.color)
                Capsule().fill(look.palette.text.color).frame(width: g.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}
