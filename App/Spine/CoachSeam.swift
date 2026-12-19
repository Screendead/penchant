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

/// Where the consent record lives. It is switches, not journal content: plaintext, one per account. The server reads
/// `{version, areas, at}` from `accountState/{uid}.consent`; `AccountConsentStore` (App/Live) keeps it there.
protocol ConsentStoring: Sendable {
    func load() -> ConsentRecord?
    func save(_ record: ConsentRecord?)
    /// The record as the server holds it, each time it changes there: another phone, or the first read.
    func changes() -> AsyncStream<ConsentRecord?>
    /// Returns once the last save has reached the server, has failed, or has taken too long.
    func settle() async
}

extension ConsentStoring {
    func changes() -> AsyncStream<ConsentRecord?> { AsyncStream { $0.finish() } }
    func settle() async {}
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
    private(set) var record: ConsentRecord? { didSet { changed?(record) } }
    /// "Not now" was tapped on this phone since launch.
    private(set) var putOff = false
    /// The frozen app's switches a switch-off could not reach; tried again with the next change.
    private(set) var frozenKept: FrozenShares = []

    /// Called with the record after every change, from this phone or the server.
    @ObservationIgnored var changed: (@MainActor (ConsentRecord?) -> Void)?
    @ObservationIgnored private let store: any ConsentStoring
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored nonisolated(unsafe) private var listener: Task<Void, Never>?
    @ObservationIgnored var frozen: (any FrozenSwitching)?
    @ObservationIgnored private var lastSwitchOff: Task<Void, Never>?

    init(store: any ConsentStoring, clock: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.clock = clock
        frozen = store as? any FrozenSwitching
        record = store.load()
        let changes = store.changes()
        listener = Task { [weak self] in
            for await next in changes {
                guard let self else { return }
                if self.record != next { self.record = next }
            }
        }
    }

    deinit { listener?.cancel() }

    /// Waits for the last change to reach the server, so a turn sent straight after Enable or Allow is not refused.
    func settle() async { await store.settle() }

    var given: Bool { record != nil }
    func ticked(_ area: CoachArea) -> Bool { record?.areas.contains(area) ?? false }

    /// Enable: every area.
    func enable() { save(Set(CoachArea.allCases)) }

    /// "Choose what" then Save, and each switch on the Privacy page.
    func save(_ areas: Set<CoachArea>) {
        let before = record?.areas ?? []
        record = ConsentRecord(areas: areas, at: clock())
        store.save(record)
        turnOffFrozen(FrozenShares(before.subtracting(areas)), keepingOn: FrozenShares(areas))
    }

    /// The area gate's "Allow": ticks it on the stored record. Nothing is sent one time only.
    func allow(_ areas: Set<CoachArea>) { save((record?.areas ?? []).union(areas)) }

    func set(_ area: CoachArea, _ on: Bool) {
        var areas = record?.areas ?? []
        if on { areas.insert(area) } else { areas.remove(area) }
        save(areas)
    }

    func notNow() { putOff = true }

    /// Turns the coach's reading off altogether.
    func withdraw() {
        record = nil
        store.save(nil)
        turnOffFrozen(.all, keepingOn: [])
    }

    /// Never turns a frozen switch on. Findings shares the habits switch, so unticking it turns that off too.
    private func turnOffFrozen(_ unticked: FrozenShares, keepingOn ticked: FrozenShares) {
        let off = unticked.union(frozenKept).subtracting(ticked)
        frozenKept = []
        guard let frozen, !off.isEmpty else { return }
        let before = lastSwitchOff
        lastSwitchOff = Task { [weak self] in
            await before?.value
            do { try await frozen.turnOff(off) } catch { self?.frozenKept.formUnion(off) }
        }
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
    var needs: Set<CoachArea> = []
    /// Part names to attach up front.
    var parts: [String] = []
}

/// The phone's side of routing (`coach-brain.md` 5.1): skip the server's router when the entry names the ability.
@MainActor protocol CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan
}

