import Actions
import CoachPhone
import Engine
import Foundation
import Kit
import Observation
import Store
import UIKit

/// What the Undo bar shows: a change that was made, or the words for one that was refused.
struct UndoOffer: Identifiable, Equatable {
    let id: String
    let words: String
    /// Nil for a refusal, or a change that keeps no undo.
    var token: UndoToken?
    let refused: Bool
    /// A settings change, taken back by the Undo bar as an action's token is.
    var setting: SettingChange? = nil
    /// The entry just logged, which "What was going on?" opens.
    var entryID: String? = nil
    /// What the entry's habit usually goes with, when that was logged with it.
    var detail: String? = nil
    /// What the bar offers on it.
    var steps: [OfferStep] = []
    /// When the coach logged one of the same habit shortly before: Undo is then "Same one".
    var coachHas: Date? = nil
    /// The changes `token`'s was made on top of, taken back after it, newest first: a note, then the answer about it.
    var before: [UndoToken] = []

    /// Whether the bar needs more room than the coach's field gives it, so it lies over the foot of the page.
    var tall: Bool { detail != nil || coachHas != nil }

    /// Whether the bar shows Undo.
    var undoable: Bool { token != nil || setting != nil }
}

/// The row that last changed, for its flash and rolling number.
struct Flash: Equatable {
    let habitID: String
    let tick: Int
}

/// The signed-in person's journal as screens read it, and the one way they change it.
@MainActor @Observable final class JournalModel {
    let uid: String
    let timeZone: TimeZone
    let locale: Locale
    let days: DayModel
    @ObservationIgnored let clock: @Sendable () -> Date
    @ObservationIgnored let runner: ActionRunner
    /// The photos sent to the coach, as read.
    let photos: PhotoShelf
    @ObservationIgnored private let source: any JournalSource
    /// Dinner names typed in the slot picker, waiting for the coach's recipe.
    @ObservationIgnored private(set) lazy var typedDinners = TypedDinners(file: deviceFile(.typedDinners))

    /// Every habit, archived included, oldest first.
    private(set) var habits: [Habit] = []
    /// Entries from `windowStart` on, oldest first.
    private(set) var entries: [Entry] = []
    /// `SessionHost` holds a session, so nothing asks to start one.
    var inSession = false
    /// That session, or the one about to start, for the coach's training part; `SessionHost` sets it.
    @ObservationIgnored var live: (() -> WireValue?)?
    /// Ids of entries written on this phone and not yet on the server.
    private(set) var pending: Set<String> = []
    private(set) var loaded = false
    private(set) var offer: UndoOffer?
    private(set) var flash: Flash?
    /// The bead that last set off for the dial.
    private(set) var arrival: BeadArrival?
    /// Where the Log button is in the window.
    @ObservationIgnored var logButton = CGPoint.zero
    /// Counts Undo taps and refusals, for their haptics.
    private(set) var undone = 0
    private(set) var refusals = 0
    /// Advances when today's plan changes with Undo (`changedToday`) gain or lose one.
    private(set) var planUndos = 0
    /// The born-sealed collections' records from `windowStart` on, oldest first.
    @ObservationIgnored let records = RecordShelves()
    /// What screens read that is worked out from the rest of this model.
    @ObservationIgnored private(set) lazy var derived = JournalDerived(self)
    /// Minutes since 1970, moved on the minute and when the app comes to the front: values that follow the clock read
    /// it, so their readers redraw.
    private(set) var minute: Int
    /// The day as last announced; `today` itself is always the clock's.
    private var turnedTo: DayKey
    @ObservationIgnored private var todayHeld: (day: DayKey, from: Date, to: Date)?
    /// Health's workouts since a time, for the record of training outside the plan; nil in previews.
    @ObservationIgnored var healthWorkouts: ((Date) async -> [HealthWorkout])?
    /// Health's heart rate between two moments, a mean every so many seconds.
    @ObservationIgnored var healthHeart: ((Date, Date, Int) async -> [HeartPoint])?
    /// What this phone writes to Apple Health from the journal; nil where nothing is written (renders, previews).
    var habitHealth: HabitHealth?
    /// Whether any habit on this phone writes to Health. What is there stays when an account is deleted.
    var writesHabitsToHealth: Bool { habitHealth?.writesAny ?? false }
    /// Counts writes to the sealed `health-daily` file through any handle this journal gave out.
    private var healthWrites = 0
    /// What the last of those writes held.
    @ObservationIgnored private var healthHeard: HealthDaily?
    /// The engine's only memory, kept in the sealed device file `need-state` for this sign-in.
    var needState = NeedState() { didSet { needStateFile?.write(NeedStateFile(needState)) } }
    /// What the Needs read about the account; `AppModel` keeps the email half current.
    var account = AccountFacts()
    /// The check-in schedule, set by the check-in owner's scheduler; nil while check-ins are off.
    var checkInFacts: CheckInFacts?
    /// Urges whose "Ask me in 15 minutes?" was accepted on this phone.
    /// Kept, since the app may be closed before the 15 minutes are up; urges are named by id alone.
    var urgeFollowUps: Set<String> = [] {
        didSet { if oldValue != urgeFollowUps { defaults?.set(urgeFollowUps.sorted(), forKey: Self.followUpsKey(uid)) } }
    }
    static func followUpsKey(_ uid: String) -> String { "urge.followUps.\(uid)" }
    /// Every day note, from its own listener.
    private(set) var dayNotes: [DayNote] = []
    /// The household this account is in, as last heard; nil before it is heard and where households are not read.
    private(set) var household: HouseholdView?
    /// The summary this phone last sent, so it never sends the same one twice in a row (JournalHousehold.swift).
    @ObservationIgnored var householdSent: HouseholdSummary?
    @ObservationIgnored private let householdUpkeep = HouseholdUpkeep()
    /// The food shelves as last heard; nil before they are heard and where they are not read (`JournalFood.swift`).
    var foodShelves: FoodShelvesView?
    /// Milk-ladder lowerings made in a household with no connection, acted on here until saved (`JournalFood.swift`).
    var heldLowerings = HeldLowerings()
    @ObservationIgnored var flushingHeld = false
    /// The weigh-in day from Settings, 0 for Monday through 6; nil with none chosen. Kept by `keepsFoodNeeds()`.
    var weighInWeekday: Int?
    /// And its time, in minutes past midnight.
    var weighInMinute = 8 * 60
    /// Cancels an urge's "Still there?" when the urge is taken back; `AppModel` sets the live one.
    @ObservationIgnored var notifier: any Notifying = PreviewNotifier()
    /// Reads the mood vocabulary for `mood.log`'s check; the mood owner sets it once the resource is loaded.
    @ObservationIgnored var knownMoodID: @Sendable (String) -> Bool = { _ in true }
    /// The shipped vocabulary's version, stamped on each new mood; the mood owner sets it with `knownMoodID`.
    @ObservationIgnored var moodVocabulary: Int64 = 1
    /// Whether one entry's amount is over three times the habit's usual one, for `entry.log`'s confirm.
    var farAboveUsual: @Sendable (_ habitID: String, _ amount: Double) -> Bool {
        let typical = derived.typical.value
        return { id, amount in typical[id].map { amount > 3 * $0 } ?? false }
    }
    /// The `coachThread` messages of the last `windowDays` and their paging, for the stored conversation's owner.
    func thread(from: Date) -> AsyncStream<Snapshot<SealedRecord>> { source.records(.coachThread, from: from) }
    /// The day Today shows. The Log flow starts on it.
    var day: DayKey { didSet { widen() } }

