import Engine
import Kit
import SwiftUI

/// Settings › You › App lock: the switch, which runs one check and turns on only if it passes, and the line under
/// it. On a phone with no passcode the switch cannot be turned on and says why.
struct AppLockScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @State private var problem: String?

    var body: some View {
        Page("You", back: { navigator.back() }) {
            Text(AppLockWords.row).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            SwitchRow(AppLockWords.switchTitle, on: on)
                .disabled(!app.appLock.on && !app.appLock.canTurnOn)
                .padding(.top, Space.xxl)
            Text(app.appLock.on || app.appLock.canTurnOn ? AppLockWords.under : AppLockWords.noPasscode)
                .type(TypeScale.body, .muted)
                .padding(.top, Space.s)
            ProblemLine(text: problem)
        }
    }

    private var on: Binding<Bool> {
        Binding(
            get: { app.appLock.on },
            set: { on in Task { _ = await app.appLock.set(on: on) } })
    }
}
