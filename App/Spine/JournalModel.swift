import Actions
import Engine
import Foundation
import Kit
import Observation
import Store

/// What the Undo bar shows: a change that was made, or the words for one that was refused.
struct UndoOffer: Identifiable, Equatable {
    let id: String
    let words: String
    /// Nil for a refusal, or a change that keeps no undo.
    let token: UndoToken?
    let refused: Bool
    /// A settings change, taken back by the Undo bar as an action's token is.
    var setting: SettingChange? = nil
    /// The entry just logged, which "Add a note" opens.
    var entryID: String? = nil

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
    @ObservationIgnored let clock: @Sendable () -> Date
    @ObservationIgnored let runner: ActionRunner
    @ObservationIgnored private let source: any JournalSource
    /// Dinner names typed in the slot picker, waiting for the coach's recipe.
    @ObservationIgnored private(set) lazy var typedDinners = TypedDinners(file: deviceFile(.typedDinners))

    /// Every habit, archived included, oldest first.
    private(set) var habits: [Habit] = []
    /// Entries from `windowStart` on, oldest first.
    private(set) var entries: [Entry] = []
    /// Ids of entries written on this phone and not yet on the server.
    private(set) var pending: Set<String> = []
    private(set) var loaded = false
    private(set) var offer: UndoOffer?
    private(set) var flash: Flash?
    /// Counts Undo taps and refusals, for their haptics.
    private(set) var undone = 0
    private(set) var refusals = 0
    /// Advances when today's plan changes with Undo (`changedToday`) gain or lose one.
    private(set) var planUndos = 0
    /// The born-sealed collections' records from `windowStart` on, oldest first.
    private(set) var records: [StoreCollection: [SealedRecord]] = [:]
    /// The engine's only memory, kept in the sealed device file `need-state` for this sign-in.
    var needState = NeedState() { didSet { needStateFile?.write(NeedStateFile(needState)) } }
    /// What the Needs read about the account; `AppModel` keeps the email half current.
    var account = AccountFacts()
    /// The check-in schedule, set by the check-in owner's scheduler; nil while check-ins are off.
    var checkInFacts: CheckInFacts?
    /// Urges whose "Ask me in 15 minutes?" was accepted on this phone.
    var urgeFollowUps: Set<String> = []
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
    /// Cancels an urge's "Still there?" when the urge is taken back; `AppModel` sets the live one.
    @ObservationIgnored var notifier: any Notifying = PreviewNotifier()
    /// Reads the mood vocabulary for `mood.log`'s check; the mood owner sets it once the resource is loaded.
    @ObservationIgnored var knownMoodID: @Sendable (String) -> Bool = { _ in true }
    /// The shipped vocabulary's version, stamped on each new mood; the mood owner sets it with `knownMoodID`.
    @ObservationIgnored var moodVocabulary: Int64 = 1
    /// Whether one entry's amount is far above the habit's usual, for `entry.log`'s confirm. Set by whoever owns the
    /// usual single entry; until then nothing is far above.
    @ObservationIgnored var farAboveUsual: @Sendable (_ habitID: String, _ amount: Double) -> Bool = { _, _ in false }
    /// The `coachThread` messages of the last `windowDays` and their paging, for the stored conversation's owner.
    func thread(from: Date) -> AsyncStream<Snapshot<SealedRecord>> { source.records(.coachThread, from: from) }
    /// The day Today shows. The Log flow starts on it.
    var day: DayKey { didSet { widen() } }