    private(set) var windowStart: DayKey
    /// The session logs from before the window, read once the ledger reaches back past it; nil until the server has
    /// given them.
    private(set) var logsBeforeWindow: [SessionLog]?
    /// The weigh-ins from before the window, read once: the last one may be older than it, and the meal guide's aim, the
    /// weigh-in's starting weight and Weight all go by it.
    private(set) var weighInsBeforeWindow: [SealedRecord] = []
    @ObservationIgnored private var readingWeighIns = false
    @ObservationIgnored private var readingLogs = false
    @ObservationIgnored private var logsWaiting = false
    @ObservationIgnored private var heardFromServer: Set<StoreCollection> = []
    @ObservationIgnored private var areasRecorded = false
    @ObservationIgnored private var intakeCopyStarted = false
    /// The launch's one-off app state writes, one after another: each makes the document from the same snapshot.
    @ObservationIgnored private var launchWrites: Task<Void, Never>?
    /// This phone's settings; nil in previews.
    @ObservationIgnored var defaults: UserDefaults?
    /// Mood switched on or off on this phone; nil while the person never touched it.
    var moodSwitched: Bool?
    /// The mood questions not yet settled, where no file is kept.
    @ObservationIgnored var moodAsksHeld: [MoodAsk] = []
    /// What first run chose on this phone; nil for a person it never asked.
    var picked: Set<TrackArea>?
    /// Food switched on or off here, shown until the app state says the same or the write is refused.
    var foodSwitched: Bool?
    @ObservationIgnored var foodSwitches = 0
    @ObservationIgnored var foodSwitchLanded = false
    @ObservationIgnored private var habitsLoaded = false
    @ObservationIgnored private var entriesLoaded = false
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var entriesTask: Task<Void, Never>?
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private(set) var habitsConfirmed = false
    @ObservationIgnored private var otherNamesFilled = false
    @ObservationIgnored private var confirmWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var offerTask: Task<Void, Never>?
    @ObservationIgnored private var heldOffer: UndoOffer?
    @ObservationIgnored private var recordWaiters: [StoreCollection: [CheckedContinuation<Void, Never>]] = [:]
    @ObservationIgnored private let needStateFile: SealedDeviceFile?
    /// Every device file this journal hands out writes through it.
    @ObservationIgnored private let fileGate: DeviceFileGate
    /// When this journal's insights report last ran (`PatternsModel.runReport`).
    @ObservationIgnored let reportUpkeep = ReportUpkeep()
    /// This person's patterns, which the Needs and the strip read. Set by the shell's `patternsUpkeep`.
    @ObservationIgnored weak var patterns: PatternsModel? {
        didSet { if oldValue !== patterns { patternsSet += 1 } }
    }
    /// Read beside `patterns`, which observation cannot see.
    private(set) var patternsSet = 0
    /// The urge each live `urge.log` token made, so its Undo can drop the urge's "Still there?".
    @ObservationIgnored private var urgeOfToken: [String: String] = [:]
    @ObservationIgnored private var settingRestore: (id: String, restore: @MainActor () -> Void)?
    @ObservationIgnored private var olderEntries: Task<WholeRead<Entry>, Never>?
    /// The listen behind `olderEntries` while it waits for the server after an unconfirmed answer.
    @ObservationIgnored private var olderReader: WholeReader<Entry>?
    /// False until the server has confirmed the live window's entries.
    private(set) var windowConfirmed = false
    /// The window has gone `offlineGrace` without the server's word and no read is being refused: the phone is
    /// offline, so a range reads from the cache. A refused read is never offline; it shows as loading while the store
    /// listens again.
    private(set) var offline = false
    /// Listens the server is refusing (a missing index, a rule), by name, with the error code.
    private(set) var readFaults: [String: Int] = [:]
    /// Those refused for `troubleAfter` together, long enough for a few more tries to have failed.
    private var troubled: Set<String> = []
    @ObservationIgnored private var troubleTimers: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var troubleAfter: Duration = .seconds(8)
    @ObservationIgnored private var offlineTimer: Task<Void, Never>?
    @ObservationIgnored private var olderUnconfirmed = false
    @ObservationIgnored private var wholeRecords: [StoreCollection: Task<WholeRead<SealedRecord>, Never>] = [:]
    @ObservationIgnored private var recordReaders: [StoreCollection: WholeReader<SealedRecord>] = [:]
    @ObservationIgnored private var recordsUnconfirmed: Set<StoreCollection> = []
    /// Moves each time a whole-journal read is patched by a write or put right by the server, so a page holding one
    /// reads again.
    var wholeRevision = 0 {
        didSet {
            if logsWaiting || logsBeforeWindow != nil { readLedgerLogs() }
            if heardFromServer.contains(.weighIns) { readWeighIns() }
        }
    }
    /// The latest patch of the whole-journal reads; nil before the first write.
    @ObservationIgnored private(set) var patching: Task<Void, Never>?

    /// The day line's usual-by-now reaches back 8 weeks to the same weekday, so the window holds 8 weeks and a day.
    static let windowDays = 57

