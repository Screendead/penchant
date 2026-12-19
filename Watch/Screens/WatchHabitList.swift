import Kit
import SwiftUI
import Wire

/// Today's habits with their totals; a tap logs one, Undo for 8 s.
struct WatchHabitList: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if !model.signedIn { Text("Open Penchant on your iPhone").type(TypeScale.body, .muted) }
            ForEach(model.habits) { habit in
                Button {
                    model.log(habit)
                } label: {
                    HStack {
                        Text(habit.name).type(TypeScale.label)
                        Spacer()
                        Text(model.total(habit).formatted()).type(TypeScale.monoM)
                    }
                }
            }
            if model.undoable != nil { Button("Undo") { model.undo() } }
        }
    }
}
