import Actions
import Engine
import Kit
import Store
import SwiftUI

/// One thing the plan, its limits or the meal guide reads about the person. Ids and choices are the frozen app's; the
/// coach asks anything else in conversation, and every answer already given is kept and still sent.
struct IntakeItem: Identifiable {
    enum Asks { case pregnancy, feeding, dairyFree, menopause }

    let id: String
    let title: String
    let kind: CoachState.IntakeKind
    let text: String
    var choices: [String] = []
    var low: Int64? = nil
    var high: Int64? = nil
    var unit: String? = nil
    var asks: Asks? = nil

    private typealias I = FoodAnswers.Intake

    static let all: [IntakeItem] = [
        IntakeItem(
            id: I.look, title: "Goals", kind: .multi, text: "Which of these do you want?",
            choices: [
                I.loseFat, I.buildMuscle, I.stronger, "Go further or faster", "More energy", "Look better in clothes", "Stay able as I age",
                "A clearer head",
            ]),
        IntakeItem(id: I.sex, title: "Sex", kind: .choice, text: "Your sex", choices: [I.female, I.male, "Neither of these fits me"]),
        IntakeItem(id: I.height, title: "Height", kind: .number, text: "How tall are you?", low: 120, high: 230, unit: "cm"),
        IntakeItem(
            id: I.pregnancy, title: "Pregnancy", kind: .choice, text: "Are you pregnant, or have you had a baby in the last year?",
            choices: ["No", I.pregnantFirst, I.pregnantSecond, I.pregnantThird, I.hadBaby], asks: .pregnancy),
        IntakeItem(
            id: I.feeding, title: "Breastfeeding", kind: .choice, text: "Are you feeding your baby breast milk?",
            choices: [I.feedingOnly, I.feedingPartly, I.feedingNo], asks: .feeding),
        IntakeItem(
            id: I.babyMonths, title: "Baby's age", kind: .number, text: "How old is your baby, in months?", low: 0, high: 12, unit: "months",
            asks: .feeding),
        IntakeItem(
            id: I.dairyFree, title: "No dairy", kind: .choice, text: "Are you cutting out dairy because of your baby?", choices: ["Yes", "No"],
            asks: .dairyFree),
        IntakeItem(
            id: I.menopause, title: "Menopause", kind: .choice, text: "The menopause: where are you with it?",
            choices: ["Not there yet", I.menopauseIn, I.menopausePast], asks: .menopause),
        IntakeItem(
            id: "health.hrMeds", title: "Heart-rate medicine", kind: .yesNo,
            text: "Do you take a medicine that holds your heart rate down, such as a beta blocker?"),
        IntakeItem(id: I.meals, title: "Meals a day", kind: .number, text: "Meals a day, usually?", low: 1, high: 8, unit: "meals"),
        IntakeItem(
            id: I.way, title: "Way of eating", kind: .choice, text: "Do you eat a particular way?",
            choices: ["Anything", "Vegetarian", "Vegan", "Pescatarian", "Halal", "Kosher", "Low-carb", "Something else"]),
        IntakeItem(id: "diet.avoid", title: "Won't eat", kind: .text, text: "Foods you won\u{2019}t eat, can\u{2019}t eat or are allergic to"),
        IntakeItem(
            id: "style.skip", title: "A skipped session", kind: .choice, text: "You skip a session for no good reason. The coach should\u{2026}",
            choices: [skipLetGo, "Ask what happened first", "Let it go once, never twice", "Call it out and move on", skipOwe]),
    ]

    /// Whether it is worth asking, by the answers before it.
    func applies(_ answers: [String: CoachState.IntakeAnswer], age: Int?) -> Bool {
        func choice(_ id: String) -> String? { answers[id].flatMap { $0.skipped ? nil : $0.choices?.first } }
        // Asked only once a sex other than male is given.
        let male = [nil, I.male].contains(choice(I.sex))
        switch asks {
        case nil: return true
        case .pregnancy: return !male && (age == nil || age! <= 55)
        case .menopause: return !male && !(choice(I.pregnancy) ?? "").hasPrefix("Pregnant:") && (age == nil || age! >= 35)
        case .feeding: return !male && choice(I.pregnancy) == I.hadBaby
        case .dairyFree:
            return !male && choice(I.pregnancy) == I.hadBaby && [I.feedingOnly, I.feedingPartly].contains(choice(I.feeding) ?? "")
        }
    }

    /// The answer as its row shows it: "Build muscle, Get stronger", "181 cm"; nil before one is given.
    func words(_ answer: CoachState.IntakeAnswer?) -> String? {
        guard let answer, !answer.skipped else { return nil }
        switch kind {
        case .multi, .choice: return answer.choices?.joined(separator: ", ")
        case .yesNo: return answer.yes.map { $0 ? "Yes" : "No" }
        case .number, .scale: return answer.number?.number.map { "\(Comparison.number($0)) \(unit ?? "")" }
        case .text: return answer.text
        }
    }
}

