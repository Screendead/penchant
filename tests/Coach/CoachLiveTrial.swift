import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// Says sentences to the real coach through this app: the preview journal, the phone tier, the client and the reply's
/// actions, against a functions emulator of a `demo-` project that holds a trial key. Costs money, so it runs only when
/// asked: TEST_RUNNER_COACH_TRIAL=<file of sentences, one a line> TEST_RUNNER_COACH_TRIAL_OUT=<file>. A sentence may start
/// with `[new]` (training never set up), `[home]` (a household with a child), `[morning]` (trained last night),
/// `[drink]` (a made-up can saved from its label, had once three days ago at a wrong estimate), `[dinners]` (four things in the kitchen, chicken planned tonight and tomorrow), `[photo <path>]`, or `[then]` (said after the one before, in its conversation).
/// Five conversations run at once, or TEST_RUNNER_COACH_AT_ONCE: one, for questions of the journal, whose counts the app keeps
/// for a single conversation. TEST_RUNNER_COACH_PORTS=<auth,firestore,functions> names other emulators than the coach's own.
@MainActor final class CoachLiveTrial: XCTestCase {
    func testSentences() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let list = env["COACH_TRIAL"], let out = env["COACH_TRIAL_OUT"] else { throw XCTSkip("no trial asked for") }
        var talks: [[String]] = []
        for line in try String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").map(String.init) {
            if line.hasPrefix("[then]"), !talks.isEmpty { talks[talks.count - 1].append(line) } else { talks.append([line]) }
        }
        reports = [String](repeating: "", count: talks.count)
        let workers = (0..<(env["COACH_AT_ONCE"].flatMap(Int.init) ?? 5)).map { _ in Task { try await self.work(through: talks, out) } }
        for worker in workers { try await worker.value }
    }

    private var reports: [String] = [], next = 0

    private func work(through talks: [[String]], _ out: String) async throws {
        while next < talks.count {
            let n = next
            next += 1
            reports[n] = try await talk(talks[n])
            try reports.joined().write(toFile: out, atomically: true, encoding: .utf8)
        }
    }

    /// One conversation, said in order.
    private func talk(_ lines: [String]) async throws -> String {
        let transport = try await EmulatorCoach()
        var report = "", last: (ConversationModel, JournalModel)?
        for line in lines {
            var words = line, photos: [CoachPhoto] = [], fresh = false, then = false, seed: PreviewJournal.Seed?, dress: ((ConversationModel) async throws -> Void)?
            while words.hasPrefix("["), let end = words.firstIndex(of: "]") {
                let mark = words[words.index(after: words.startIndex)..<end]
                words = words[words.index(after: end)...].trimmingCharacters(in: .whitespaces)
                if mark == "new" { fresh = true }
                if mark == "then" { then = true }
                if mark == "home" { seed = .mealWeek }
                if mark == "morning" { dress = trainedLastNight }
                if mark == "drink" { dress = savedDrink }
                if mark == "dinners" { (seed, dress) = (.mealWeekAlone, chickenTwice) }
                if mark.hasPrefix("photo ") { photos += try [CoachPhoto(Data(contentsOf: URL(fileURLWithPath: String(mark.dropFirst(6)))))].compactMap(\.self) }
            }
            let (conversation, journal) = then && last != nil ? last! : await open(setUp: !fresh, seed: seed, transport)
            try await dress?(conversation)
            last = (conversation, journal)
            let before = conversation.messages.count, had = stored(journal)
            let started = Date(), calls = transport.calls
            conversation.attached = photos
            await conversation.send(words)
            let seconds = Date().timeIntervalSince(started)
            report += "\n\"\(line)\"\n   \(String(format: "%.1f", seconds)) s, \(transport.calls - calls) call(s), \(conversation.messages.last.map { "\($0.answeredBy)" } ?? "")\n"
            for block in conversation.messages[(before + 1)...].flatMap(\.blocks) { report += "   \(show(block))\n" }
            // Then every card is accepted, in order, as the person would.
            for block in conversation.messages[(before + 1)...].flatMap(\.blocks) {
                let at = conversation.messages.flatMap(\.blocks).map(\.id)
                switch block.kind {
                case .confirm: await conversation.confirm(block)
                case .review(_, let items): await conversation.saveReview(block, items)
                case .link(_, .flow(.planDay(let id)), _) where MealPlanning.isDay(id):
                    MealPlanning.days = nil
                    let refused = await conversation.keepPlanDay(id)
                    report += "   KEEP -> \(refused ?? "kept")\n"
                    continue
                default: continue
                }
                let new = conversation.messages.flatMap(\.blocks).filter { !at.contains($0.id) }
                for b in new { report += "   TAP -> \(show(b))\n" }
            }
            try? await Task.sleep(for: .milliseconds(200))
            for (id, line) in stored(journal).sorted(by: { $0.key < $1.key }) where had[id] != line { report += "   STORED \(line)\n" }
        }
        return report + "   parts: \(transport.sizes)\n"
    }

    /// The turns with no words: a week written because the coach runs the plan, a set over its bound in a running
    /// session, and a label. TEST_RUNNER_COACH_TRIAL_LABEL names the photo.
    func testTheTurnsWithNoWords() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["COACH_TRIAL"] != nil, let out = env["COACH_TRIAL_OUT"] else { throw XCTSkip("no trial asked for") }
        let transport = try await EmulatorCoach()
        let (conversation, journal) = await open(setUp: true, transport)
        let coach = try XCTUnwrap(conversation.coach)
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
        var report = ""
        func timed(_ name: String, _ work: () async -> String) async {
            let started = Date()
            let said = await work()
            report += "\n\(name)\n   \(String(format: "%.1f", Date().timeIntervalSince(started))) s\n\(said)\n"
        }

        await journal.run(CoachSetRunsPlan.self, .init(on: true), confirmed: true)
        for _ in 0..<40 where !journal.coachState.runsPlan { try? await Task.sleep(for: .milliseconds(50)) }
        PlanTurn.attach(conversation, coach)
        await timed("the coach runs the plan") {
            for _ in 0..<240 where !conversation.unseenReply { try? await Task.sleep(for: .milliseconds(500)) }
            return conversation.messages.flatMap(\.blocks).map { "   " + show($0) }.joined(separator: "\n") + "\n   due now: \(PlanTurn.due(journal)?.text ?? "nothing")"
        }

        let host = SessionHost()
        let asked = SessionCoach(context: context, coach: coach)
        host.coach = asked
        host.attach(journal, workouts: PreviewWorkouts(), watch: PreviewWatchWorkouts(), notifier: PreviewNotifier())
        let strength = try XCTUnwrap(journal.scheduled(count: 14).first { $0.plan.kind == .strength })
        try host.start(strength.plan, ref: SessionRef.parse(strength.ref.map(JSONValue.string)), from: .phone)
        for _ in 0..<40 where host.run?.coachReachable != true { try? await Task.sleep(for: .milliseconds(50)) }
        for _ in 0..<20 where host.run?.phase != .waiting { host.apply(.next) }
        let set = try XCTUnwrap(host.run.flatMap { $0.draft($0.step) })
        let ahead = { host.run?.steps.filter { $0.kind == .set }.map { "\($0.block.name)" } ?? [] }
        let was = ahead()
        await timed("40 reps on \(host.run?.current?.block.name ?? "")") {
            // The first is offered back to be corrected; the same again stands.
            for _ in 0..<3 where host.run?.breach == nil && host.run?.phase == .waiting {
                host.apply(.setDone(SetLog(step: set.step, reps: 40, kg: set.kg)))
            }
            let held = host.run?.breach
            for _ in 0..<70 where host.run?.breach?.askUntil != nil && host.run?.breach?.restUntil == nil { try? await Task.sleep(for: .milliseconds(500)) }
            return "   held: \(held.map { "\($0.breach.kind), asking \($0.askUntil != nil)" } ?? "no")\n   coach: \(host.coachSays ?? "nothing")\n   recorded: \(host.run?.breaches.map { "\($0.verdict) by \($0.by)" } ?? [])\n   plan changed: \(ahead() != was)"
        }
        await host.end(save: false)

        if let path = env["COACH_TRIAL_LABEL"], let photo = try CoachPhoto(Data(contentsOf: URL(fileURLWithPath: path))) {
            await timed("ask the coach to read it") { "   \(await CoachLabel.read(photo, coach: coach, context: context))" }
        }
        try report.write(toFile: out, atomically: true, encoding: .utf8)
    }

    /// Every meal and entry as it is kept, by id.
    private func stored(_ journal: JournalModel) -> [String: String] {
        var out: [String: String] = [:]
        for (id, meal) in journal.meals {
            let items = meal.items.map { i in
                let n = i.nutrients.values
                let figures = [(Nutrient.kcal, "kcal"), (.proteinG, "g protein"), (.caffeineMg, "mg caffeine"), (.alcoholG, "g alcohol")]
                    .compactMap { k, unit in n[k].map { "\($0) \(unit)" } }.joined(separator: ", ")
                return "\(i.amount) \(i.unit.rawValue) \(i.name) [\(i.saved ? "saved food" : i.est ? "estimate" : "given")] \(figures)"
            }
            out["m" + id] = "meal \(meal.day) \(meal.time ?? "--:--") \(meal.text): " + items.joined(separator: "; ")
        }
        for e in journal.entries {
            out["e" + e.id] = "entry \(journal.habit(e.viceID)?.name ?? "?") \(journal.amount(of: e)) at \(journal.timeWords(e.createdAt.date))"
        }
        return out
    }

    private func savedDrink(_ conversation: ConversationModel) async throws {
        let journal = conversation.journal
        await journal.run(HabitCreate.self, .init(name: "Energy drinks", unit: "item", unitLabel: "cans", unitSingular: "can"), confirmed: true)
        for _ in 0..<40 where !journal.habits.contains(where: { $0.name == "Energy drinks" }) { try? await Task.sleep(for: .milliseconds(50)) }
        let habit = try XCTUnwrap(journal.habits.first { $0.name == "Energy drinks" })
        try await FoodSeed.drink(journal.runner, ctx: journal.context(via: .sheet), habitID: habit.id)
        let wrong = MealItemInput(
            name: "Zorba Quill Mango", amount: 330, unit: "ml", est: true, nutrients: ["kcal": 73, "proteinG": 0, "carbG": 17, "fatG": 0, "caffeineMg": 122],
            counts: [.init(habitId: habit.id, quantity: 1)])
        await journal.run(MealLog.self, .init(day: journal.today.adding(days: -3).text, time: "10:00", text: "Zorba Quill Mango", items: [wrong]), confirmed: true)
        for _ in 0..<40 where journal.coachState.foods.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        journal.dismissOffer()
    }

    private func trainedLastNight(_ conversation: ConversationModel) async {
        let journal = conversation.journal
        let start = journal.time(18 * 60, on: journal.today.adding(days: -1))
        await journal.run(WorkoutLog.self, .init(kind: "strength", start: start, minutes: 40), confirmed: true)
        for _ in 0..<40 where TrainingParts.now(journal)?.value["morningCheck"] == nil { try? await Task.sleep(for: .milliseconds(50)) }
    }

    private func chickenTwice(_ conversation: ConversationModel) async throws {
        let journal = conversation.journal
        let shelves = try await journal.runner.journal.foodShelves()
        for plan in try await shelves.read(.mealPlans) { try await shelves.apply([.delete(.mealPlans, id: plan.id, basedOn: plan.rev)], action: "trial") }
        for item in try await shelves.read(.kitchenItems) { try await shelves.apply([.delete(.kitchenItems, id: item.id, basedOn: item.rev)], action: "trial") }
        for _ in 0..<40 where !journal.kitchen.isEmpty || !journal.mealPlans.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        let fridge = [
            KitchenRules.ItemInput(name: "Chicken thighs", amount: 600, unit: .g), .init(name: "Eggs", amount: 6, unit: .item),
            .init(name: "Rice", amount: 1000, unit: .g), .init(name: "Lemons", amount: 3, unit: .item),
        ]
        await journal.run(KitchenSet.self, .init(place: .fridge, items: fridge), confirmed: true)
        for (n, name) in ["Lemon chicken thighs with rice", "Garlic chicken thighs with egg fried rice"].enumerated() {
            let day = journal.today.adding(days: n)
            let dish = MealPlanEditMeal.Dish(
                name: name, servings: 2, per: ["kcal": 610, "proteinG": 42, "carbG": 62, "fatG": 20, "fibreG": 4], minutes: 35,
                ingredients: [.init(name: "Chicken thighs", amount: 300, unit: "g"), .init(name: "Rice", amount: 150, unit: "g")],
                steps: ["Brown the chicken.", "Cook the rice.", "Serve together."])
            let refused = await conversation.keepPlanDay(MealPlanning.hold(.day(day, [.init(day: day.text, slot: "dinner", dish: dish)])))
            if let refused { throw XCTSkip("the plan was not set up: \(refused)") }
        }
        for _ in 0..<40 where (journal.mealPlan(weekOf: journal.today)?.value.days.count ?? 0) < 2 { try? await Task.sleep(for: .milliseconds(50)) }
        guard journal.kitchen.count == 4, journal.mealPlan(weekOf: journal.today)?.value.days.count == 2 else { throw XCTSkip("the kitchen was not set up") }
    }

    private func open(setUp: Bool, seed: PreviewJournal.Seed? = nil, _ transport: EmulatorCoach) async -> (ConversationModel, JournalModel) {
        let journal = await PreviewJournal.model(seed ?? (setUp ? .mealWeekAlone : .threeHabits))
        func run<A: Action>(_ a: A.Type, _ input: A.Input) async { await journal.run(a, input, confirmed: true) }
        if let wine = journal.habits.first(where: { $0.name == "Wine" }) {
            var edit = HabitEdit.Input(habitId: wine.id)
            edit.name = "Booze"
            edit.category = "alcohol"
            await run(HabitEdit.self, edit)
        }
        if setUp {
            await ProgressRenders.seed(journal)
            await run(TrainingSetProfile.self, .init(weekdays: [1, 3, 5], equipment: [.dumbbells]))
            await run(TrainingSetLoads.self, .init(dumbbells: [8, 12, 16, 20, 24], pairs: true))
            await run(IntakeAnswerSave.self, .init(id: "push.overall", number: 6))
            await run(WeightLog.self, .init(value: 84.2, unit: .kilograms, at: journal.clock().addingTimeInterval(-3 * 86400)))
            let wrap = MealItemInput(name: "Chicken wrap", amount: 1, unit: "serving", est: true, nutrients: ["kcal": 710, "proteinG": 35])
            await run(MealLog.self, .init(day: journal.today.adding(days: -1).text, time: "13:00", text: "Chicken wrap", items: [wrap]))
        }
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(400))
        let settings = SettingsModel(uid: journal.uid, defaults: nil), navigator = Navigator()
        let conversation = ConversationModel(journal: journal, settings: settings, navigator: navigator)
        let consent = HeldConsent()
        conversation.coach = CoachCenter(journal: journal, transport: transport, consent: consent)
        return (conversation, journal)
    }

    private static func dish(_ id: String) -> String {
        guard case .day(let day, let inputs)? = MealPlanning.waiting[id] else { return "dinner" }
        return "dinner \(day.text): " + inputs.map { "\($0.dish.name) [\($0.dish.ingredients.map(\.name).joined(separator: ", "))]" }.joined(separator: "; ")
    }

    private func show(_ block: CoachBlock) -> String {
        let words: String = switch block.kind {
        case .text(let words): "says: \(words)"
        case .receipt(let words, let undo, let refused): "\(refused ? "REFUSED" : undo == nil ? "did" : "did, undo"): \(words)"
        case .confirm(let p): "card: \(p.line)"
        case .review(_, let items): "review: " + items.map { ($0.ticked ? "[x] " : "[ ] ") + $0.line }.joined(separator: "; ")
        case .stat(let words): "figure: \(words)"
        case .chart(let spec): "chart: \(spec)".prefix(200).description
        case .table(let t): "table: \(t.columns) \(t.rows.prefix(3))"
        case .planPreview(let week): "week card: \(week.text)"
        case .link(_, .flow(.planDay(let id)), _) where MealPlanning.isDay(id): Self.dish(id)
        case .link(let label, let target, _): "link: \(label) \(target)"
        default: "\(block.kind)".prefix(200).description
        }
        return words.replacingOccurrences(of: "\n", with: " / ")
    }
}

