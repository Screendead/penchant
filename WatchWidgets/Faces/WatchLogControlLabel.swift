import SwiftUI

/// The Log control's face: the chosen habit's name, else "Log".
struct WatchLogControlLabel: View {
    let name: String?

    var body: some View { Label(name ?? "Log", systemImage: "plus") }
}