    @ObservationIgnored private var windowStart: DayKey
    @ObservationIgnored private var heardFromServer: Set<StoreCollection> = []
    @ObservationIgnored private var areasRecorded = false
    @ObservationIgnored private var intakeCopyStarted = false
    /// The launch's one-off app state writes, one after another: each makes the document from the same snapshot.
    @ObservationIgnored private var launchWrites: Task<Void, Never>?
    /// Food switched on or off here, shown until the app state says the same or the write is refused.
    var foodSwitched: Bool?
    @ObservationIgnored var foodSwitches = 0
    @ObservationIgnored var foodSwitchLanded = false
    @ObservationIgnored private var habitsLoaded = false
    @ObservationIgnored private var entriesLoaded = false
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var entriesTask: Task<Void, Never>?
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var habitsConfirmed = false
    @ObservationIgnored private var otherNamesFilled = false
    @ObservationIgnored private var confirmWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var offerTask: Task<Void, Never>?
    @ObservationIgnored private var recordWaiters: [StoreCollection: [CheckedContinuation<Void, Never>]] = [:]
    @ObservationIgnored private let needStateFile: SealedDeviceFile?
    /// Every device file this journal hands out writes through it.
    @ObservationIgnored private let fileGate: DeviceFileGate
    /// When this journal's insights report last ran (`PatternsModel.runReport`).
    @ObservationIgnored let reportUpkeep = ReportUpkeep()
    /// This person's patterns, which the Needs and the strip read. Set by the shell's `patternsUpkeep`.
    @ObservationIgnored weak var patterns: PatternsModel?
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
    @ObservationIgnored private var offlineTimer: Task<Void, Never>?
    @ObservationIgnored private var olderUnconfirmed = false
    @ObservationIgnored private var wholeRecords: [StoreCollection: Task<WholeRead<SealedRecord>, Never>] = [:]
    @ObservationIgnored private var recordReaders: [StoreCollection: WholeReader<SealedRecord>] = [:]
    @ObservationIgnored private var recordsUnconfirmed: Set<StoreCollection> = []
    /// Moves each time a write patches a whole-journal read, so a page holding one reads again.
    private(set) var wholeRevision = 0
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
        uid = source.uid
        runner = ActionRunner(journal: source.journal, sealer: source.sealer)
        let today = DayModel(timeZone: timeZone).day(containing: clock())
        day = today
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
        runner.shelf.keepPlanTokens(planUndoFile?.read(), now: clock()) { [weak self] bytes in
            planUndoFile?.write(bytes)
            Task { @MainActor in self?.planUndos += 1 }
        }
        tasks.append(
            Task { [weak self] in
                for await snapshot in source.dayNotes() {
                    guard let self else { return }
                    guard self.heard("dayNotes", snapshot) else { continue }
                    self.dayNotes = snapshot.rows
                }
            })
        tasks.append(
            Task { [weak self] in
                for await snapshot in source.habits() {
                    guard let self else { return }
                    guard self.heard("habits", snapshot) else { continue }
                    self.habits = snapshot.rows
                    self.habitsLoaded = true
                    if !snapshot.fromCache || !snapshot.rows.isEmpty { self.confirmHabits() }
                    if !snapshot.fromCache { self.fillOtherNames() }
                    self.settle()
                }
            })
        listen()
        if let households = source.household(sinceWeek: Self.householdPlansFrom(today, timeZone: timeZone)) {
            tasks.append(
                Task { [weak self] in
                    for await view in households {
                        guard let self else { return }
                        self.household = view
                        self.householdUpkeep.keep(view, door: self.householdDoor)
                        self.keepHouseholdSummary()
                    }
                })
        }
        if let shelves = source.foodShelves() {
            tasks.append(
                Task { [weak self] in
                    for await view in shelves {
                        self?.foodShelves = view
                        self?.flushHeldLowerings()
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
                        self.records[collection] = snapshot.rows
                        if collection == .appState { self.heardFoodSwitch() }
                        self.recordWaiters.removeValue(forKey: collection)?.forEach { $0.resume() }
                        if !snapshot.fromCache {
                            self.heardFromServer.insert(collection)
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
        reportUpkeep.waiting?.cancel()
        reportUpkeep.waiting = nil
        tasks.forEach { $0.cancel() }
        entriesTask?.cancel()
        offerTask?.cancel()
        offlineTimer?.cancel()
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

    var days: DayModel { DayModel(timeZone: timeZone) }
    var today: DayKey { days.day(containing: clock()) }
    /// Habits that can be logged, oldest first.
    var activeHabits: [Habit] { habits.filter { !$0.archived } }

    func habit(_ id: String) -> Habit? { habits.first { $0.id == id } }

    /// Starts, joins, leaves and moves a household; nil where the source has no households.
    var householdDoor: (any HouseholdDoor)? { source.householdDoor }

    /// Backup and restore for this journal; nil where the source has none.
    var backups: (any BackupSource)? { source.backups }

    /// A sealed file of this sign-in's on this phone, which sign-out deletes; nil where the source keeps no files.
    func deviceFile(_ name: DeviceFileName) -> SealedDeviceFile? {
        source.deviceFiles.map { SealedDeviceFile(directory: $0, uid: uid, name: name, sealer: source.sealer, gate: fileGate) }
    }

    /// An erase began: nothing more is written to this phone for the journal, whose folder the erase removes.
    func shutDeviceFiles() { fileGate.shut() }

    /// The erase stopped before anything was removed and the journal is back.
    func reopenDeviceFiles() { fileGate.reopen() }

    func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }

    /// A habit's place in creation order, archived habits counted: its colour.
    func slot(of habitID: String) -> Int { habits.firstIndex { $0.id == habitID } ?? 0 }

    /// The day's entries, oldest first; one habit's when `habitID` is given.
    func entries(on day: DayKey, habitID: String? = nil) -> [Entry] {
        let model = days
        return entries.filter {
            model.day(containing: $0.createdAt.date) == day && (habitID == nil || $0.viceID == habitID)
        }
    }

    func amount(of entry: Entry) -> Double { Measure(quantity: Int(entry.quantity), amount: entry.amount).value }

    /// The day's total for a habit.
    func count(of habitID: String, on day: DayKey) -> Double {
        entries(on: day, habitID: habitID).reduce(0) { $0 + amount(of: $1) }
    }

    /// The day's entries as the dial takes them.
    func beads(on day: DayKey) -> [DialBead] {
        let model = days
        return entries(on: day).map {
            DialBead(
                id: $0.id, minute: model.clockMinutes(of: $0.createdAt.date), slot: slot(of: $0.viceID),
                pending: pending.contains($0.id), label: beadLabel($0))
        }
    }

    /// "Coffee, 1 cup, 07:12".
    private func beadLabel(_ entry: Entry) -> String? {
        guard let habit = habit(entry.viceID) else { return nil }
        return "\(habit.name), \(amountWords(amount(of: entry), of: habit)), \(timeWords(entry.createdAt.date))"
    }

    /// Today's status line: "3 vapes. Usually 4 by now."
    var dayLine: String {
        StatusLine.make(
            habits: habits.map(NeedsHabit.init(habit:)),
            days: JournalDays(dayModel: days, habits: habits.map(HabitInfo.init(habit:)), uses: entries.map(HabitUse.init(entry:))),
            sessionDoneToday: TrainingNeeds.doneToday(self), next: TrainingNeeds.next(self), now: clock())
    }

    /// Back to today, as the bar's Today does.
    func showToday() { day = today }

    /// "3", "1.5": a count in the person's number format.
    func number(_ x: Double) -> String {
        x.formatted(.number.precision(.fractionLength(0...3)).locale(locale))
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

    var urges: [Urge] { (records[.urges] ?? []).compactMap(\.urge) }
    var moods: [Mood] { (records[.moods] ?? []).compactMap(\.mood) }
    /// Answered check-ins; a record's id is its prompt's.
    var checkIns: [SealedRecord] { records[.checkIns] ?? [] }
    var weighIns: [(id: String, weighIn: WeighIn)] {
        (records[.weighIns] ?? []).compactMap { r in r.weighIn.map { (r.id, $0) } }
    }
    var sessionLogs: [SessionLog] { (records[.trainingSessions] ?? []).compactMap(\.sessionLog) }
    var dayStates: [DayState] { (records[.dayStates] ?? []).compactMap(\.dayState) }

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
    var needs: NeedsResult {
        let answered = Set(checkIns.map { CheckInAnswer.promptID(ofRecord: $0.id, person: uid) })
        let checkIns = checkInFacts.map { facts in
            CheckInFacts(
                windowStart: facts.windowStart, windowEnd: facts.windowEnd,
                moments: facts.moments.map {
                    CheckInMoment(id: $0.id, at: $0.at, answered: $0.answered || answered.contains($0.id), withdrawn: $0.withdrawn)
                })
        }
        var input = NeedsInput(
            habits: habits.map(NeedsHabit.init(habit:)), uses: entries.map(HabitUse.init(entry:)), cleanDays: cleanDays,
            sessions: TrainingNeeds.sessions(self), checkIns: checkIns,
            urges: urges.map {
                UrgeFact(
                    id: $0.id, at: $0.createdAt.date, followUpAccepted: urgeFollowUps.contains($0.id),
                    outcomeSaved: $0.content.outcome != nil)
            },
            account: account)
        FoodNeeds.fill(&input, self)
        input.models = modelOutputs
        return Needs.needs(input, state: needState, now: clock(), dayModel: days)
    }

    /// The Need kinds M2 has pages for; the engine's others wait for their milestone.
    static let builtKinds: Set<NeedKind> = [
        .checkIn, .stillThere, .yesterdaysGaps, .refusedChanges, .logFirstOne, .verifyEmail, .saveRecoveryKey,
    ]

    /// The walk-through's pages, in the engine's order.
    var walkThrough: [Need] {
        needs.walkThrough.filter {
            Self.builtKinds.contains($0.kind) || TrainingNeeds.builtKinds.contains($0.kind) || FoodNeeds.builtKinds.contains($0.kind)
        }
    }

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
        let model = days
        let entries = entries
        // Late days, as the Needs engine reads "yesterday": a 01:00 entry fills the evening before, so a habit the
        // gaps page offers is never refused as already logged.
        ctx.loggedOn = { day in
            Set(entries.filter { model.lateDay(of: $0.createdAt.date) == day }.map(\.viceID))
        }
        ctx.knownMoodID = knownMoodID
        ctx.moodVocabulary = moodVocabulary
        ctx.farAboveUsual = farAboveUsual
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
            let logged = receipt.action == EntryLog.id ? receipt.refs.first { $0.collection == .activities }?.id : nil
            show(UndoOffer(id: receipt.id, words: receipt.words, token: receipt.undo, refused: false, entryID: logged))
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

    /// The row's +1: one of `habit` on the day shown.
    @discardableResult
    func logOne(_ habit: Habit) async -> ActionReceipt? {
        let receipt = await run(
            EntryLog.self, .init(habitId: habit.id, quantity: 1, at: defaultTime(on: day)), via: .oneTap)
        if receipt?.outcome == .applied { flash = Flash(habitID: habit.id, tick: (flash?.tick ?? 0) + 1) }
        return receipt
    }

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
        guard let receipt = await undo(token, via: .sheet) else { return }
        if case .refused = receipt.outcome {
            show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: true))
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

    // MARK: Listening

    func show(_ next: UndoOffer) {
        offerTask?.cancel()
        offer = next
        if next.refused { refusals += 1 }
        offerTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Durations.undoWindow))
            guard !Task.isCancelled, let self, self.offer?.id == next.id else { return }
            self.offer = nil
        }
    }

    // MARK: The whole journal

    /// The frozen app's floor for whole-journal reads, its date picker's earliest day.
    static let journalFloor = DateComponents(year: 2000, month: 1, day: 1)
    /// How long a whole-journal read waits for the server before answering from this phone's cache.
    static let wholeReadPatience: Duration = .seconds(10)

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

    /// One page of a habit's entries, newest first, at or before `through`.
    func habitEntries(habitID: String, through: Timestamp?, limit: Int) async -> Snapshot<Entry> {
        await source.habitEntries(habitID: habitID, through: through, limit: limit)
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

    private func readOlder() -> Task<WholeRead<Entry>, Never> {
        olderReader?.stop()
        let whole = WholeReader(source.entries(from: floor, to: days.start(of: windowStart)))
        olderReader = whole
        let answer = Task { await whole.answer(within: Self.wholeReadPatience) }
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
        let whole = WholeReader(source.records(collection, from: floor))
        recordReaders[collection] = whole
        let answer = Task { await whole.answer(within: Self.wholeReadPatience) }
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
            if readFaults[name] != fault { readFaults[name] = fault }
            if name == Self.windowListen { keepOffline() }
            return false
        }
        if !snapshot.fromCache, readFaults[name] != nil {
            readFaults[name] = nil
            if name == Self.windowListen {
                keepOffline()
                wholeRevision += 1
            }
        }
        return true
    }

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
                self.entries = snapshot.rows
                self.pending = snapshot.pending
                let confirmedNow = !snapshot.fromCache && !self.windowConfirmed
                self.windowConfirmed = !snapshot.fromCache
                if confirmedNow { self.wholeRevision += 1 }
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
    }

    private func settle() {
        guard habitsLoaded, entriesLoaded, !loaded else { return }
        loaded = true
        waiters.forEach { $0.resume() }
        waiters = []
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

    init(_ stream: AsyncStream<Snapshot<T>>) {
        let rows = WholeRows<T>()
        self.rows = rows
        reading = Task {
            for await snapshot in stream where snapshot.fault == nil {
                await rows.heard(snapshot.rows, confirmed: !snapshot.fromCache)
                if !snapshot.fromCache { return }
            }
        }
    }

    func answer(within patience: Duration) async -> WholeRead<T> {
        let reading = reading
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await reading.value }
            group.addTask { try? await Task.sleep(for: patience) }
            await group.next()
            group.cancelAll()
        }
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