    init(
        source: any JournalSource, clock: @escaping @Sendable () -> Date = Date.init, timeZone: TimeZone = .current,
        locale: Locale = .current
    ) {
        self.source = source
        self.clock = clock
        self.timeZone = timeZone
        self.locale = locale
        days = DayModel(timeZone: timeZone)
        uid = source.uid
        runner = ActionRunner(journal: source.journal, sealer: source.sealer)
        photos = PhotoShelf { try await source.photo($0) }
        let today = days.day(containing: clock())
        day = today
        turnedTo = today
        minute = Self.minute(of: clock())
        windowStart = today.adding(days: -Self.windowDays)
        let gate = DeviceFileGate()
        fileGate = gate
        needStateFile = source.deviceFiles.map {
            SealedDeviceFile(directory: $0, uid: source.uid, name: .needState, sealer: source.sealer, gate: gate)
        }
        if let saved = needStateFile?.read(NeedStateFile.self) { needState = saved.state }
        let planUndoFile = source.deviceFiles.map {
            SealedDeviceFile(directory: $0, uid: source.uid, name: .planUndo, sealer: source.sealer, gate: gate)
        }
        heldLowerings =
            source.deviceFiles.flatMap {
                SealedDeviceFile(directory: $0, uid: source.uid, name: .heldLadder, sealer: source.sealer, gate: gate)
                    .read(HeldLowerings.self)
            } ?? HeldLowerings()
        runner.shelf.keepTokens(planUndoFile?.read(), now: clock()) { [weak self] bytes in
            planUndoFile?.write(bytes)
            Task { @MainActor in self?.planUndos += 1 }
        }
        tasks.append(
            Task { [weak self] in
                for await snapshot in source.dayNotes() {
                    guard let self else { return }
                    guard self.heard("dayNotes", snapshot) else { continue }
                    if self.dayNotes != snapshot.rows { self.dayNotes = snapshot.rows }
                }
            })
        tasks.append(
            Task { [weak self] in
                for await snapshot in source.habits() {
                    guard let self else { return }
                    guard self.heard("habits", snapshot) else { continue }
                    if self.habits != snapshot.rows { self.habits = snapshot.rows }
                    self.habitsLoaded = true
                    if !snapshot.fromCache || !snapshot.rows.isEmpty { self.confirmHabits() }
                    if !snapshot.fromCache { self.fillOtherNames() }
                    self.settle()
                }
            })
        listen()
        followClock()
        if let households = source.household(sinceWeek: Self.householdPlansFrom(today, timeZone: timeZone)) {
            tasks.append(
                Task { [weak self] in
                    for await view in households {
                        guard let self else { return }
                        self.heardFault("household", view.fault)
                        // Refused before it was ever heard: a view of nowhere, which would read as living alone.
                        if self.household == nil, view.fault != nil { continue }
                        if self.household != view { self.household = view }
                        self.householdUpkeep.keep(view, door: self.householdDoor)
                        self.keepHouseholdSummary()
                    }
                })
        }
        if let shelves = source.foodShelves() {
            tasks.append(
                Task { [weak self] in
                    for await view in shelves {
                        guard let self else { return }
                        self.heardFault("foodShelves", view.fault)
                        if self.foodShelves == nil, view.fault != nil { continue }
                        if self.foodShelves != view { self.foodShelves = view }
                        self.flushHeldLowerings()
                    }
                })
        }
        let from = days.start(of: windowStart)
        for collection in StoreCollection.allCases where collection.listened {
            tasks.append(
                Task { [weak self] in
                    for await snapshot in source.records(collection, from: collection.perPerson ? .distantPast : from) {
                        guard let self else { return }
                        guard self.heard(collection.rawValue, snapshot) else { continue }
                        let first = self.records[collection] == nil
                        self.records.hear(collection, snapshot.rows)
                        if collection == .appState { self.heardFoodSwitch() }
                        if collection == .weighIns, first { self.readWeighIns() }
                        if collection == .coachState, self.logsBeforeWindow == nil { self.readLedgerLogs() }
                        if first, collection == .coachState || collection == .meals { self.finishTaps() }
                        self.recordWaiters.removeValue(forKey: collection)?.forEach { $0.resume() }
                        if !snapshot.fromCache {
                            if self.heardFromServer.insert(collection).inserted, collection == .coachState || collection == .meals { self.finishTaps() }
                            self.recordAreasOnce()
                            self.copyIntakeOnce()
                        }
                        self.keepHouseholdSummary()
                    }
                })
        }
    }

    /// Before the person ever chose, writes today's rule as their choice, once, so an existing person who logs
    /// meals keeps Food. Waits for the server's word on the app state, meals and coach state: a cached "none" would
    /// record "chosen none".
    private func recordAreasOnce() {
        guard !areasRecorded, heardFromServer.isSuperset(of: [.appState, .meals, .coachState]),
            records[.appState]?.first?.locked != true, appState.areas == nil
        else { return }
        areasRecorded = true
        let food = foodInUse
        afterLaunchWrites { model in
            _ = try? await model.runner.run(
                AreasFirstChoice.self, .init(food: food), ctx: model.context(via: .sheet), confirmed: true)
        }
    }

    /// Copies the frozen app's intake answers into the app state, once per account. Waits for the server's word on
    /// both documents: a cached "no coach state" would mark the copy made with nothing copied.
    private func copyIntakeOnce() {
        guard !intakeCopyStarted, heardFromServer.isSuperset(of: [.appState, .coachState]),
            records[.appState]?.first?.locked != true, records[.coachState]?.first?.locked != true,
            !appState.intakeCopied
        else { return }
        intakeCopyStarted = true
        afterLaunchWrites { model in
            _ = try? await model.runner.run(IntakeCopyOnce.self, .init(), ctx: model.context(via: .sheet), confirmed: true)
        }
    }

