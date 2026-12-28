import Foundation
import Observation
import Store
import UIKit

/// Which habits this phone writes to Apple Health, and the keeping of Health in step with their entries. It works
/// from what the journal already holds, however an entry came, and makes one Health call at a time, in order: a delete
/// sent while its entry's save was in flight would find nothing and leave the sample.
@MainActor @Observable final class HabitHealth {
    /// The habits switched on, on this phone, for this person.
    private(set) var chosen: Set<String>
    /// What Health last said of each type; none until it has answered.
    private var permissions: [HealthWriteKind: HealthWritePermission] = [:]

    @ObservationIgnored private weak var journal: JournalModel?
    @ObservationIgnored private let writer: any HealthWriting
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let key: String
    @ObservationIgnored private let file: SealedDeviceFile?
    @ObservationIgnored private var written: HealthWritten
    /// Entries an action deleted: not written again while the journal's list still holds them.
    @ObservationIgnored private var deleted: Set<String> = []
    /// Those whose sample is still to be removed.
    @ObservationIgnored private var toDelete: Set<String> = []
    /// Entries an Undo made again, not yet in the journal's list.
    @ObservationIgnored private var restored: Set<String> = []
    @ObservationIgnored private var seen: Set<String> = []
    @ObservationIgnored private var removals: [(habit: String, done: CheckedContinuation<Bool, Never>)] = []
    @ObservationIgnored private var working: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var running = false
    /// Moves at each start, which ends the run before it.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var fronted: Task<Void, Never>?

    /// The older app's choice, which it kept under this key.
    static func olderKey(_ uid: String) -> String { "flutter.healthWrite.\(uid)" }
    static func key(_ uid: String) -> String { "habitHealth.\(uid)" }

    init(journal: JournalModel, writer: any HealthWriting, defaults: UserDefaults?) {
        self.journal = journal
        self.writer = writer
        self.defaults = defaults
        key = Self.key(journal.uid)
        if let kept = defaults?.stringArray(forKey: key) {
            chosen = Set(kept)
        } else {
            let older = defaults?.stringArray(forKey: Self.olderKey(journal.uid)) ?? []
            chosen = Set(older)
            defaults?.set(older.sorted(), forKey: key)
        }
        file = journal.deviceFile(.healthWritten)
        written = file?.read(HealthWritten.self) ?? HealthWritten()
        // Heard from the start: an action may run before `start`.
        journal.runner.entryWrites.listen { [weak self] made, deleted in
            Task { @MainActor in self?.heard(made: made, deleted: deleted) }
        }
    }

    var available: Bool { writer.available }

    /// Whether any habit on this phone writes to Health. What is there stays when an account is deleted.
    var writesAny: Bool {
        guard let journal else { return false }
        return journal.habits.contains { chosen.contains($0.id) && HealthWriteKind($0.strength) != nil }
    }

    /// Nil until Health has answered.
    func permission(_ habit: Habit) -> HealthWritePermission? {
        guard let kind = HealthWriteKind(habit.strength) else { return .refused }
        return permissions[kind]
    }

    func isOn(_ habit: Habit) -> Bool { chosen.contains(habit.id) && (permission(habit) ?? .allowed) == .allowed }

    private func checkPermissions() {
        Task { [weak self, writer] in
            for kind in HealthWriteKind.allCases {
                let now = await writer.permission(kind)
                if let self, permissions[kind] != now { permissions[kind] = now }
            }
        }
    }

    /// Asks Health for the habit's one type, then writes its last 30 days. False, and off, when Health says no.
    func turnOn(_ habit: Habit) async -> Bool {
        guard let kind = HealthWriteKind(habit.strength) else { return false }
        let allowed = await writer.request(kind)
        if allowed { chosen.insert(habit.id) } else { chosen.remove(habit.id) }
        keepChoice()
        permissions[kind] = await writer.permission(kind)
        poke()
        return allowed
    }

    /// Stops writing the habit. What is already in Health stays until `takeOut`.
    func turnOff(_ habitID: String) {
        chosen.remove(habitID)
        keepChoice()
        // Forgotten, so switching it on again writes them all.
        forget(habitID)
    }

