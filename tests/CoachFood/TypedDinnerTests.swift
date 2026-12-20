import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// A dinner's name typed in the slot picker: the coach writes the recipe, which joins the plan only through the
/// plan checks; offline the name is kept sealed on the phone until a connection returns.
@MainActor final class TypedDinnerTests: XCTestCase {
    private func coach(_ journal: JournalModel, online: Bool = true, recipe: [String]) -> (CoachCenter, ScriptedCoachTransport) {
        let transport = ScriptedCoachTransport(scripts: [
            .talk: { request in
                let ingredients: [WireValue] = recipe.map {
                    .object(["name": .string($0), "amount": .number(200), "unit": .string("g")])
                }
                let dish = WireValue.object([
                    "name": .string("Chili con carne"), "servings": .number(3),
                    "per": .object(["kcal": .number(550), "proteinG": .number(35), "carbG": .number(50), "fatG": .number(18), "fibreG": .number(9)]),
                    "minutes": .number(40), "ingredients": .array(ingredients),
                    "steps": .array([.string("Brown the mince."), .string("Simmer with the beans."), .string("Serve.")]),
                ])
                let day = request.text?.firstMatch(of: /\((\d{4}-\d{2}-\d{2})\)/).map { String($0.1) } ?? ""
                let action = ProposedAction(
                    tool: "mealPlan.editMeal", input: .object(["day": .string(day), "slot": .string("dinner"), "dish": dish]))
                return [.done(TurnDone(reply: Reply(text: "Chilli it is.", actions: [action]), ability: .talk))]
            }
        ])
        let center = CoachCenter(
            journal: journal, transport: transport, reach: FixedReach(online: online),
            consent: DeviceConsentStore(uid: journal.uid, defaults: nil))
        center.consent.enable()
        return (center, transport)
    }

    func testAnOfflineNameIsKeptSealedAndWaits() async throws {
        let files = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: files) }
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let file = { SealedDeviceFile(directory: files, uid: "u", name: .typedDinners, sealer: sealer) }
        let day = PreviewJournal.today.adding(days: 8)
        TypedDinners(file: file()).add("  Chilli ", day: day, slot: "dinner", replaces: false, at: PreviewJournal.now)
        let reopened = TypedDinners(file: file())
        XCTAssertEqual(reopened.waiting.map(\.name), ["Chilli"])
        XCTAssertFalse(try Data(contentsOf: files.appending(path: "typed-dinners")).contains(Data("Chilli".utf8)))

        let journal = await PreviewJournal.model(.mealWeek)
        journal.typedDinners.add("Chilli", day: day, slot: "dinner", replaces: false, at: journal.clock())
        let (center, transport) = coach(journal, online: false, recipe: ["beef mince"])
        let typed = try XCTUnwrap(journal.typedDinners.waiting.first)
        let done = await TypedDinnerFiller.fill(typed, journal: journal, coach: center)
        XCTAssertFalse(done)
        XCTAssertTrue(transport.requests.isEmpty)
        XCTAssertEqual(journal.typedDinners.waiting.map(\.id), [typed.id])
    }

    func testTheCoachsRecipeJoinsThePlanUnderTheTypedName() async throws {
        let journal = await PreviewJournal.model(.mealWeek)
        let day = journal.today.adding(days: 8)
        journal.typedDinners.add("Chilli", day: day, slot: "dinner", replaces: false, at: journal.clock())
        let (center, transport) = coach(journal, recipe: ["beef mince", "kidney beans", "chopped tomatoes"])
        let typed = try XCTUnwrap(journal.typedDinners.waiting.first)

        let done = await TypedDinnerFiller.fill(typed, journal: journal, coach: center)

        XCTAssertTrue(done)
        XCTAssertEqual(transport.requests.first?.trigger, .planDay)
        XCTAssertTrue(journal.typedDinners.all.isEmpty)
        // The model hears the plan through its food shelves listener, after the write returns.
        func planned() -> PlannedMeal? { journal.mealPlan(weekOf: day).flatMap { MealWeekWords.dinner(on: day, in: $0.value) } }
        for _ in 0..<100 where planned() == nil { try? await Task.sleep(for: .milliseconds(50)) }
        let dinner = try XCTUnwrap(planned())
        XCTAssertEqual(dinner.name, "Chilli")
        XCTAssertEqual(dinner.ingredients.count, 3)
        XCTAssertEqual(dinner.steps.count, 3)
    }

    /// Tonight's dinner is shared with a child allergic to milk: a recipe with cheese is refused and the plan keeps
    /// the dish it had.
    func testARecipeTheChildMayNotHaveIsNotSaved() async throws {
        let journal = await PreviewJournal.model(.mealWeek)
        let day = journal.today
        let before = try XCTUnwrap(journal.mealPlan(weekOf: day).flatMap { MealWeekWords.dinner(on: day, in: $0.value) })
        journal.typedDinners.add("Chilli", day: day, slot: "dinner", replaces: true, at: journal.clock())
        let (center, _) = coach(journal, recipe: ["beef mince", "cheddar cheese"])
        let typed = try XCTUnwrap(journal.typedDinners.waiting.first)

        let done = await TypedDinnerFiller.fill(typed, journal: journal, coach: center)

        XCTAssertTrue(done)
        XCTAssertNotNil(journal.typedDinners.on(day, slot: "dinner")?.refused)
        let after = journal.mealPlan(weekOf: day).flatMap { MealWeekWords.dinner(on: day, in: $0.value) }
        XCTAssertEqual(after?.name, before.name)
    }
}
