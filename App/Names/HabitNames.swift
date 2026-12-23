import Actions
import CoachPhone
import Foundation
import Store

// Owner 9. Other names for a habit, filled by Claude in the background when a habit is made or renamed, while the
// coach is allowed. One small call per habit; only the habit's name and unit leave.

@MainActor struct HabitNames: AbilityHandling {
    /// Watches for a new or renamed habit and fills its other names. Sends nothing until the consent is given.
    static func attach(_ journal: JournalModel, _ coach: CoachCenter) {
        NameWatcher(journal: journal, coach: coach).start()
    }

    /// The turn is never shown in the conversation.
    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] { [] }
}

/// What this phone remembers between launches. Sealed: it holds habit names.
private struct NameMemory: Codable, Equatable {
    /// Each habit's name, as a key, when last seen: a change is a rename.
    var known: [String: String]
    /// Habits made or renamed and not yet asked about, oldest first.
    var pending: [String] = []
    /// Every name Claude has added to a habit, as keys: one the person removed is never added again.
    var offered: [String: [String]] = [:]
}

@MainActor private final class NameWatcher {
    private weak var journal: JournalModel?
    private weak var coach: CoachCenter?
    private let file: SealedDeviceFile?
    private var memory: NameMemory?
    private var sending = false

    /// The server promises at most ten.
    static let mostPerCall = 10

    init(journal: JournalModel, coach: CoachCenter) {
        self.journal = journal
        self.coach = coach
        file = journal.deviceFile(.habitOtherNames)
        memory = file?.read(NameMemory.self)
    }

    func start() {
        track()
        guard let reach = coach?.reach else { return }
        Task { [weak self] in
            for await online in reach.changes() {
                guard let self, self.journal != nil else { return }
                if online { self.sendPending() }
            }
        }
    }

    private func track() {
        follow {
            guard let journal = self.journal, let coach = self.coach else { return false }
            _ = (journal.loaded, journal.habits, coach.consent.record)
            return true
        } then: {
            guard let journal = self.journal else { return }
            self.notice(journal)
            self.sendPending()
        }
    }

    private func notice(_ journal: JournalModel) {
        guard journal.loaded else { return }
        var now: [String: String] = [:]
        for habit in journal.habits where !habit.locked { now[habit.id] = key(habit.name) }
        guard var next = memory else {
            // The first look: habits that already exist were neither made nor renamed.
            save(NameMemory(known: now))
            return
        }
        for (id, name) in now where next.known[id] != name && !next.pending.contains(id) { next.pending.append(id) }
        next.known = now
        next.pending.removeAll { now[$0] == nil }
        next.offered = next.offered.filter { now[$0.key] != nil }
        if next != memory { save(next) }
    }

    private func sendPending() {
        guard !sending, let first = memory?.pending.first else { return }
        sending = true
        Task {
            defer { sending = false }
            var next: String? = first
            while let id = next, let journal, let coach {
                guard await ask(id, journal: journal, coach: coach) else { return }
                if var done = memory {
                    done.pending.removeAll { $0 == id }
                    save(done)
                }
                next = memory?.pending.first
            }
        }
    }

    /// False when the gate is shut or the call failed in a way worth trying again: the habit stays pending.
    private func ask(_ id: String, journal: JournalModel, coach: CoachCenter) async -> Bool {
        guard let habit = journal.habit(id), !habit.locked, !habit.archived,
            BuiltInAliases.forName(habit.name) == nil
        else { return true }
        guard await coach.gate(needs: [.habits]) == .open, let consent = coach.consent.record else { return false }

        let sentName = key(habit.name)
        // A card of its own, without the habit list or recent turns, so only this one name and unit leave.
        let card = ContextCard(
            now: journal.clock(), timeZone: journal.timeZone.identifier, locale: journal.locale.identifier,
            units: (journal.locale.measurementSystem == .us ? MassUnits.pounds : .kilograms).rawValue,
            country: journal.locale.region?.identifier, areas: [])
        let part = AttachedPart(
            .habits,
            .object(["name": .string(habit.name), "unit": .string(journal.amountWords(1, of: habit))]),
            count: "1 habit name")
        let input = TurnInput(ability: .names, trigger: .habitNames, text: nil, card: card, parts: ["habit": part])

        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome else { return false }
        switch outcome.reason {
        case .offline, .stopped:
            return false
        case .ok:
            coach.recordRead(outcome.read, at: journal.clock())
        case .timeout, .busy, .enough, .noConsent, .areaMissing, .unverified, .apiError, .appCheck:
            coach.recordRead(outcome.read, at: journal.clock())
            return false
        default:
            coach.recordRead(outcome.read, at: journal.clock())
            return true
        }

        let names = (outcome.reply?.actions ?? []).filter { $0.tool == "habit.names" }.flatMap { action -> [String] in
            guard case .object(let fields) = action.input, case .array(let list)? = fields["names"] else { return [] }
            return list.compactMap { if case .string(let name) = $0 { name } else { nil } }
        }
        // Renamed while the call ran: the new name is pending and asks again.
        guard let fresh = journal.habit(id), key(fresh.name) == sentName, !fresh.locked else { return true }
        await merge(Array(names.prefix(Self.mostPerCall)), into: fresh, journal: journal)
        return true
    }

    private func merge(_ names: [String], into habit: Habit, journal: JournalModel) async {
        let current = habit.aliases ?? []
        let offered = Set(memory?.offered[habit.id] ?? [])
        // A word two habits share would make the parser ask "Which one?".
        let taken = Set(
            journal.habits.filter { $0.id != habit.id && !$0.locked }
                .flatMap { [$0.name] + ($0.aliases ?? []) }.map(key))
        var have = Set(current.map(key)).union([key(habit.name)])
        var added: [String] = []
        for raw in names {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let k = key(name)
            guard !k.isEmpty, TextBound.alias.accepts(name), !have.contains(k), !taken.contains(k),
                !offered.contains(k)
            else { continue }
            have.insert(k)
            added.append(name)
        }
        // The edit refuses a list over the cap whole, so the person's own names stay and only what fits is added.
        added = Array(added.prefix(max(0, Limits.maxAliases - current.count)))
        guard !added.isEmpty else { return }

        var input = HabitEdit.Input(habitId: habit.id)
        input.aliases = .set(current + added)
        // Quiet, like the built-in fill: no Undo bar, no receipt.
        guard
            let receipt = try? await journal.runner.run(
                HabitEdit.self, input, ctx: journal.context(via: .coach), confirmed: true),
            case .applied = receipt.outcome
        else { return }
        if var next = memory {
            next.offered[habit.id] = offered.union(added.map(key)).sorted()
            save(next)
        }
    }

    private func save(_ next: NameMemory) {
        memory = next
        file?.write(next)
    }

    private func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}
