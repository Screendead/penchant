import Engine
import Kit
import Store
import SwiftUI

/// Food › Food settings: the answers the goals use, the dinner time, the supermarket, the household and children.
struct FoodSettingsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page(navigator.settingsBack, back: { navigator.back() }) {
            Text("Food settings").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                LinkRow("About you") { navigator.start(.foodAnswers) }
                LinkRow("Dinner time", value: DinnerWords.clock(journal.dinnerMinute ?? DinnerSettings.defaultMinute)) {
                    navigator.start(.dinnerTime)
                }
                if let profile = journal.trainingProfile {
                    LinkRow("Your supermarket", value: profile.supermarket?.label ?? "None") { navigator.start(.supermarket) }
                }
                LinkRow("Household", value: householdWords) { navigator.open(.household) }
                LinkRow("Children", value: journal.children.isEmpty ? nil : "\(journal.children.count)") { navigator.open(.children) }
            }
            .padding(.top, Space.xl)
        }
    }

    private var householdWords: String? {
        switch HouseholdWords.standing(journal) {
        case .none: nil
        case .locked: "Locked"
        case .open(let members): members.count > 1 ? "Two of you" : "Just you"
        }
    }
}
