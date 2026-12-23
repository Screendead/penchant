import Actions
import CoachPhone
import Engine
import Store
import XCTest

@testable import Penchant

/// Says sentences to the real coach through this app: the preview journal, the phone tier, the client and the reply's
/// actions, against a functions emulator of a `demo-` project that holds a trial key. Costs money, so it runs only when
/// asked: TEST_RUNNER_COACH_TRIAL=<file of sentences, one a line> TEST_RUNNER_COACH_TRIAL_OUT=<file>. A sentence may start
/// with `[new]` (training never set up), `[photo <path>]`, or `[then]` (said after the one before, in its conversation).
@MainActor final class CoachLiveTrial: XCTestCase {
    func testSentences() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let list = env["COACH_TRIAL"], let out = env["COACH_TRIAL_OUT"] else { throw XCTSkip("no trial asked for") }
        let transport = try await EmulatorCoach()
        var report = "", last: (ConversationModel, JournalModel)?
        for line in try String(contentsOfFile: list, encoding: .utf8).split(separator: "\n").map(String.init) {
            var words = line, photo: CoachPhoto?, fresh = false, then = false
            while words.hasPrefix("["), let end = words.firstIndex(of: "]") {
                let mark = words[words.index(after: words.startIndex)..<end]
                words = words[words.index(after: end)...].trimmingCharacters(in: .whitespaces)
                if mark == "new" { fresh = true }
                if mark == "then" { then = true }
                if mark.hasPrefix("photo ") { photo = try CoachPhoto(Data(contentsOf: URL(fileURLWithPath: String(mark.dropFirst(6))))) }
            }
            let (conversation, journal) = then && last != nil ? last! : await open(setUp: !fresh, transport)
            last = (conversation, journal)
            let before = conversation.messages.count
            let started = Date(), calls = transport.calls
            await conversation.send(words, photo: photo)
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
            try report.write(toFile: out, atomically: true, encoding: .utf8)
        }
    }

    private func open(setUp: Bool, _ transport: EmulatorCoach) async -> (ConversationModel, JournalModel) {
        let journal = await PreviewJournal.model(setUp ? .mealWeekAlone : .threeHabits)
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
        let auth = "http://127.0.0.1:9299/identitytoolkit.googleapis.com/v1/accounts"
        let email = "trial-\(UUID().uuidString.prefix(8))@example.com"
        let person: [String: Any] = ["email": email, "password": "trial-only", "returnSecureToken": true]
        let uid = try Self.text(await post("\(auth):signUp?key=demo", person)["localId"])
        _ = try await post("\(auth):update?key=demo", ["localId": uid, "emailVerified": true])
        token = try Self.text(await post("\(auth):signInWithPassword?key=demo", person)["idToken"])
        let areas: [[String: Any]] = CoachArea.allCases.map { ["stringValue": $0.rawValue] }
        let consent: [String: Any] = ["mapValue": ["fields": ["version": ["integerValue": "1"], "areas": ["arrayValue": ["values": areas]], "at": ["integerValue": "1"]]]]
        _ = try await post(
            "http://127.0.0.1:8280/v1/projects/demo-tracker/databases/(default)/documents/accountState/\(uid)", ["fields": ["consent": consent]], method: "PATCH")
    }

    private static func text(_ value: Any?) throws -> String {
        guard let text = value as? String else { throw TransportError.other("no_account") }
        return text
    }

    func turn(_ callable: CoachCallable, _ request: TurnRequest) -> AsyncThrowingStream<TurnEvent, Error> {
        calls += 1
        return AsyncThrowingStream { [token] sink in
            Task {
                do {
                    var r = URLRequest(url: URL(string: "http://127.0.0.1:5101/demo-tracker/europe-west2/\(callable.rawValue)")!, timeoutInterval: 280)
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

    func eraseAllowance() async throws {}
}