/// One ability's phone side: what it attaches, the tools it runs, and the blocks its reply becomes. The client
/// drops any part or tool result outside the consent and writes the "what I read" line; an ability does neither.
@MainActor protocol AbilityHandling: Sendable {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea>
    /// The parts for round 0, by name. `attach`: the names the router asked for.
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart]
    /// A tool the specialist asked the phone to run. `areas`: the consent now.
    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult
    /// The reply as blocks. Proposed actions are checked and run here, through `context.journal.run`; a change
    /// shows only as the receipt of an action that ran.
    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock]
}

extension AbilityHandling {
    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [] }
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] { [:] }
    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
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
    let body: @Sendable (ToolCall, Set<CoachArea>, Ability?) async -> ToolResult
    init(_ body: @escaping @Sendable (ToolCall, Set<CoachArea>, Ability?) async -> ToolResult) { self.body = body }
    func run(_ call: ToolCall, areas: Set<CoachArea>, ability: Ability?) async -> ToolResult {
        await body(call, areas, ability)
    }
}

// MARK: The centre

/// One "what I read" line with its date, for Settings › Privacy › What leaves the device.
struct ReadEntry: Codable, Equatable, Sendable, Identifiable {
    var id = UUID().uuidString
    var at: Date
    var line: ReadLine
}

/// A message kept for a connection or the allowance, so a quit loses nothing typed.
struct KeptMessage: Codable, Equatable, Sendable {
    var id: String
    var text: String
    var since: Date
    /// Kept for the allowance: when it sends. Optional so files written before it still decode.
    var until: Date?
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
        journal.account.consentGivenAt = Self.givenAt(self.consent.record) ?? journal.account.consentGivenAt
        self.consent.changed = { [weak journal] record in journal?.account.consentGivenAt = Self.givenAt(record) }
        // Both hold journal content (what was typed, what was read), so both are sealed.
        readFile = journal.deviceFile("coach-read-lines")
        keptFile = journal.deviceFile("coach-waiting")
        readLines = readFile?.read([ReadEntry].self) ?? []
        kept = keptFile?.read([KeptMessage].self) ?? []
    }

    /// The ability's phone side. `nil` (the server's router will choose) is handled as the general coach until the
    /// server names the routed ability; tools and the reply then go to that ability's handler.
    func handler(for ability: Ability?) -> any AbilityHandling {
        switch ability {
        case .log: WordsToEntries()
        case .ask: QuickQuestions()
        case .notes: NoteTags()
        case .tags: TagTidy()
        case .names: HabitNames()
        case .talk, nil: TalkCoach()
        case .look, .letter, .week, .some(.none): GeneralCoach()
        }
    }

    func gate(needs: Set<CoachArea>) async -> Gate {
        await consent.settle()
        return await client.gate(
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
            let areas = thread.first { $0.answers == message.id && $0.read != nil }?.read?.areas ?? message.read?.areas ?? []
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
            return KeptMessage(id: message.id, text: text, since: message.keptSince ?? since, until: message.keptUntil)
        }
        keptFile?.write(kept)
    }

    /// Puts back the messages kept when the app last closed, with their times, into an empty thread.
    func restoreKept(into conversation: ConversationModel) {
        guard conversation.messages.isEmpty else { return }
        for message in kept {
            conversation.append(
                .person, [CoachBlock(.text(message.text))], waitingSince: message.since, keptUntil: message.until,
                id: message.id)
        }
    }

    /// When consent was given, for the Needs: the record's time.
    static func givenAt(_ record: ConsentRecord?) -> Date? {
        record.map { Date(timeIntervalSince1970: TimeInterval($0.at) / 1000) }
    }

    /// Whether a kept message sends by itself when the connection returns.
    func sendsAlone(_ since: Date) -> Bool { journal.clock().timeIntervalSince(since) < Self.sendsAlone }
}