/// Training settings › About you: each thing the plan uses with its answer; a tap changes it.
struct AboutYouScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @State private var asking: String?

    init(asking: String? = nil) { _asking = State(initialValue: asking) }

    private var answers: [String: CoachState.IntakeAnswer] {
        Dictionary(journal.appState.intake.answers.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
    }

    var body: some View {
        let answers = answers
        let age = journal.trainingProfile.map { journal.today.year - Int($0.birthYear) }
        FlowSteps(asking) { asked in
            if let asked, let question = IntakeItem.all.first(where: { $0.id == asked }) ?? own(asked) {
                IntakePage(question: question, given: answers[question.id]) { asking = nil }
            } else if let asked, KeptPage.holds(asked, journal.coachState) {
                KeptPage(id: asked) { asking = nil }
            } else {
                SettingsPage(title: "About you") {
                    RowGroup {
                        LinkRow("Weight", value: weight) { navigator.start(.weight) }
                        ForEach(IntakeItem.all.filter { $0.applies(answers, age: age) }) { q in
                            LinkRow(q.title, value: q.words(answers[q.id])) { asking = q.id }
                        }
                    }
                    CoachKeeps { asking = $0 }
                }
            }
        }
    }

    private func own(_ id: String) -> IntakeItem? { journal.appState.intake.coachQuestions.first { $0.id == id }.map(IntakeItem.init) }

    private var weight: String? {
        journal.weighIns.max { $0.weighIn.atMs < $1.weighIn.atMs }.map { BodyWords.mass($0.weighIn.kg, settings.units, journal) }
    }
}

/// One question, alone: a choice saves and closes, anything typed or ticked waits for Save.
private struct IntakePage: View {
    let question: IntakeItem
    let given: CoachState.IntakeAnswer?
    let close: () -> Void
    @Environment(JournalModel.self) private var journal
    @State private var text: String
    @State private var picked: [String]

    init(question: IntakeItem, given: CoachState.IntakeAnswer?, close: @escaping () -> Void) {
        self.question = question
        self.given = given
        self.close = close
        _picked = State(initialValue: given?.choices ?? [])
        _text = State(initialValue: given?.text ?? given?.number?.number.map(Comparison.number) ?? "")
    }

    var body: some View {
        let clear = given.map { !$0.skipped } == true ? FlowAction("Clear") { save(.init(id: question.id, skipped: true)) } : nil
        switch question.kind {
        case .choice, .yesNo:
            let current = question.kind == .yesNo ? given?.yes.map { $0 ? "Yes" : "No" } : given?.choices?.first
            FlowPage(question.text, back: close, secondary: clear) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(question.kind == .yesNo ? ["Yes", "No"] : question.choices, id: \.self) { o in
                        ChoiceRow(o, selected: current == nil ? nil : current == o) {
                            save(question.kind == .yesNo ? .init(id: question.id, yes: o == "Yes") : .init(id: question.id, choices: [o]))
                        }
                    }
                }
            }
        case .multi:
            FlowPage(
                question.text, back: close,
                primary: FlowAction("Save", enabled: !picked.isEmpty) { save(.init(id: question.id, choices: picked)) }, secondary: clear
            ) {
                VStack(spacing: ChoiceRow.gap) {
                    ForEach(question.choices, id: \.self) { o in
                        ChoiceRow(o, selected: picked.contains(o)) {
                            if let i = picked.firstIndex(of: o) { picked.remove(at: i) } else { picked.append(o) }
                        }
                    }
                }
            }
        case .number, .scale:
            let value = Double(text.replacingOccurrences(of: ",", with: "."))
            let fits = value.map { $0 >= Double(question.low ?? 0) && $0 <= Double(question.high ?? 100_000) } ?? false
            FlowPage(
                question.text, back: close,
                primary: FlowAction("Save", enabled: fits) { save(.init(id: question.id, number: value)) }, secondary: clear
            ) {
                HStack(spacing: Space.s) {
                    KitField(question.unit == nil ? "Number" : "", text: $text).startsTyping().keyboardType(.decimalPad)
                        .accessibilityLabel([question.text, question.unit].compactMap(\.self).joined(separator: " "))
                    if let unit = question.unit { Text(unit).type(TypeScale.bodyL, .muted) }
                }
            }
        case .text:
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            FlowPage(
                question.text, back: close,
                primary: FlowAction("Save", enabled: !trimmed.isEmpty) { save(.init(id: question.id, text: String(trimmed.prefix(1000)))) },
                secondary: clear
            ) {
                KitField("Your answer", text: $text).startsTyping()
            }
        }
    }

    private func save(_ input: IntakeAnswerSave.Input) {
        Task { await IntakeWrites.save(input, in: journal) }
        close()
    }
}
