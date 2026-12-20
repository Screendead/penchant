import Engine
import Kit
import SwiftUI

extension EnvironmentValues {
    /// A lock in a state the preview session cannot reach, for renders; nil everywhere else.
    @Entry var appLockShown: AppLockModel? = nil
}

/// Today's line once App lock has turned itself off because the passcode went: it says so until OK. The words open
/// App lock, to turn it back on after setting a passcode.
struct AppLockTurnedOffLine: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(\.appLockShown) private var shown
    @Environment(\.look) private var look

    var body: some View {
        let lock = shown ?? app.appLock
        Group {
            if lock.turnedItselfOff {
                HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                    Button { navigator.open(.settingsAppLock) } label: {
                        Text(AppLockWords.turnedItselfOff)
                            .type(TypeScale.body)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    QuietButton(AppLockWords.turnedOffSeen) { lock.dismissTurnedOffLine() }
                }
                .padding(.vertical, Space.xs)
                .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
                .padding(.top, Space.l)
            }
        }
        .changes(on: lock.turnedItselfOff)
    }
}
