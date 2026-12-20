import Engine
import Kit
import SwiftUI

/// Settings › You › App lock: the switch, which runs one check and turns on only if it passes, and the line under
/// it. On a phone with no passcode the switch cannot be turned on and says why.
struct AppLockScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @State private var problem: String?
    /// Nil: the session's. A render passes one in a state the preview session cannot reach.
    private let given: AppLockModel?

    init(lock: AppLockModel? = nil, problem: String? = nil) {
        given = lock
        _problem = State(initialValue: problem)
    }

    private var lock: AppLockModel { given ?? app.appLock }

    var body: some View {
        let lock = lock
        let blocked = !lock.on && !lock.canTurnOn
        Page("You", back: { navigator.back() }) {
            Text(AppLockWords.row).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            SwitchRow(AppLockWords.switchTitle(lock.check), on: binding(lock))
                .disabled(blocked || lock.switching)
                .padding(.top, Space.xxl)
            Text(blocked ? AppLockWords.noPasscode : AppLockWords.under)
                .type(TypeScale.body, .muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.s)
            ProblemLine(text: blocked ? nil : problem)
        }
        .onAppear { lock.readDevice() }
    }

    private func binding(_ lock: AppLockModel) -> Binding<Bool> {
        Binding(
            get: { lock.on },
            set: { on in
                problem = nil
                Task {
                    switch await lock.set(on: on) {
                    case .done: problem = nil
                    case .noPasscode: problem = AppLockWords.noPasscode
                    case .notConfirmed: problem = AppLockWords.notConfirmed
                    }
                }
            })
    }
}
