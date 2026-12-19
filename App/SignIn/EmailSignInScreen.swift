import Kit
import Store
import SwiftUI

/// Email and password: sign in, or make the account.
struct EmailSignInScreen: View {
    let back: () -> Void
    @Environment(AppModel.self) private var app

    init(back: @escaping () -> Void) { self.back = back }

    var body: some View { Stub(name: "Your email") }
}