private struct HeldConsent: ConsentStoring {
    func load() -> ConsentRecord? { ConsentRecord(areas: Set(CoachArea.allCases), at: Date()) }
    func save(_ record: ConsentRecord?) {}
}

/// `coachTurn` on the coach's own emulators, with a made-up verified account.
private final class EmulatorCoach: CoachTransport, @unchecked Sendable {
    private let token: String
    private(set) var calls = 0
    private static let ports = (ProcessInfo.processInfo.environment["COACH_PORTS"] ?? "9299,8280,5101").split(separator: ",").map(String.init)

    init() async throws {
        func post(_ url: String, _ body: [String: Any], method: String = "POST") async throws -> [String: Any] {
            var r = URLRequest(url: URL(string: url)!)
            r.httpMethod = method
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, _) = try await URLSession.shared.data(for: r)
            return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        }
        let auth = "http://127.0.0.1:\(Self.ports[0])/identitytoolkit.googleapis.com/v1/accounts"
        let email = "trial-\(UUID().uuidString.prefix(8))@example.com"
        let person: [String: Any] = ["email": email, "password": "trial-only", "returnSecureToken": true]
        let uid = try Self.text(await post("\(auth):signUp?key=demo", person)["localId"])
        _ = try await post("\(auth):update?key=demo", ["localId": uid, "emailVerified": true])
        token = try Self.text(await post("\(auth):signInWithPassword?key=demo", person)["idToken"])
        let areas: [[String: Any]] = CoachArea.allCases.map { ["stringValue": $0.rawValue] }
        let consent: [String: Any] = ["mapValue": ["fields": ["version": ["integerValue": "1"], "areas": ["arrayValue": ["values": areas]], "at": ["integerValue": "1"]]]]
        _ = try await post(
            "http://127.0.0.1:\(Self.ports[1])/v1/projects/demo-tracker/databases/(default)/documents/accountState/\(uid)", ["fields": ["consent": consent]], method: "PATCH")
    }

    private static func text(_ value: Any?) throws -> String {
        guard let text = value as? String else { throw TransportError.other("no_account") }
        return text
    }

    /// Characters of each part of the first request, the largest first: what a message costs is mostly these.
    private(set) var sizes = ""

    func turn(_ callable: CoachCallable, _ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, Error> {
        calls += 1
        if sizes.isEmpty {
            let each = request.parts.mapValues { (try? JSONEncoder().encode($0).count) ?? 0 }.sorted { $0.value > $1.value }
            sizes = each.map { "\($0.key) \($0.value)" }.joined(separator: ", ")
        }
        return AsyncThrowingStream { [token] sink in
            Task {
                do {
                    var r = URLRequest(url: URL(string: "http://127.0.0.1:\(Self.ports[2])/demo-tracker/europe-west2/\(callable.rawValue)")!, timeoutInterval: 280)
                    r.httpMethod = "POST"
                    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                    r.httpBody = try JSONEncoder().encode(["data": request])
                    let (data, _) = try await URLSession.shared.data(for: r)
                    struct Answer: Decodable { let result: WireEvent }
                    guard let event = try JSONDecoder().decode(Answer.self, from: data).result.event else { throw TransportError.other("no_event") }
                    sink.yield(event)
                    sink.finish()
                } catch { sink.finish(throwing: TransportError.other("\(error)")) }
            }
        }
    }

}
