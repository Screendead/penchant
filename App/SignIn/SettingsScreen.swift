import Kit
import Store
import SwiftUI

/// M1's Settings: Sign out.
struct SettingsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Settings", back: { navigator.back() }) {
            QuietButton("Sign out", ink: .text) { Task { _ = await app.signOut() } }
        }
    }
}
