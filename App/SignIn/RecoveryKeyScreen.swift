import Kit
import Store
import SwiftUI

/// Type the recovery key; "Start a new journal" is reached only from here.
struct RecoveryKeyScreen: View {
    let otherKeyHere: Bool
    @Environment(AppModel.self) private var app

    init(otherKeyHere: Bool) { self.otherKeyHere = otherKeyHere }

    var body: some View { Stub(name: "Recovery key") }
}
