import Kit
import Store
import SwiftUI

/// "What do you want to track?", "Add your habits", "You're all set!". Ends with `AppModel.finishFirstRun()`.
struct FirstRunFlow: View {
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal

    var body: some View { Stub(name: "First run", close: { app.finishFirstRun() }) }
}
