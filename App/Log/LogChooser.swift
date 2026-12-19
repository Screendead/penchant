import Kit
import Store
import SwiftUI

/// "What are you logging?"
struct LogChooser: View {
    let day: DayKey
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    init(day: DayKey) { self.day = day }

    var body: some View { Stub(name: "What are you logging?", close: { navigator.endFlow() }) }
}