    /// Removes everything Penchant wrote for the habit, after whatever is being written now. False when Health would
    /// not let it.
    func takeOut(_ habitID: String) async -> Bool {
        guard running else { return false }
        return await withCheckedContinuation { done in
            removals.append((habitID, done))
            poke()
        }
    }

    // MARK: Keeping Health in step

    func start() {
        guard !running else { return }
        running = true
        generation += 1
        checkPermissions()
        let mine = generation
        follow(settle: .milliseconds(200)) { [weak self] in
            guard let self, running, generation == mine, let journal else { return false }
            _ = (journal.loaded, journal.habits, journal.entries, journal.windowConfirmed, journal.today, chosen)
            poke()
            return true
        }
        // Permission may have changed in Health while the app was behind.
        fronted = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification)
                .map({ _ in })
            {
                guard let self else { return }
                self.checkPermissions()
                self.poke()
            }
        }
    }

    /// Sign-out, an erase or another journal: nothing more goes to Health, and what is there stays.
    func stop() {
        running = false
        fronted?.cancel()
        fronted = nil
        removals.forEach { $0.done.resume(returning: false) }
        removals = []
    }

    /// Waits until Health has what the journal has, for a log from a widget or Siri: the app may be put away as soon
    /// as it answers. `entry` is one the journal's list should come to hold.
    func caughtUp(_ entry: String? = nil) async {
        guard running, !chosen.isEmpty else { return }
        let deadline = ContinuousClock.now + .seconds(2)
        while let entry, journal?.entry(entry) == nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
        poke()
        while working != nil, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func heard(made: [String], deleted gone: [String]) {
        for id in gone {
            deleted.insert(id)
            toDelete.insert(id)
            restored.remove(id)
        }
        // A new entry is found in the journal's list; only one deleted before needs telling.
        for id in made where deleted.remove(id) != nil || written.rows[id]?.gone == true {
            toDelete.remove(id)
            restored.insert(id)
        }
        poke()
    }

    private func poke() {
        guard running else { return }
        again = true
        guard working == nil else { return }
        working = Task { [weak self] in
            while let self, self.running, self.again {
                self.again = false
                await self.pass()
            }
            self?.working = nil
        }
    }

    private func pass() async {
        guard let journal, journal.loaded else { return }
        let before = written
        defer { if written != before { file?.write(written) } }
        while running, !removals.isEmpty {
            let removal = removals.removeFirst()
            let done = await writer.delete(habit: removal.habit)
            if done { forget(removal.habit) }
            removal.done.resume(returning: done)
        }
        for id in toDelete where running {
            if await writer.delete(entry: id) {
                toDelete.remove(id)
                written.rows[id]?.gone = true
            }
        }
        let entries = journal.entries
        let held = journal.days.start(of: journal.windowStart)
        let steps = HealthWrite.steps(
            habits: journal.habits, entries: entries, chosen: chosen, written: written, deleted: deleted,
            restored: restored, seen: seen, since: journal.days.start(of: journal.today.adding(days: 1 - HealthWrite.days)),
            held: held, confirmed: journal.windowConfirmed)
        for entry in entries {
            seen.insert(entry.id)
            restored.remove(entry.id)
        }
        for step in steps where running {
            switch step {
            case .write(let id, let sample):
                // Switched off, or deleted, while the calls before this one ran.
                guard chosen.contains(sample.habitID), !deleted.contains(id) else { continue }
                if await writer.write(sample, entry: id, version: HealthWrite.version(Date())) {
                    written.rows[id] = .init(sample: sample)
                }
            case .delete(let id):
                if await writer.delete(entry: id) { written.rows[id]?.gone = true }
            }
        }
        // What the journal no longer holds can never be compared again; a year of it is kept for a late Undo.
        let oldest = HealthWrite.version(held.addingTimeInterval(-365 * 86_400))
        written.rows = written.rows.filter { $0.value.sample.atMs >= oldest }
    }

    private func forget(_ habitID: String) {
        let before = written
        written.rows = written.rows.filter { $0.value.sample.habitID != habitID }
        if written != before { file?.write(written) }
    }

    private func keepChoice() { defaults?.set(chosen.sorted(), forKey: key) }
}
