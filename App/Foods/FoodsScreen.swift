import Engine
import Kit
import Store
import SwiftUI

struct FoodsScreen: View {

    var body: some View { Stub(name: "Foods") }
}

struct FoodEditFlow: View {
    let foodID: String?
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "A food", close: { navigator.endFlow() }) }
}
