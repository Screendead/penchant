import Engine
import Kit
import Store
import SwiftUI

/// The children the plan feeds; each opens its page.
struct ChildrenScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Food settings", back: { navigator.back() }) {
            Text("Children").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(journal.children, id: \.id) { child in
                    LinkRow(child.value.name, value: ChildWords.age(child.value, journal)) { navigator.open(.child(id: child.id)) }
                }
            }
            .padding(.top, Space.xl)
            if journal.children.count < ChildWords.most {
                LinkRow("Add a child") { navigator.start(.childEdit(id: nil)) }.padding(.top, Space.xxl)
            }
        }
    }
}

enum ChildrenNeeds {
    /// `.ladderConfirm` joins once the confirm page saves.
    static let built: Set<NeedKind> = []
}

enum ChildWords {
    /// `DependentBounds.children` on master.
    static let most = 4

    /// "3 years", or months under two years.
    @MainActor static func age(_ child: Dependent, _ journal: JournalModel) -> String? {
        guard let born = DayKey(parsing: child.born) else { return nil }
        let today = journal.today
        let months = max(0, (today.year - born.year) * 12 + today.month - born.month - (today.day < born.day ? 1 : 0))
        return months < 24 ? "\(months) months" : "\(months / 12) years"
    }
}

/// One child: allergies and the milk ladder set here and nowhere else, then food likes and texture.
struct ChildScreen: View {
    let childID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Page("Children", back: { navigator.back() }) {
            if let child = journal.children.first(where: { $0.id == childID })?.value {
                Text(child.name).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader).padding(.top, Space.l)
                VStack(alignment: .leading, spacing: 0) {
                    LinkRow("Allergies", value: child.allergies.map(\.name).joined(separator: ", ")) {
                        navigator.start(.childEdit(id: childID))
                    }
                    if child.allergies.contains(where: { $0.name.lowercased() == "milk" }) {
                        LinkRow("Milk ladder", value: child.ladder.map { "Step \($0.step)" } ?? "Not on it") {
                            navigator.start(.ladderStep(childID: childID))
                        }
                    }
                    LinkRow("Food and texture") { navigator.start(.childEdit(id: childID)) }
                }
                .padding(.top, Space.xl)
            }
        }
    }
}

/// A child as a form, a page a question. `childID` nil adds one.
struct ChildEditFlow: View {
    let childID: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var name = ""

    var body: some View {
        FlowPage(
            "What's their name?", page: 0, of: 4, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Next", enabled: false) {}
        ) {
            KitField("Name", text: $name)
        }
        .onAppear { name = journal.children.first { $0.id == childID }?.value.name ?? "" }
    }
}

/// Raising a step: the child, the new step, the foods it newly allows from the chart, who advised it. It saves only
/// on Confirm. Lowering saves at once from the same page.
struct LadderStepFlow: View {
    let childID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let child = journal.children.first { $0.id == childID }?.value
        FlowPage(
            "Which step is \(child?.name ?? "your child") on?", page: 0, of: 3, leave: FlowAction("Close") { navigator.endFlow() }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ChoiceRow("Not on the ladder", selected: child?.ladder == nil) {}
                ForEach(1...3, id: \.self) { step in
                    ChoiceRow("Step \(step)", selected: child?.ladder?.step == Int64(step)) {}
                }
            }
        }
    }
}

/// The "confirm the step" Need's page: opens the child's ladder row.
struct LadderConfirmPage: View {
    let childID: String?
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        let child = journal.children.first { $0.id == childID }?.value
        FlowPage(
            "Confirm \(child?.name ?? "your child")'s milk-ladder step", page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done), primary: FlowAction("Open", action: done),
            secondary: step?.more)
    }
}
