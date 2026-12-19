import CoachPhone
import Engine
import Foundation
import Network
import Observation
import Store
import SwiftUI

// What every Claude ability shares: the consent, the allowance, the one client, the router and the abilities
// themselves. Screens read `CoachCenter` from the environment; nothing but `CoachClient` calls a callable.

// MARK: Consent

/// Where the consent record lives. It is switches, not journal content: plaintext, one per account. On this phone
/// until `accountState` has rules; the server reads the same `{version, areas, at}` from there.
protocol ConsentStoring: Sendable {
    func load() -> ConsentRecord?
    func save(_ record: ConsentRecord?)
}

struct DeviceConsentStore: ConsentStoring, @unchecked Sendable {
    let uid: String
    /// Nil keeps nothing, for previews and renders.
    let defaults: UserDefaults?

    private var key: String { "coachConsent.\(uid)" }

    func load() -> ConsentRecord? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(ConsentRecord.self, from: $0) }
    }

    func save(_ record: ConsentRecord?) {
        guard let record, let data = try? JSONEncoder().encode(record) else { return defaults?.removeObject(forKey: key) ?? () }
        defaults?.set(data, forKey: key)
    }
}

/// The one consent (`coach-brain.md` section 9). The card, the flow, the area gate and Settings › Privacy all
/// change it through here.
@MainActor @Observable final class ConsentModel {
    /// Nil: never given, or withdrawn.
    private(set) var record: ConsentRecord?
    /// "Not now" was tapped on this phone since launch.
    private(set) var putOff = false

    @ObservationIgnored private let store: any ConsentStoring
    @ObservationIgnored private let clock: @Sendable () -> Date

    init(store: any ConsentStoring, clock: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.clock = clock
        record = store.load()
    }

    var given: Bool { record != nil }
    func ticked(_ area: ConsentArea) -> Bool { record?.areas.contains(area) ?? false }

    /// Enable: every area.
    func enable() { save(Set(ConsentArea.allCases)) }

    /// "Choose what" then Save, and each switch on the Privacy page.
    func save(_ areas: Set<ConsentArea>) {
        record = ConsentRecord(areas: areas, at: clock())
        store.save(record)
    }

    /// The area gate's "Allow": ticks it on the stored record. Nothing is sent one time only.
    func allow(_ areas: Set<ConsentArea>) { save((record?.areas ?? []).union(areas)) }

    func set(_ area: ConsentArea, _ on: Bool) {
        var areas = record?.areas ?? []
        if on { areas.insert(area) } else { areas.remove(area) }
        save(areas)
    }

    func notNow() { putOff = true }

    /// Turns the coach's reading off altogether.
    func withdraw() {
        record = nil
        store.save(nil)
    }
}

// MARK: Allowance

/// The day's Claude time as the server last reported it: a band, never a count.
@MainActor @Observable final class AllowanceModel {
    var band: AllowanceBand = .plenty

    /// Under a fifth left: the quiet line above the composer.
    var nearlyDone: Bool { band.level == .low }
    var spent: Bool { band.level == .spent }
    var returns: Date? { band.returns }
}

// MARK: Reach

/// Whether the phone has a connection, and when one returns.
protocol Reaching: Sendable {
    var online: Bool { get }
    /// Yields each change, the current state first.
    func changes() -> AsyncStream<Bool>
}

struct FixedReach: Reaching {
    var online = true
    func changes() -> AsyncStream<Bool> {
        AsyncStream {
            $0.yield(online)
            $0.finish()
        }
    }
}

final class NetworkReach: Reaching, @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var current = true
    private var sinks: [UUID: AsyncStream<Bool>.Continuation] = [:]

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let now = path.status == .satisfied
            let listeners = self.lock.withLock {
                self.current = now
                return Array(self.sinks.values)
            }
            for sink in listeners { sink.yield(now) }
        }
        monitor.start(queue: DispatchQueue(label: "penchant.reach"))
    }

    var online: Bool { lock.withLock { current } }

    func changes() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let id = UUID()
            let now = lock.withLock {
                sinks[id] = continuation
                return current
            }
            continuation.yield(now)
            continuation.onTermination = { [weak self] _ in self?.lock.withLock { self?.sinks[id] = nil } }
        }
    }
}

