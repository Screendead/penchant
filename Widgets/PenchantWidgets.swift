import Kit
import SwiftUI
import WidgetKit
import Wire

@main
struct PenchantWidgets: WidgetBundle {
    init() { Fonts.register(in: .main) }

    var body: some Widget {
        LogWidget()
        NextWidget()
        LogControl()
    }
}

/// What every widget draws from: the App Group's snapshot and state as the app last wrote them.
struct SurfaceEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let state: SurfaceState?

    static func now(_ files: SurfaceFiles = .appGroup, at date: Date = Date()) -> SurfaceEntry {
        SurfaceEntry(date: date, snapshot: files.snapshot(), state: files.state())
    }

    static let placeholder = SurfaceEntry(date: SurfacePreview.now, snapshot: SurfacePreview.snapshot, state: SurfacePreview.state())
}

/// Entries at now, at the end of the Undo and "What was going on?" windows, and at the next local midnight. The
/// app reloads every timeline when it writes the snapshot.
struct SurfaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> SurfaceEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SurfaceEntry) -> Void) {
        completion(context.isPreview ? .placeholder : .now())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SurfaceEntry>) -> Void) {
        let files = SurfaceFiles.appGroup
        let now = Date()
        var dates = [now]
        if let last = files.state()?.lastLog {
            let at = Date(timeIntervalSince1970: last.at)
            dates += [at.addingTimeInterval(LastLog.undoSeconds), at.addingTimeInterval(LastLog.noteSeconds)].filter { $0 > now }
        }
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86400))
        completion(Timeline(entries: dates.map { .now(files, at: $0) }, policy: .after(midnight)))
    }
}
