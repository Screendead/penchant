import Engine
import Kit
import Store
import SwiftUI

struct StartWeekFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "Where you start", close: { navigator.endFlow() }) }
}