// MARK: Abilities

/// One request to Claude: the person's message, or a background trigger with no message.
struct CoachAsk: Sendable {
    var messageID: String?
    var text: String
    var trigger: Trigger = .message
    var hint: ParseHint?
}

/// What the router decided on the phone. `ability` nil: the server's router chooses.
struct RoutePlan: Sendable {
    var ability: Ability?
    /// Areas the request cannot be answered without; the area gate asks for any unticked.
    var needs: Set<ConsentArea> = []
    /// Part names to attach up front.
    var parts: [String] = []
}

/// The phone's side of routing (`coach-brain.md` 5.1): skip the server's router when the entry names the ability.
@MainActor protocol CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan
}

/// One ability's phone side: what it attaches, the tools it runs, and the blocks its reply becomes. The client
/// drops any part or tool result outside the consent and writes the "what I read" line; an ability does neither.
@MainActor protocol AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea>
    /// The parts for round 0, by name. `attach`: the names the router asked for.
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart]
    /// A tool the specialist asked the phone to run. `areas`: the consent now.
    func tool(_ call: ToolCall, areas: Set<ConsentArea>, context: PhoneTierContext) async -> ToolResult
    /// The reply as blocks. Proposed actions are checked and run here, through `context.journal.run`; a change
    /// shows only as the receipt of an action that ran.
    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock]
}

extension AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<ConsentArea> { [] }
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] { [:] }
    func tool(_ call: ToolCall, areas: Set<ConsentArea>, context: PhoneTierContext) async -> ToolResult {
        ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
    }
    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        ReplyBlocks.plain(outcome.reply)
    }
}

/// The reply's prose, and each block this build cannot draw as its `alt` sentence.
enum ReplyBlocks {
    static func plain(_ reply: Reply?) -> [CoachBlock] {
        guard let reply else { return [] }
        let text = reply.text.isEmpty ? [] : [CoachBlock(.text(reply.text))]
        return text + reply.blocks.filter { !$0.alt.isEmpty }.map { CoachBlock(.text($0.alt), id: $0.id) }
    }
}

/// Bridges an ability's main-actor tool runner to the client.
struct HandlerTools: PhoneTools {
    let body: @Sendable (ToolCall, Set<ConsentArea>) async -> ToolResult
    init(_ body: @escaping @Sendable (ToolCall, Set<ConsentArea>) async -> ToolResult) { self.body = body }
    func run(_ call: ToolCall, areas: Set<ConsentArea>) async -> ToolResult { await body(call, areas) }
}

// MARK: The centre

/// One "what I read" line with its date, for Settings › Privacy › What leaves the device.
struct ReadEntry: Codable, Equatable, Sendable, Identifiable {
    var id = UUID().uuidString
    var at: Date
    var line: ReadLine
}

/// A message kept for a connection, so a quit loses nothing typed.
struct KeptMessage: Codable, Equatable, Sendable {
    var id: String
    var text: String
    var since: Date
}

@MainActor @Observable final class CoachCenter {
    let consent: ConsentModel
    let allowance = AllowanceModel()
    /// The last twenty lines, newest first.
    private(set) var readLines: [ReadEntry] = []
    /// Messages kept for a connection when the app last closed.
    private(set) var kept: [KeptMessage] = []

    @ObservationIgnored let client: CoachClient
    @ObservationIgnored let reach: any Reaching
    @ObservationIgnored var router: any CoachRouting = CoachRouter()
    @ObservationIgnored private let journal: JournalModel
    @ObservationIgnored private let readFile: SealedDeviceFile?
    @ObservationIgnored private let keptFile: SealedDeviceFile?

    /// A message under this age is sent by itself when the connection returns; an older one waits for "Send now".
    static let sendsAlone: TimeInterval = 10 * 60
    static let readLinesKept = 20