    private func afterLaunchWrites(_ work: @escaping @MainActor (JournalModel) async -> Void) {
        let previous = launchWrites
        let next = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await work(self)
        }
        launchWrites = next
        tasks.append(next)
    }

    func heardFromServer(_ collections: Set<StoreCollection>) -> Bool { heardFromServer.isSuperset(of: collections) }

    /// Sends this member's household summary; forgets it when the write is refused, so the next change sends again.
    func sendHouseholdSummary(_ summary: HouseholdSummary, in opened: HouseholdOpened, exists: Bool) {
        householdSent = summary
        let source = source
        tasks.append(
            Task { [weak self] in
                if await !source.putHouseholdSummary(summary, in: opened, exists: exists) {
                    if self?.householdSent == summary { self?.householdSent = nil }
                }
            })
    }

    /// Returns once every born-sealed collection has reported once. Screens never wait on it; seeds and tests do.
    func recordsLoaded() async {
        for collection in StoreCollection.allCases where collection.listened && records[collection] == nil {
            await withCheckedContinuation { recordWaiters[collection, default: []].append($0) }
        }
    }

    /// Stops listening. The model is dropped after this.
    func close() {
        fileGate.shut()
        photos.empty()
        tasks.forEach { $0.cancel() }
        entriesTask?.cancel()
        offerTask?.cancel()
        offlineTimer?.cancel()
        troubleTimers.values.forEach { $0.cancel() }
        olderReader?.stop()
        recordReaders.values.forEach { $0.stop() }
        confirmWaiters.forEach { $0.resume() }
        confirmWaiters = []
        recordWaiters.values.joined().forEach { $0.resume() }
        recordWaiters = [:]
    }

    /// Returns once the first habits and entries have arrived.
    func firstLoad() async {
        if loaded { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Returns once the habits are known to be complete: the server answered, or any habit arrived. An empty list
    /// from the cache alone may be a new phone whose cache has not filled, so it never counts. Offline with an empty
    /// cache this waits until the server is reached.
    func habitsSettled() async {
        if habitsConfirmed { return }
        await withCheckedContinuation { confirmWaiters.append($0) }
    }

    // MARK: Reads

    var today: DayKey {
        _ = turnedTo
        let now = clock()
        if let todayHeld, todayHeld.from <= now, now < todayHeld.to { return todayHeld.day }
        let day = days.day(containing: now)
        todayHeld = (day, days.start(of: day), days.start(of: day.adding(days: 1)))
        return day
    }
    /// Habits that can be logged, oldest first.
    var activeHabits: [Habit] { habits.filter { !$0.archived } }

    func habit(_ id: String) -> Habit? { derived.habitPlaces.value[id].map { habits[$0] } }

    /// Starts, joins, leaves and moves a household; nil where the source has no households.
    var householdDoor: (any HouseholdDoor)? { source.householdDoor }

    /// Backup and restore for this journal; nil where the source has none.
    var backups: (any BackupSource)? { source.backups }

    /// A sealed file of this sign-in's on this phone, which sign-out deletes; nil where the source keeps no files.
    func deviceFile(_ name: DeviceFileName) -> SealedDeviceFile? {
        guard let directory = source.deviceFiles else { return nil }
        var file = SealedDeviceFile(directory: directory, uid: uid, name: name, sealer: source.sealer, gate: fileGate)
        if name == .healthDaily {
            file.wrote = { [weak self] bytes in
                // Decoded on the writer's own thread, which is never the main one: two years of days is a long read.
                let daily = try? JSONDecoder().decode(HealthDaily.self, from: bytes)
                Task { @MainActor in self?.heardHealth(daily) }
            }
        }
        return file
    }

    private func heardHealth(_ daily: HealthDaily?) {
        guard daily == nil || daily != healthHeard else { return }
        healthHeard = daily
        healthWrites += 1
    }

    /// The `health-daily` file as last written, else as it lies on the phone.
    func readHealth() -> HealthDaily? {
        _ = healthWrites
        return healthHeard ?? deviceFile(.healthDaily)?.read(HealthDaily.self)
    }

    /// An erase began: nothing more is written to this phone for the journal, whose folder the erase removes.
    func shutDeviceFiles() { fileGate.shut() }

    /// The erase stopped before anything was removed and the journal is back.
    func reopenDeviceFiles() { fileGate.reopen() }

    func entry(_ id: String) -> Entry? { derived.index.value.places[id].map { entries[$0] } }

    /// A habit's place in creation order, archived habits counted: its colour.
    func slot(of habitID: String) -> Int { derived.habitPlaces.value[habitID] ?? 0 }

    /// The day's entries, oldest first; one habit's when `habitID` is given.
    func entries(on day: DayKey, habitID: String? = nil) -> [Entry] {
        let all = derived.index.value.byDay[day] ?? []
        return habitID.map { id in all.filter { $0.viceID == id } } ?? all
    }

    func amount(of entry: Entry) -> Double { Measure(quantity: Int(entry.quantity), amount: entry.amount).value }

    /// The day's total for a habit.
    func count(of habitID: String, on day: DayKey) -> Double {
        derived.index.value.counts[day]?[habitID] ?? 0
    }

    /// The day's entries as the dial takes them.
    func beads(on day: DayKey) -> [DialBead] { derived.beads.value[day] }

    func makeBeads(on day: DayKey) -> [DialBead] {
        let model = days
        return entries(on: day).map {
            DialBead(
                id: $0.id, minute: model.clockMinutes(of: $0.createdAt.date), slot: slot(of: $0.viceID),
                pending: pending.contains($0.id), size: amount(of: $0) / (derived.usualEntry.value[$0.viceID] ?? 1), label: beadLabel($0))
        }
    }

    /// "Coffee, 1 cup, 07:12".
    private func beadLabel(_ entry: Entry) -> String? {
        guard let habit = habit(entry.viceID) else { return nil }
        return "\(habit.name), \(amountWords(amount(of: entry), of: habit)), \(timeWords(entry.createdAt.date))"
    }

    /// Today's status line: "3 vapes. Usually 4 by now."
    var dayLine: String { derived.dayLine.value }

    /// Back to today, as the bar's Today does.
    func showToday() { day = today }

    /// "3", "1.5": a count in the person's number format. A share of a serving (250 ml of a 175 ml glass) reads as "1.4".
    func number(_ x: Double) -> String {
        let hundredths = x * 100
        let long = abs(hundredths - hundredths.rounded()) > 0.001
        return x.formatted(.number.precision(.fractionLength(0...(long ? 1 : 2))).locale(locale))
    }

    /// "2 glasses", "1 cup": a count in the habit's own unit.
    func amountWords(_ count: Double, of habit: Habit) -> String {
        let one = habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue
        let other = habit.unitLabel ?? habit.unit.rawValue + "s"
        return "\(number(count)) \(count == 1 ? one : other)"
    }

    /// "09:12": a time of day, 24-hour.
    func timeWords(_ date: Date) -> String {
        let minutes = days.clockMinutes(of: date)
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// "Thu 10 Dec": a day.
    func dayWords(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated).day().month(.abbreviated)
        style.calendar = Calendar(identifier: .gregorian)
        return days.start(of: day).addingTimeInterval(12 * 3600).formatted(style).replacingOccurrences(of: ",", with: "")
    }

    /// When a new entry on `day` is stamped unless the person picks a time: nil (now) today, else that day at the
    /// present clock time.
    func defaultTime(on day: DayKey) -> Date? {
        if day == today { return nil }
        return days.start(of: day).addingTimeInterval(Double(days.clockMinutes(of: clock())) * 60)
    }

    // MARK: M2's records

    var urges: [Urge] { derived.urges.value }
    var moods: [Mood] { derived.moods.value }
    /// Answered check-ins; a record's id is its prompt's.
    var checkIns: [SealedRecord] { records[.checkIns] ?? [] }
    var weighIns: [(id: String, weighIn: WeighIn)] { derived.weighIns.value }
    var sessionLogs: [SessionLog] { derived.sessionLogs.value }
    var dayStates: [DayState] { derived.dayStates.value }

    func urge(_ id: String) -> Urge? { urges.first { $0.id == id } }
    func mood(_ id: String) -> Mood? { moods.first { $0.id == id } }

    func urges(on day: DayKey) -> [Urge] { urges.filter { days.day(containing: $0.createdAt.date) == day } }
    func moods(on day: DayKey) -> [Mood] { moods.filter { days.day(containing: $0.createdAt.date) == day } }

    /// The day's note, nil when it has none.
    func dayNote(on day: DayKey) -> DayNote? { dayNotes.last { $0.day == day.text } }

    /// "82.4 kg", "181.7 lb": a stored weight in the person's units.
    func weightWords(kg: Double, units: MassUnits) -> String {
        let value = units == .pounds ? kg / 0.45359237 : kg
        return "\(number((value * 10).rounded() / 10)) \(units == .pounds ? "lb" : "kg")"
    }

    // MARK: Needs

    /// Days with a clean-day mark: the day has its answer, whichever habits the mark names.
    private var cleanDays: Set<DayKey> { Set(dayStates.compactMap { DayKey(parsing: $0.day) }) }

    /// Today's Needs from the one engine: every surface reads this.
    var needs: NeedsResult { derived.needs.value }

    func needsInput() -> NeedsInput {
        let answered = Set(checkIns.map { CheckInAnswer.promptID(ofRecord: $0.id, person: uid) })
        let checkIns = checkInFacts.map { facts in
            CheckInFacts(
                windowStart: facts.windowStart, windowEnd: facts.windowEnd,
                moments: facts.moments.map {
                    CheckInMoment(id: $0.id, at: $0.at, answered: $0.answered || answered.contains($0.id), withdrawn: $0.withdrawn)
                })
        }
        var input = NeedsInput(
            habits: habits.map(NeedsHabit.init(habit:)), uses: derived.index.value.uses, cleanDays: cleanDays,
            sessions: TrainingNeeds.sessions(self).filter { !inSession || $0.doneAt != nil }, checkIns: checkIns,
            urges: urges.map {
                UrgeFact(
                    id: $0.id, at: $0.createdAt.date, followUpAccepted: urgeFollowUps.contains($0.id),
                    outcomeSaved: $0.content.outcome != nil)
            },
            account: account)
        FoodNeeds.fill(&input, self)
        input.models = modelOutputs
        return input
    }

    /// The Need kinds with a page to show; the engine gives the walk-through's pages to these alone.
    static let builtKinds: Set<NeedKind> = Set([
        .checkIn, .stillThere, .yesterdaysGaps, .refusedChanges, .logFirstOne, .verifyEmail, .saveRecoveryKey,
        .saveBackup,
    ]).union(TrainingNeeds.builtKinds).union(FoodNeeds.builtKinds)

    /// The walk-through's pages, in the engine's order.
    var walkThrough: [Need] { needs.walkThrough }

    /// Whether this launch opens in the walk-through, not the conversation.
    var opensInWalkThrough: Bool { !walkThrough.isEmpty && needs.opensAtLaunch(state: needState, now: clock()) }

    /// The walk-through's "Not now".
    func notNow() {
        let closing = Set(needs.needs.filter { $0.tier == .closing }.map(\.id))
        needState.notNow = NotNow(at: clock(), closing: closing)
    }

    /// `need.putAway`: until tomorrow, or for good where the kind allows (`until` nil).
    func putAway(_ need: Need, until: Date?) {
        needState.putAway[need.id] = until ?? .distantFuture
        if need.tier == .setUp { needState.setUpClosedAt = clock() }
    }

    // MARK: Changes

    func context(via: LoggedVia) -> ActionContext {
        var ctx = ActionContext(person: uid, locale: locale, timeZone: timeZone, now: clock(), via: via)
        // Late days, as the Needs engine reads "yesterday": a 01:00 entry fills the evening before, so a habit the
        // gaps page offers is never refused as already logged.
        let logged = derived.index.value.lateLogged
        ctx.loggedOn = { logged[$0] ?? [] }
        ctx.knownMoodID = knownMoodID
        ctx.moodVocabulary = moodVocabulary
        ctx.farAboveUsual = farAboveUsual
        ctx.events = eventSource
        planContext(&ctx)
        foodContext(&ctx)
        return ctx
    }

    /// Runs an action and puts its receipt in the Undo bar: the change with Undo, or the refusal's words. A receipt
    /// that needs a confirm is returned and shows nothing. Nil when the device could not save it.
    /// `id`: the document id a surface minted at its tap, so the same request run twice writes one record.
    @discardableResult
    func run<A: Action>(
        _ action: A.Type, _ input: A.Input, via: LoggedVia = .sheet, confirmed: Bool = false, id: String? = nil
    ) async -> ActionReceipt? {
        var ctx = context(via: via)
        if let id { ctx.newID = { id } }
        let receipt: ActionReceipt
        do {
            receipt = try await runner.run(action, input, ctx: ctx, confirmed: confirmed)
        } catch {
            let words =
                error as? ShelfError == .notReached
                ? "Not saved. Your household needs a connection for this." : "That wasn't saved. Try it again."
            show(UndoOffer(id: UUID().uuidString, words: words, token: nil, refused: true))
            return nil
        }
        switch receipt.outcome {
        case .applied:
            refreshWhole(receipt.refs)
            if receipt.action == UrgeLog.id, let token = receipt.undo,
                let urge = receipt.refs.first(where: { $0.collection == .urges })
            {
                urgeOfToken[token.id] = urge.id
            }
            if via == .sheet, [MealLog.id, WeightLog.id, WorkoutLog.id].contains(receipt.action) { savedByHand += 1 }
            let logged = receipt.action == EntryLog.id ? receipt.refs.first { $0.collection == .activities }?.id : nil
            let coachs = [.coach, .spoken, .food].contains(via) ? nil : (input as? EntryLog.Input).flatMap { coachHas($0.habitId, at: $0.at ?? ctx.now, tap: logged) }
            // As the older app says it, in place of what was logged: that it is safe here is the news.
            let words = offline && !receipt.refs.isEmpty ? "Saved on this device. It will sync when you are back online." : receipt.words
            let entry = logged == nil ? nil : input as? EntryLog.Input
            show(UndoOffer(
                id: receipt.id, words: words, token: receipt.undo, refused: false, entryID: logged, detail: entry.flatMap { usualWords($0, receipt) },
                steps: via == .coach ? [] : coachs == nil ? offerSteps(input, receipt) : logged.map { [.wentOn(entry: $0)] } ?? [], coachHas: coachs))
        case .refused: show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: true))
        case .needsConfirm: break
        }
        return receipt
    }

    /// Gives each habit that never had other names the built-in ones for its name, once a session, from the server's
    /// list (a cached one may be missing a name another device took). Quiet: no Undo bar, no receipt.
    private func fillOtherNames() {
        guard !otherNamesFilled else { return }
        otherNamesFilled = true
        let habits = habits
        tasks.append(
            Task { [weak self] in
                var known = habits
                for habit in habits where habit.aliases == nil && !habit.locked {
                    guard let self, let names = BuiltInAliases.fill(habit.name, besides: known, except: habit.id),
                        !names.isEmpty
                    else { continue }
                    var input = HabitEdit.Input(habitId: habit.id)
                    input.aliases = .set(names)
                    _ = try? await self.runner.run(HabitEdit.self, input, ctx: self.context(via: .sheet), confirmed: true)
                    if let i = known.firstIndex(where: { $0.id == habit.id }) { known[i].aliases = names }
                }
            })
    }

    /// The row's +1: one of `habit` now, whichever day was showing, so Today comes back to today to show it. `from`: where
    /// it was tapped, in the window.
    @discardableResult
    func logOne(_ habit: Habit, from place: CGPoint? = nil) async -> ActionReceipt? {
        let id = ActionContext.firestoreID()
        if day != today { showToday() }
        arrives(id, from: place)
        let receipt = await run(EntryLog.self, .init(habitId: habit.id, quantity: 1), via: .oneTap, id: id)
        if receipt?.outcome == .applied { flash = Flash(habitID: habit.id, tick: (flash?.tick ?? 0) + 1) }
        return receipt
    }

    /// The entry on its way to the dial, until it has landed.
    func arrives(_ id: String, from place: CGPoint?) {
        arrival = BeadArrival(id: id, from: place ?? logButton)
        Task { [weak self] in
            // Longer than a mood asked on the way.
            try? await Task.sleep(for: .seconds(120))
            if self?.arrival?.id == id { self?.arrival = nil }
        }
    }

    /// Counts meals, weigh-ins and workouts saved on their own pages: each has the theme's saved moment, as an entry has.
    private(set) var savedByHand = 0

    /// Taps made outside the app are being given what they usually go with; `finishAgain` when asked meanwhile.
    @ObservationIgnored var finishing: Task<Void, Never>?
    @ObservationIgnored var finishAgain = false

    /// The server's own word on the last days, for `finishTaps`; nil when it does not answer.
    func lately(entriesFrom: Date, mealsFrom: Date) async -> Lately? { await source.lately(entriesFrom: entriesFrom, mealsFrom: mealsFrom) }

    /// Whether the server says entry `id` is not there.
    func isGone(_ id: String) async -> Bool { await source.isGone(entry: id) }

    /// Marks a row as just changed, for a flow that logged through `run`.
    func flashRow(_ habitID: String) { flash = Flash(habitID: habitID, tick: (flash?.tick ?? 0) + 1) }

    /// The Undo bar's Undo.
    func takeBack() async {
        guard let current = offer else { return }
        if current.setting != nil {
            offer = nil
            undone += 1
            if let held = settingRestore, held.id == current.id { held.restore() }
            settingRestore = nil
            return
        }
        guard let token = current.token else { return }
        offer = nil
        undone += 1
        for token in [token] + current.before {
            guard let receipt = await undo(token, via: .sheet) else { return }
            if case .refused = receipt.outcome {
                return show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: true))
            }
        }
    }

    /// The one way a change is taken back, from the Undo bar or a receipt in the conversation. Taking back an urge
    /// also drops its pending "Still there?". Nil when the device could not run it.
    @discardableResult
    func undo(_ token: UndoToken, via: LoggedVia) async -> ActionReceipt? {
        guard let receipt = try? await runner.undo(token, ctx: context(via: via)) else { return nil }
        if receipt.outcome == .applied { refreshWhole(receipt.refs) }
        if receipt.outcome == .applied, let urgeID = urgeOfToken.removeValue(forKey: token.id) {
            urgeFollowUps.remove(urgeID)
            await notifier.cancel(ids: [urgeID])
        }
        return receipt
    }

    /// A "Changed today" row's Undo; a refusal's words show in the Undo bar.
    func undoPlanChange(_ token: UndoToken) async {
        if offer?.token?.id == token.id { dismissOffer() }
        undone += 1
        guard let receipt = await undo(token, via: .sheet) else {
            show(UndoOffer(id: UUID().uuidString, words: "That wasn't undone. Try it again.", token: nil, refused: true))
            return
        }
        if case .refused = receipt.outcome {
            show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: true))
        }
    }

    /// The bar's Undo takes `token`'s change back as well.
    func alsoUndoes(_ token: UndoToken?) {
        guard let token, let shown = offer, shown.token != nil else { return }
        offer?.before.append(token)
    }

    /// Says the change now in the bar in better words.
    func reword(_ words: String) {
        guard let now = offer, !now.refused else { return }
        offer = UndoOffer(
            id: now.id, words: words, token: now.token, refused: false, setting: now.setting, entryID: now.entryID, detail: now.detail,
            steps: now.steps, before: now.before)
    }

    /// Words with nothing to undo, where the Undo bar shows.
    func say(_ words: String) { show(UndoOffer(id: UUID().uuidString, words: words, token: nil, refused: true)) }

    /// Puts a settings change in the Undo bar; its Undo calls `restore`.
    func offer(_ change: SettingChange, words: String, restore: @escaping @MainActor () -> Void) {
        let id = UUID().uuidString
        settingRestore = (id, restore)
        show(UndoOffer(id: id, words: words, token: nil, refused: false, setting: change))
    }

    func dismissOffer() {
        offerTask?.cancel()
        offer = nil
    }

    // MARK: The clock

    static func minute(of now: Date) -> Int { Int((now.timeIntervalSince1970 / 60).rounded(.down)) }
    static func nextMinute(after now: Date) -> Date { Date(timeIntervalSince1970: Double(minute(of: now) + 1) * 60) }

    private func followClock() {
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    guard let wait = self.map({ Self.nextMinute(after: $0.clock()).timeIntervalSince($0.clock()) }) else { return }
                    try? await Task.sleep(for: .seconds(wait + 0.05))
                    self?.tick()
                }
            })
        tasks.append(
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: UIApplication.protectedDataDidBecomeAvailableNotification)
                    .map({ _ in })
                {
                    guard let self else { return }
                    self.readWhatTheLockHeld()
                }
            })
        tasks.append(
            Task { [source] in
                for await _ in NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification).map({ _ in }) {
                    source.reopened()
                }
            })
        tasks.append(
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification).map({ _ in }) {
                    self?.finishTaps()
                }
            })
        for name in [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification] {
            tasks.append(
                Task { [weak self] in
                    for await _ in NotificationCenter.default.notifications(named: name).map({ _ in }) {
                        guard let self else { return }
                        self.tick()
                    }
                })
        }
    }

    /// A journal opened on a locked phone (the Watch, Health) read these as absent.
    private func readWhatTheLockHeld() {
        if needStateFile?.missed == true, let saved = needStateFile?.read(NeedStateFile.self) { needState = saved.state }
        if let file = deviceFile(.heldLadder), file.missed, let held = file.read(HeldLowerings.self) { heldLowerings = held }
    }

    /// Announces a new minute and a new day. Today left open past midnight moves on with it, so a +1 lands on the day
    /// the person is in.
    func tick() {
        let now = Self.minute(of: clock())
        guard now != minute else { return }
        minute = now
        let before = turnedTo
        guard today != before else { return }
        turnedTo = today
        if day == before { day = today }
    }

    // MARK: Listening

    func show(_ next: UndoOffer) {
        offer = next
        if next.refused { refusals += 1 }
        countDown()
    }

    /// Stops the bar's time while a question the app asks by itself lies over it, and gives it back once that has
    /// gone, so asking never costs the person their Undo or "What was going on?". A mood given in between is part of the
    /// same log, and goes with it when that is undone.
    func holdOffer(_ hold: Bool) {
        if hold {
            offerTask?.cancel()
            heldOffer = offer
        } else if let held = heldOffer {
            heldOffer = nil
            if offer?.id == held.id {
                countDown()
            } else if held.entryID != nil, let mood = offer, !mood.refused, mood.entryID == nil {
                var back = held
                back.token = mood.token
                back.before = [held.token].compactMap { $0 } + held.before
                show(back)
            }
        }
    }

    /// When the offer's time began, or began again after a question lay over it.
    private(set) var offerSince: Date?

    private func countDown() {
        offerTask?.cancel()
        offerSince = Date()
        guard let shown = offer else { return }
        // The bar stands where the coach is asked: with nothing to take back it is only read, and goes.
        let stays = shown.undoable || shown.refused ? Durations.undoWindow : Durations.noticeWindow
        offerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(stays))
            guard !Task.isCancelled, let self, self.offer?.id == shown.id else { return }
            self.offer = nil
        }
    }

    // MARK: The whole journal

    /// The frozen app's floor for whole-journal reads, its date picker's earliest day.
    static let journalFloor = DateComponents(year: 2000, month: 1, day: 1)
    /// How long a whole-journal read waits for the server before answering from this phone's cache.
    @ObservationIgnored var wholeReadPatience: Duration = .seconds(10)

    /// Every entry from `journalFloor` on, oldest first, for Ask and charts past the window. What lies before the
    /// window is read once per open, never listened to, and held in memory only; the window stays live.
    func allEntries() async -> [Entry] { await wholeEntries().rows }

    /// `allEntries` and whether the server confirmed what lies before the window. A read the server did not
    /// confirm within `wholeReadPatience` answers from the cache and goes on listening: when the server's rows land
    /// they replace it and `wholeRevision` moves. One whose listen has ended is asked again when the server next
    /// confirms the window.
    func wholeEntries() async -> WholeRead<Entry> {
        let task = olderEntries ?? readOlder()
        let older = await task.value
        if olderEntries == task { olderUnconfirmed = !older.confirmed }
        let live = entries
        let ids = Set(live.map(\.id))
        return WholeRead(rows: older.rows.filter { !ids.contains($0.id) } + live, confirmed: older.confirmed && windowConfirmed)
    }

    /// An entry by id wherever it lies: the live window's copy, else read from the store. For a page that opens
    /// an entry older than the window.
    func entry(byID id: String) async -> Entry? {
        if let live = entry(id) { return live }
        return try? await source.journal.entry(id: id)
    }

    /// A born-sealed record by id wherever it lies, as `entry(byID:)`.
    func record(_ collection: StoreCollection, byID id: String) async -> SealedRecord? {
        if let live = records[collection]?.first(where: { $0.id == id }) { return live }
        return try? await source.journal.record(collection, id: id)
    }

    /// Whether `day` lies inside the live window.
    func windowHolds(_ day: DayKey) -> Bool { day >= windowStart }

    /// One page of a habit's entries, newest first, at or before `through`. A page the server refuses is asked for
    /// again until it answers or the page that wants it closes.
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> {
        var tries = 0.0
        while true {
            let page = await source.habitEntries(habitID: habitID, through: through, limit: limit)
            guard let fault = page.fault, !Task.isCancelled else {
                heardFault(Self.pageRead, nil)
                return page.fromCache ? withoutDeleted(page) : page
            }
            heardFault(Self.pageRead, fault)
            try? await Task.sleep(for: .seconds(min(60, pow(2, tries))))
            tries += 1
        }
    }

    /// Firestore's cache, scanned rather than listened to, still gives entries deleted since; the window knows better
    /// for the days it holds.
    private func withoutDeleted(_ page: Snapshot<Entry>) -> Snapshot<Entry> {
        let start = days.start(of: windowStart)
        return Snapshot(rows: page.rows.filter { $0.createdAt.date < start || entry($0.id) != nil }, fromCache: page.fromCache)
    }

    /// Entries from `day` on, oldest first: the window when it reaches back that far, else the whole-journal read.
    func entries(from day: DayKey) async -> [Entry] {
        let start = days.start(of: day)
        let all = day >= windowStart ? entries : await allEntries()
        return all.filter { $0.createdAt.date >= start }
    }

    /// Every record of a born-sealed collection from `journalFloor` on, oldest first, read once per open as
    /// `wholeEntries` reads.
    func allRecords(_ collection: StoreCollection) async -> [SealedRecord] {
        let task = wholeRecords[collection] ?? readAllRecords(collection)
        let read = await task.value
        if wholeRecords[collection] == task {
            if read.confirmed { recordsUnconfirmed.remove(collection) } else { recordsUnconfirmed.insert(collection) }
        }
        let live = records[collection] ?? []
        let ids = Set(live.map(\.id))
        return read.rows.filter { !ids.contains($0.id) } + live
    }

    private func readWeighIns() {
        guard !readingWeighIns else { return }
        readingWeighIns = true
        Task { [weak self] in
            guard let self else { return }
            let all = await allRecords(.weighIns)
            readingWeighIns = false
            if weighInsBeforeWindow != all { weighInsBeforeWindow = all }
        }
    }

    private func readLedgerLogs() {
        guard !readingLogs, let first = coachState.ledger.map(\.ref.day).min(), first < windowStart.text else { return }
        readingLogs = true
        Task { [weak self] in
            guard let self else { return }
            let all = await allRecords(.trainingSessions)
            readingLogs = false
            // Read from the cache alone, a missing log would read as a session owed; the server's rows move
            // `wholeRevision` and this reads again.
            if recordsUnconfirmed.contains(.trainingSessions) { return logsWaiting = true }
            logsWaiting = false
            logsBeforeWindow = all.compactMap(\.sessionLog)
        }
    }

    private func readOlder() -> Task<WholeRead<Entry>, Never> {
        olderReader?.stop()
        let whole = WholeReader(source.entries(from: floor, to: days.start(of: windowStart))) { [weak self] code in
            self?.heardFault(Self.olderListen, code)
        }
        olderReader = whole
        let answer = Task { [wholeReadPatience] in await whole.answer(within: wholeReadPatience) }
        olderEntries = answer
        Task { [weak self] in
            let late = await whole.late()
            guard let self, self.olderReader === whole else { return }
            self.olderReader = nil
            guard let late else { return }
            self.olderEntries = Task { late }
            self.olderUnconfirmed = false
            self.wholeRevision += 1
        }
        return answer
    }

    private func readAllRecords(_ collection: StoreCollection) -> Task<WholeRead<SealedRecord>, Never> {
        recordReaders[collection]?.stop()
        let whole = WholeReader(source.records(collection, from: floor)) { [weak self] code in
            self?.heardFault("older.\(collection.rawValue)", code)
        }
        recordReaders[collection] = whole
        let answer = Task { [wholeReadPatience] in await whole.answer(within: wholeReadPatience) }
        wholeRecords[collection] = answer
        Task { [weak self] in
            let late = await whole.late()
            guard let self, self.recordReaders[collection] === whole else { return }
            self.recordReaders[collection] = nil
            guard let late else { return }
            self.wholeRecords[collection] = Task { late }
            self.recordsUnconfirmed.remove(collection)
            self.wholeRevision += 1
        }
        return answer
    }

    /// The server confirmed the window, so the phone is online: whole reads it did not confirm, whose listen has
    /// ended, are asked again. One still listening lands on its own.
    private func retryUnconfirmedWhole() {
        var retried = false
        if olderUnconfirmed, olderReader == nil {
            olderEntries = nil
            olderUnconfirmed = false
            retried = true
        }
        for c in recordsUnconfirmed where recordReaders[c] == nil {
            wholeRecords[c] = nil
            recordsUnconfirmed.remove(c)
            retried = true
        }
        if retried { wholeRevision += 1 }
    }

    /// Brings the whole-journal reads up to date with records a write just changed: each is read again by id and
    /// replaced, added or dropped. Patches run one after another, each on the read the one before left.
    func refreshWhole(_ refs: [RecordRef]) {
        guard !refs.isEmpty else { return }
        let previous = patching
        patching = Task { [weak self] in
            await previous?.value
            await self?.patchWhole(refs)
        }
    }

    private func patchWhole(_ refs: [RecordRef]) async {
        var patched = false
        for ref in refs {
            if ref.collection == .activities {
                guard olderEntries != nil else { continue }
                let fresh: Entry?
                do { fresh = try await source.journal.entry(id: ref.id) } catch { continue }
                while let task = olderEntries {
                    let read = await task.value
                    // Replaced while this waited: patch the read that replaced it.
                    guard olderEntries == task else { continue }
                    let before = days.start(of: windowStart)
                    var rows = read.rows.filter { $0.id != ref.id }
                    if let fresh, fresh.createdAt.date < before { rows.append(fresh) }
                    rows.sort { $0.createdAt.date < $1.createdAt.date }
                    let next = WholeRead(rows: rows, confirmed: read.confirmed)
                    olderEntries = Task { next }
                    patched = true
                    break
                }
            } else if wholeRecords[ref.collection] != nil {
                let fresh: SealedRecord?
                do { fresh = try await source.journal.record(ref.collection, id: ref.id) } catch { continue }
                while let task = wholeRecords[ref.collection] {
                    let read = await task.value
                    guard wholeRecords[ref.collection] == task else { continue }
                    var rows = read.rows.filter { $0.id != ref.id }
                    if let fresh { rows.append(fresh) }
                    rows.sort { $0.createdAt.date < $1.createdAt.date }
                    let next = WholeRead(rows: rows, confirmed: read.confirmed)
                    wholeRecords[ref.collection] = Task { next }
                    patched = true
                    break
                }
            }
        }
        if patched { wholeRevision += 1 }
    }

    private var floor: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: Self.journalFloor) ?? Date(timeIntervalSince1970: 946_684_800)
    }

    private func widen() {
        guard day < windowStart else { return }
        windowStart = day.adding(days: -Self.windowDays)
        windowConfirmed = false
        listen()
    }

    /// False for a refused read, which keeps the rows already shown. A fault clears only when the server answers.
    private func heard<T>(_ name: String, _ snapshot: Snapshot<T>) -> Bool {
        if let fault = snapshot.fault {
            heardFault(name, fault)
            return false
        }
        if !snapshot.fromCache { heardFault(name, nil) }
        return true
    }

    /// The server's word on a listen: refused with `code`, or answered (nil).
    private func heardFault(_ name: String, _ code: Int?) {
        let before = readFaults[name]
        guard before != code else { return }
        readFaults[name] = code
        if name == Self.windowListen {
            keepOffline()
            if code == nil { wholeRevision += 1 }
        }
        if code == nil {
            troubleTimers.removeValue(forKey: name)?.cancel()
            troubled.remove(name)
        } else if before == nil {
            troubleTimers[name] = Task { [weak self, troubleAfter] in
                try? await Task.sleep(for: troubleAfter)
                guard !Task.isCancelled else { return }
                self?.troubled.insert(name)
            }
        }
    }

    /// What to say of a read the server keeps refusing; nil while none is, and once it answers. The store goes on
    /// asking.
    var readTrouble: String? {
        guard !troubled.isEmpty else { return nil }
        let what =
            if troubled.contains(Self.windowListen) || troubled.contains(Self.olderListen)
                || troubled.contains(Self.pageRead)
            {
                "your entries"
            } else if troubled.contains("habits") {
                "your habits"
            } else if troubled.contains("household") {
                "your household"
            } else if troubled.contains("foodShelves") {
                "your kitchen"
            } else {
                "some of your journal"
            }
        return "Can't reach \(what). Trying again."
    }

    private static let olderListen = "older.entries"
    private static let pageRead = "habitPage"
    private static let windowListen = "entries"
    /// How long the window may go without the server's word before the phone counts as offline.
    static let offlineGrace: Duration = .seconds(3)

    private func keepOffline() {
        if windowConfirmed || readFaults[Self.windowListen] != nil {
            offlineTimer?.cancel()
            offlineTimer = nil
            setOffline(false)
        } else if !offline, offlineTimer == nil {
            offlineTimer = Task { [weak self] in
                try? await Task.sleep(for: Self.offlineGrace)
                guard !Task.isCancelled, let self else { return }
                self.offlineTimer = nil
                if !self.windowConfirmed, self.readFaults[Self.windowListen] == nil { self.setOffline(true) }
            }
        }
    }

    /// Pages holding a range read again, so a loading range turns partial offline and back.
    private func setOffline(_ value: Bool) {
        guard offline != value else { return }
        offline = value
        wholeRevision += 1
    }

    private func listen() {
        entriesTask?.cancel()
        let from = days.start(of: windowStart)
        entriesTask = Task { [weak self, source] in
            for await snapshot in source.entries(from: from, to: .distantFuture) {
                guard let self, !Task.isCancelled else { return }
                guard self.heard(Self.windowListen, snapshot) else { continue }
                // A snapshot that only confirms what is shown redraws nothing.
                if self.entries != snapshot.rows { self.entries = snapshot.rows }
                if self.pending != snapshot.pending { self.pending = snapshot.pending }
                let confirmedNow = !snapshot.fromCache && !self.windowConfirmed
                if self.windowConfirmed == snapshot.fromCache { self.windowConfirmed = !snapshot.fromCache }
                if confirmedNow {
                    self.wholeRevision += 1
                    // What was tapped elsewhere while this was closed is known only now.
                    self.finishTaps()
                }
                if self.windowConfirmed { self.retryUnconfirmedWhole() }
                self.keepOffline()
                self.entriesLoaded = true
                self.settle()
            }
        }
        keepOffline()
    }

    private func confirmHabits() {
        guard !habitsConfirmed else { return }
        habitsConfirmed = true
        confirmWaiters.forEach { $0.resume() }
        confirmWaiters = []
        finishTaps()
    }

    private func settle() {
        guard habitsLoaded, entriesLoaded, !loaded else { return }
        loaded = true
        waiters.forEach { $0.resume() }
        waiters = []
        finishTaps()
    }
}

