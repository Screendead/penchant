import Kit
import Store
import SwiftUI
import UIKit

/// Export my data: Start, progress in words over one bar, the share sheet, then "Saved 5 files" or "Not saved"
/// from the sheet's answer. Opened from History, from Settings › Your data, from Delete account's "Export first"
/// and from the coach's card (`export.start`, whose Start is the person's own tap).
struct ExportFlow: View {
    @Environment(Navigator.self) private var navigator
    var event: ExportEvent? = nil
    var step: ExportStep? = nil

    var body: some View {
        ExportMaker(event: event, step: step, leave: { navigator.endFlow() }, done: { _ in navigator.endFlow() })
    }
}

enum ExportStep: Equatable {
    case start
    case writing(ExportEvent)
    /// The share sheet is up over the files.
    case sharing
    /// How many files the sheet saved; nil when it saved none.
    case answered(Int?)
    case failed(ExportFailure)

    fileprivate var page: Int {
        switch self {
        case .start: 0
        case .writing: 1
        case .sharing: 2
        case .answered: 3
        case .failed: 4
        }
    }
}

/// The export's pages for any host: the flow, and Delete account's "Export first". `done` gets how many files the
/// share sheet saved, nil when it saved none; `leave` is the way out before that.
struct ExportMaker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.look) private var look
    @State private var step: ExportStep
    @State private var run = 0
    let leave: () -> Void
    let done: (Int?) -> Void

    init(event: ExportEvent? = nil, step: ExportStep? = nil, leave: @escaping () -> Void, done: @escaping (Int?) -> Void) {
        _step = State(initialValue: step ?? event.map(ExportStep.writing) ?? .start)
        self.leave = leave
        self.done = done
    }

    var body: some View {
        FlowSteps(step, id: step.page, content: page).task(id: run) {
            guard run > 0 else { return }
            await export()
        }
    }

    @ViewBuilder private func page(_ step: ExportStep) -> some View {
        switch step {
        case .start:
            FlowPage(
                "Export my data", centered: true, leave: FlowAction("Close", action: leave),
                primary: FlowAction("Start") { begin() })
        case .writing(let event):
            FlowPage(ExportWords.line(event) ?? "Writing your files", centered: true, leave: FlowAction("Cancel", action: cancel)) {
                ProgressView(value: ExportWords.fraction(event))
                    .tint(look.palette.accent.color)
                    .frame(maxWidth: 240)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        case .sharing:
            FlowPage("Your files are ready", centered: true)
        case .answered(let files):
            if let files {
                FlowPage(ExportWords.saved(files), centered: true, primary: FlowAction("Done") { done(files) })
            } else {
                FlowPage(
                    ExportWords.saved(nil), centered: true, leave: FlowAction("Close") { done(nil) },
                    primary: FlowAction("Try again") { begin() })
            }
        case .failed(let failure):
            FlowPage(
                ExportWords.failed(failure), centered: true, leave: FlowAction("Close", action: leave),
                primary: FlowAction("Try again") { begin() })
        }
    }

    private func begin() {
        step = .writing(.writing(collection: "activities", file: 0, of: 0, documents: 0, photos: 0))
        run += 1
    }

    private func cancel() {
        run = 0
        leave()
    }

    private func export() async {
        guard let exports = app.exports else {
            step = .failed(.failed)
            return
        }
        Diag.event(.exportStarted)
        for await event in exports.export() {
            switch event {
            case .writing:
                step = .writing(event)
            case .failed(let failure):
                Diag.event(.exportFailed, ["reason": .reason(checking: "\(failure)")])
                step = .failed(failure)
            case .ready(let urls):
                step = .sharing
                let saved = await ExportShareSheet.present(urls)
                await exports.discard(urls)
                Diag.event(.exportFinished, ["files": .int(urls.count), "saved": .bool(saved)])
                step = .answered(saved ? urls.count : nil)
            }
        }
    }
}

/// The system share sheet over every file; true when it says they went somewhere.
@MainActor enum ExportShareSheet {
    static func present(_ urls: [URL]) async -> Bool {
        await withCheckedContinuation { (answer: CheckedContinuation<Bool, Never>) in
            let sheet = UIActivityViewController(activityItems: urls, applicationActivities: nil)
            sheet.completionWithItemsHandler = { _, completed, _, _ in answer.resume(returning: completed) }
            guard
                let root = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                    .flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
            else {
                answer.resume(returning: false)
                return
            }
            var top = root
            while let next = top.presentedViewController { top = next }
            if let popover = sheet.popoverPresentationController {
                popover.sourceView = top.view
                popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 0, height: 0)
            }
            top.present(sheet, animated: true)
        }
    }
}

enum ExportWords {
    /// "Writing entries (2 of 5 files)".
    static func line(_ event: ExportEvent) -> String? {
        switch event {
        case .writing(_, _, 0, _, _): nil
        case .writing(let collection, let file, let of, _, _): "Writing \(name(collection)) (\(file) of \(of) files)"
        case .ready: nil
        case .failed(let failure): failed(failure)
        }
    }

    static func fraction(_ event: ExportEvent) -> Double {
        guard case .writing(_, let file, let of, _, _) = event, of > 0 else { return 0 }
        return min(1, Double(file) / Double(of))
    }

    static func failed(_ failure: ExportFailure) -> String {
        switch failure {
        case .offline: "You're offline"
        case .disk: "The files couldn't be written"
        case .failed: "The export couldn't be made"
        }
    }

    static func saved(_ files: Int?) -> String {
        guard let files else { return "Not saved" }
        return files == 1 ? "Saved 1 file" : "Saved \(files) files"
    }

    /// A stored collection as the person knows it; stored names keep "vice" and never show.
    static func name(_ collection: String) -> String {
        switch collection {
        case "activities": "entries"
        case "vices": "habits"
        case "dayNotes": "notes"
        case "checkIns": "check-ins"
        case "trainingSessions": "training"
        case "weighIns": "weights"
        case "coachPhotos": "photos"
        case "meals": "food"
        case "kitchenItems": "kitchen"
        case "foodSpend": "food spend"
        case "mealPlans": "meal plans"
        case "dayStates": "clean days"
        case "dateMarkers": "marked dates"
        case "calls": "guesses"
        case "json": "everything else"
        default: collection
        }
    }
}
