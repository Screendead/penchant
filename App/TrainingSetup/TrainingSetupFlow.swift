import Engine
import Kit
import Store
import SwiftUI

struct TrainingSetupFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Training", close: { navigator.endFlow() }) }
}

struct AboutYouScreen: View {

    var body: some View { Stub(name: "About you") }
}

struct TrainingSettingsScreen: View {

    var body: some View { Stub(name: "Training settings") }
}