/// `NeedState` as the `need-state` file holds it.
private struct NeedStateFile: Codable {
    struct ID: Codable, Hashable {
        let kind: String
        let subject: String?
        let day: String

        init(_ id: NeedID) {
            kind = id.kind.rawValue
            subject = id.subject
            day = id.day.text
        }

        var needID: NeedID? {
            guard let kind = NeedKind(rawValue: kind), let day = DayKey(parsing: day) else { return nil }
            return NeedID(kind: kind, subject: subject, day: day)
        }
    }

    struct Away: Codable {
        let id: ID
        let until: Date
    }

    var putAway: [Away]
    var notNowAt: Date?
    var notNowClosing: [ID]
    var setUpClosedAt: Date?

    init(_ state: NeedState) {
        putAway = state.putAway.map { Away(id: ID($0.key), until: $0.value) }
        notNowAt = state.notNow?.at
        notNowClosing = state.notNow.map { $0.closing.map(ID.init) } ?? []
        setUpClosedAt = state.setUpClosedAt
    }

    var state: NeedState {
        NeedState(
            putAway: Dictionary(
                putAway.compactMap { a in a.id.needID.map { ($0, a.until) } }, uniquingKeysWith: { _, last in last }),
            notNow: notNowAt.map { NotNow(at: $0, closing: Set(notNowClosing.compactMap(\.needID))) },
            setUpClosedAt: setUpClosedAt)
    }
}

