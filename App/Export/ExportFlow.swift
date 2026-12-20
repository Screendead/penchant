import Kit
import Store
import SwiftUI

/// Export my data: Start, progress in words over one bar, the share sheet, then "Saved 5 files" or "Not saved"
/// from the sheet's answer. Opened from History, from Settings › Your data, from Delete account's "Export first"
/// and from the coach's card (`export.start`, whose Start is the person's own tap).
struct ExportFlow: View {
    @Environment(Navigator.self) private var navigator
    @State private var event: ExportEvent?

    init(event: ExportEvent? = nil) { _event = State(initialValue: event) }

    var body: some View {
        FlowPage(
            "Export my data", leave: FlowAction("Close") { navigator.endFlow() },
            primary: event == nil ? FlowAction("Start", enabled: false) {} : nil
        ) {
            if let event, let line = ExportWords.line(event) {
                Text(line).type(TypeScale.body, .muted)
            }
        }
    }
}

enum ExportWords {
    /// "Writing entries (2 of 5 files)".
    static func line(_ event: ExportEvent) -> String? {
        switch event {
        case .writing(let collection, let file, let of, _, _): "Writing \(name(collection)) (\(file) of \(of) files)"
        case .ready: nil
        case .failed(.offline): "You're offline. An export needs the server's copy."
        case .failed: "Couldn't make the export. Try again."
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
        default: collection
        }
    }
}
