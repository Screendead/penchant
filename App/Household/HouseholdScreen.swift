import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The household: who is in it, what you share, the dinner time, Leave. With none: Start one, Join one.
struct HouseholdScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    /// For renders: a standing the seed cannot reach.
    var standing: HouseholdWords.Standing?

    var body: some View {
        Page("Food settings", back: { navigator.back() }) {
            Text("Household").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            switch standing ?? HouseholdWords.standing(journal) {
            case .none:
                EmptyPlace("You're not in a household", art: .house)
                VStack(spacing: Space.s) {
                    PrimaryButton("Start a household") { navigator.start(.householdStart) }
                    SecondButton("Join one") { navigator.start(.householdJoin) }
                }
            case .locked:
                Text("This phone can't open the household.").type(TypeScale.bodyL, .muted).padding(.top, Space.s)
                RowGroup {
                    LinkRow("Pair again with a code") { navigator.start(.householdJoin) }
                }
                leave
            case .open(let members):
                RowGroup("Members") {
                    ForEach(members, id: \.self) { id in ValueRow(journal.memberName(id)) }
                }
                if members.count < 2 { AddButton("Invite someone") { navigator.start(.householdStart) } }
                RowGroup {
                    LinkRow("What you share") { navigator.open(.householdShare) }
                    LinkRow("Pair a device again") { navigator.start(.householdPair) }
                    LinkRow("Dinner time", value: DinnerWords.clock(journal.dinnerMinute ?? DinnerSettings.defaultMinute)) {
                        navigator.start(.dinnerTime)
                    }
                    LinkRow("Children", value: journal.children.isEmpty ? "None" : "\(journal.children.count)") { navigator.open(.children) }
                }
                leave
            }
        }
    }

    private var leave: some View {
        RowGroup {
            LinkRow("Leave household", ink: .danger, chevron: false) { navigator.start(.householdLeave) }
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

    /// The four switches, in the order "What you share" lists them; nil is the fourth, evening busy times.
    static let shares: [(HouseholdShare?, String)] = [
        (.diet, "Diet and allergies"), (.targets, "Nutrition targets"), (.cooking, "Cooking"), (nil, "Calendar: evening busy times"),
    ]

    /// What the switches show: off until turned on, so nothing agreed to under older words shows as on.
    @MainActor static func chosen(_ journal: JournalModel) -> Chosen {
        let s = journal.householdSharing
        return Chosen(shares: s.seen >= HouseholdSummary.shareWords ? Set(s.shares) : [], evenings: s.evenings, name: s.name ?? "")
    }

    struct Chosen: Equatable {
        var shares: Set<HouseholdShare>
        var evenings: Bool
        var name: String

        func on(_ share: HouseholdShare?) -> Bool { share.map(shares.contains) ?? evenings }

        mutating func flip(_ share: HouseholdShare?) {
            guard let share else { return evenings.toggle() }
            if shares.contains(share) { shares.remove(share) } else { shares.insert(share) }
        }

        var input: HouseholdSetShares.Input {
            HouseholdSetShares.Input(
                shares: HouseholdShare.allCases.filter(shares.contains), evenings: evenings,
                name: String(name.prefix(TrainingProfile.householdNameMax)))
        }
    }

    static func refusal(_ error: any Error) -> String {
        switch error as? HouseholdRefusal ?? .failed {
        case .alreadyInHousehold: "You're already in a household."
        case .inviteGone: "That code has been used or cancelled. Ask for a new one."
        case .inviteExpired: "That code has run out. Ask for a new one."
        case .wrongCode: "That code doesn't match. Check it and try again."
        case .keyMismatch: "That household has changed since the code was made. Ask for a new one."
        case .refused: "The household is full, or the code was used just now."
        case .offline: "You're offline. Try again when you're back online."
        case .failed: "That didn't work. Try again."
        }
    }
}

/// The name the other member sees, then the four switches as rows, each off until turned on.
struct HouseholdShareRows: View {
    @Binding var chosen: HouseholdWords.Chosen
    var changed: (HouseholdWords.Chosen) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: ChoiceRow.gap) {
            Text("Your name, as they see it").type(TypeScale.body, .muted)
            KitField("First name or nickname", text: $chosen.name).submitLabel(.done).onSubmit { changed(chosen) }
                .padding(.bottom, Space.l)
            ForEach(HouseholdWords.shares, id: \.1) { share, name in
                ChoiceRow(name, selected: chosen.on(share)) {
                    chosen.flip(share)
                    changed(chosen)
                }
            }
        }
    }
}

/// Household › What you share: your name and the four switches, saved as each is changed.
struct HouseholdShareScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var chosen: HouseholdWords.Chosen?

    var body: some View {
        Page("Household", back: { navigator.back() }) {
            Text("What you share").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            HouseholdShareRows(chosen: Binding(get: { chosen ?? HouseholdWords.chosen(journal) }, set: { chosen = $0 })) { now in
                Task { _ = await journal.run(HouseholdSetShares.self, now.input) }
            }
            .padding(.top, RowGroup<EmptyView>.gap)
        }
        .onDisappear {
            guard let chosen, chosen != HouseholdWords.chosen(journal) else { return }
            Task { _ = await journal.run(HouseholdSetShares.self, chosen.input) }
        }
    }
}
