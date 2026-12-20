import Engine
import Kit
import Store
import SwiftUI

/// The household: who is in it, what you share, the dinner time, Leave. With none: Start one, Join one.
struct HouseholdScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food settings", back: { navigator.back() }) {
            Text("Household").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            switch HouseholdWords.standing(journal) {
            case .none:
                VStack(spacing: Space.s) {
                    PrimaryButton("Start a household") { navigator.start(.householdStart) }
                    QuietButton("Join one") { navigator.start(.householdJoin) }
                }
                .padding(.top, Space.xxl)
            case .locked:
                Text("This phone can't open the household's key.").type(TypeScale.bodyL, .muted).padding(.top, Space.l)
                LinkRow("Leave household", ink: .danger) { navigator.start(.householdLeave) }.padding(.top, Space.xxl)
            case .open(let members):
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(members, id: \.self) { id in
                        LinkRow(journal.memberName(id), chevron: false) {}
                    }
                }
                .padding(.top, Space.xl)
                VStack(alignment: .leading, spacing: 0) {
                    if members.count < 2 { LinkRow("Invite someone") { navigator.start(.householdStart) } }
                    LinkRow("What you share") { navigator.open(.householdShare) }
                    LinkRow("Dinner time", value: DinnerWords.clock(journal.dinnerMinute ?? DinnerSettings.defaultMinute)) {
                        navigator.start(.dinnerTime)
                    }
                    LinkRow("Children", value: journal.children.isEmpty ? nil : "\(journal.children.count)") { navigator.open(.children) }
                    LinkRow("Leave household", ink: .danger) { navigator.start(.householdLeave) }
                }
                .padding(.top, Space.xxl)
            }
        }
    }
}

enum HouseholdWords {
    enum Standing: Equatable {
        case none, locked
        case open(members: [String])
    }

    @MainActor static func standing(_ journal: JournalModel) -> Standing {
        if case .household(_, let members) = journal.shelfHome { return .open(members: members) }
        switch journal.household?.standing {
        case .locked: return .locked
        case .open(let opened): return .open(members: opened.record.members)
        case .some(.none), nil: return .none
        }
    }

    /// The four switches, in the order "What you share" lists them.
    static let shares = ["Diet and allergies", "Nutrition targets", "Cooking", "Calendar: evening busy times"]
}

/// Household › What you share: the four switches, each off until the person turns it on.
struct HouseholdShareScreen: View {
    @Environment(Navigator.self) private var navigator
    @State private var on: Set<String> = []

    var body: some View {
        Page("Household", back: { navigator.back() }) {
            Text("What you share").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            VStack(spacing: ChoiceRow.gap) {
                ForEach(HouseholdWords.shares, id: \.self) { name in
                    ChoiceRow(name, selected: on.contains(name)) {
                        if on.contains(name) { on.remove(name) } else { on.insert(name) }
                    }
                }
            }
            .padding(.top, Space.xl)
        }
    }
}

/// Start or invite: what you share, then the code as a QR and as text.
struct HouseholdStartFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage(
            "What you share", page: 0, of: 2, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Show the code", enabled: false) {}
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(HouseholdWords.shares, id: \.self) { ChoiceRow($0, selected: false) {} }
            }
        }
    }
}

/// Join: scan the other phone's code, or type it.
struct HouseholdJoinFlow: View {
    @Environment(Navigator.self) private var navigator
    @State private var code = ""

    var body: some View {
        FlowPage(
            "Type the code", leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Join", enabled: HouseholdInvite.parse(code) != nil) {}, secondary: FlowAction("Scan it instead") {}
        ) {
            KitField("ABCD-EFGH-…", text: $code, kind: .code)
        }
    }
}

/// Leave: keep a copy of the kitchen and the plan, or not; then leave. Works with the household's key locked.
struct HouseholdLeaveFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("Keep a copy of the kitchen and the plan?", leave: FlowAction("Close") { navigator.endFlow() }) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Copy them, then leave") {}
                ChoiceRow("Leave without a copy") {}
            }
        }
    }
}
