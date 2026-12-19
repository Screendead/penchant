import Engine
import Kit
import Store
import SwiftUI

struct ScreenTimeSettingsScreen: View {

    var body: some View { Stub(name: "Screen Time") }
}

struct ScreenTimeSetupFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Screen Time", close: { navigator.endFlow() }) }
}

/// Seals the steps the extension recorded into the journal, at launch and each time the app comes forward.
@MainActor enum ScreenTimeSealing {
    static func attach(_ journal: JournalModel, _ screenTime: any ScreenTimeWatching) {}
}

/// Family Controls and DeviceActivity for the app; the only code that imports them.
typealias ScreenTimeSource = PreviewScreenTime