    init(
        journal: JournalModel, transport: any CoachTransport, reach: any Reaching = FixedReach(),
        consent: any ConsentStoring, refreshToken: @escaping @Sendable () async -> Bool = { false }
    ) {
        self.journal = journal
        self.reach = reach
        self.consent = ConsentModel(store: consent, clock: journal.clock)
        client = CoachClient(transport: transport, refreshToken: refreshToken)
        // Both hold journal content (what was typed, what was read), so both are sealed.
        readFile = journal.deviceFile("coach-read-lines")
        keptFile = journal.deviceFile("coach-waiting")
        readLines = readFile?.read([ReadEntry].self) ?? []
        kept = keptFile?.read([KeptMessage].self) ?? []
    }

    /// The ability's phone side. `nil` (the server's router will choose) is handled as the general coach.
    func handler(for ability: Ability?) -> any AbilityHandling {
        switch ability {
        case .log: WordsToEntries()
        case .ask: QuickQuestions()
        case .notes: NoteTags()
        case .tags: TagTidy()
        case .names: HabitNames()
        case .talk, .look, .letter, .week, .some(.none), nil: GeneralCoach()
        }
    }

    func gate(needs: Set<ConsentArea>) async -> Gate {
        await client.gate(
            verified: journal.account.emailVerified, consent: consent.record, needs: needs, online: reach.online)
    }

    /// The small context sent on every call. The client strips whatever the consent does not cover.
    func card(hint: ParseHint?, thread: [CoachMessage], context: PhoneTierContext) -> ContextCard {
        let recent = thread.suffix(12).compactMap { message -> CardTurn? in
            // A phone-tier turn is never sent: nothing leaves for what the phone answered.
            let claude: Ability?
            switch message.from {
            case .coach:
                guard case .claude(let ability) = message.answeredBy else { return nil }
                claude = ability
            case .person:
                let answered = thread.contains { reply in
                    guard reply.answers == message.id, case .claude = reply.answeredBy else { return false }
                    return true
                }
                guard answered else { return nil }
                claude = nil
            }
            let text = message.blocks.compactMap { if case .text(let words) = $0.kind { words } else { nil } }
                .joined(separator: " ")
            guard !text.isEmpty else { return nil }
            let areas = thread.first { $0.answers == message.id }?.read?.areas ?? message.read?.areas ?? []
            return CardTurn(who: message.from == .person ? .person : .coach, ability: claude, text: text, areas: areas)
        }
        let habits = journal.habits.enumerated().map { index, habit in
            CardHabit(n: index + 1, name: habit.name, unit: journal.amountWords(1, of: habit), archived: habit.archived)
        }
        return ContextCard(
            now: journal.clock(), timeZone: journal.timeZone.identifier, locale: journal.locale.identifier,
            units: context.settings.units.rawValue, country: journal.locale.region?.identifier, areas: [],
            has: ["mood": !(journal.records[.moods] ?? []).isEmpty, "notes": !journal.dayNotes.isEmpty],
            habits: habits, needs: journal.walkThrough.map { "\($0.kind)" }, recent: Array(recent.suffix(6)))
    }

    func recordRead(_ line: ReadLine, at: Date) {
        readLines = Array(([ReadEntry(at: at, line: line)] + readLines).prefix(Self.readLinesKept))
        readFile?.write(readLines)
    }

    func keepWaiting(_ messages: [CoachMessage]) {
        kept = messages.compactMap { message in
            guard let since = message.waitingSince else { return nil }
            let text = message.blocks.compactMap { if case .text(let words) = $0.kind { words } else { nil } }
                .joined(separator: "\n")
            return KeptMessage(id: message.id, text: text, since: since)
        }
        keptFile?.write(kept)
    }

    /// Whether a kept message sends by itself when the connection returns.
    func sendsAlone(_ since: Date) -> Bool { journal.clock().timeIntervalSince(since) < Self.sendsAlone }
}
