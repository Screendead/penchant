import Engine
import Kit
import Store
import SwiftUI

/// The Food place: one headline, one primary, then rows.
struct FoodScreen: View {

    var body: some View { Stub(name: "Food") }
}

struct FoodDayScreen: View {
    let day: DayKey

    var body: some View { Stub(name: "The day") }
}

struct NutritionGoalsScreen: View {

    var body: some View { Stub(name: "Nutrition goals") }
}

struct FoodAnswersFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View { Stub(name: "About you", close: { navigator.endFlow() }) }
}

/// The protein aim in the conversation.
struct AimCard: View {

    var body: some View { EmptyView() }
}
