import AppIntents
import Kit
import SwiftUI
import WidgetKit
import Wire

/// The Log widget's face: a button for each of `count` habits (1, 3 or 8), then Undo for 5 s and "What was going
/// on?" for 5 minutes after a log.
struct LogWidgetView: View {
    let snapshot: WidgetSnapshot?
    let state: SurfaceState?
    let count: Int
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(HabitEntity.shown(in: snapshot, count: count)) { habit in
                Button(intent: LogHabitIntent(habit: habit, via: .widget)) {
                    Text(habit.name).type(TypeScale.label)
                }
                .buttonStyle(.plain)
            }
            if let last = state?.lastLog, last.canUndo(at: now) {
                Button(intent: UndoLogIntent(last)) { Text("Undo").type(TypeScale.label, .muted) }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .surfaceLook(state)
    }
}

extension HabitEntity {
    /// The first `count` of the snapshot's top habits.
    static func shown(in snapshot: WidgetSnapshot?, count: Int) -> [HabitEntity] {
        guard let snapshot else { return [] }
        let byID = Dictionary(snapshot.habits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return snapshot.top.prefix(count).compactMap { byID[$0] }.map(HabitEntity.init)
    }
}