/// One whole-journal listen. `answer` gives the server's rows, or at the limit the cache's; after an unconfirmed
/// answer the listen goes on, and `late` gives the server's rows when they land (nil when the answer was already
/// confirmed or the listen ended first).
final class WholeReader<T: Sendable>: Sendable {
    private let rows: WholeRows<T>
    private let reading: Task<Void, Never>

    /// `refused` hears each refusal's code, and nil once the server answers.
    init(_ stream: AsyncStream<Snapshot<T>>, refused: @escaping @MainActor @Sendable (Int?) -> Void = { _ in }) {
        let rows = WholeRows<T>()
        self.rows = rows
        reading = Task {
            for await snapshot in stream {
                if let fault = snapshot.fault {
                    await refused(fault)
                    continue
                }
                await rows.heard(snapshot.rows, confirmed: !snapshot.fromCache)
                if !snapshot.fromCache { return await refused(nil) }
            }
        }
    }

    func answer(within patience: Duration) async -> WholeRead<T> {
        _ = await firstWithin(patience, reading)
        return await rows.answer()
    }

    func late() async -> WholeRead<T>? {
        await reading.value
        return await rows.late()
    }

    func stop() { reading.cancel() }
}

private actor WholeRows<T: Sendable> {
    private var latest = WholeRead<T>(rows: [], confirmed: false)
    private var answeredUnconfirmed = false

    func heard(_ rows: [T], confirmed: Bool) { latest = WholeRead(rows: rows, confirmed: confirmed) }

    func answer() -> WholeRead<T> {
        answeredUnconfirmed = !latest.confirmed
        return latest
    }

    func late() -> WholeRead<T>? { answeredUnconfirmed && latest.confirmed ? latest : nil }
}

/// A read of everything before the window, and whether the server confirmed it.
struct WholeRead<T: Sendable>: Sendable {
    var rows: [T]
    var confirmed: Bool
}
