import Foundation
import Store

/// An action's stable name: the coach's tool name and the ledger line's `action`.
public struct ActionID: RawRepresentable, Hashable, Sendable, Comparable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ s: String) { rawValue = s }
    public var description: String { rawValue }
    public static func < (a: ActionID, b: ActionID) -> Bool { a.rawValue < b.rawValue }
}

public enum ApplyPolicy: Equatable, Sendable {
    /// Applies at once and offers Undo for `undo` seconds.
    case now(undo: TimeInterval)
    /// A confirm card first; applies only when run with `confirmed`.
    case confirm(undo: TimeInterval)
    /// No coach tool and no confirm card: only the person's own tap on the page.
    case uiOnly
    /// The same, with Undo.
    case page(undo: TimeInterval)

    public static let week: TimeInterval = 7 * 24 * 60 * 60

    var undoWindow: TimeInterval? {
        switch self {
        case .now(let w), .confirm(let w), .page(let w): w
        case .uiOnly: nil
        }
    }

    var name: String {
        switch self {
        case .now: "now"
        case .confirm: "confirm"
        case .uiOnly, .page: "uiOnly"
        }
    }

    /// Never the coach's to run.
    public var pageOnly: Bool {
        switch self {
        case .uiOnly, .page: true
        case .now, .confirm: false
        }
    }
}

/// Where a person can start an action. Routes and Need kinds are named here until `today-and-needs.md`'s `Route`
/// and `NeedKind` constants exist; the registry test then checks each resolves.
public enum EntryPoint: Hashable, Sendable {
    case route(String)
    case need(String)
    case intent
    case watch
    case widget
    case coach
}

/// Every refusal code an action can return, with the action's own words for each.
public enum RefusalCode: String, CaseIterable, Sendable, Comparable {
    /// The input does not fit the schema (a missing field, a wrong type).
    case shape
    case name
    case sameName = "same_name"
    case unit
    case strength
    case cost
    case locked
    case gone
    case already
    case amount
    case future
    case unknownHabit = "unknown_habit"
    case archived
    case tooManyTags = "too_many_tags"
    case long
    /// A set's figures out of what a session log keeps, or a log grown past its sealed size.
    case fits
    case changed
    case expired
    case hasEntries = "has_entries"
    /// A check-in answered after its window.
    case closed
    case unknownWord = "unknown_word"
    /// A saved food that a habit's usual names.
    case inUse = "in_use"
    // The plan's and its sessions' (`training.md` section 4; the frozen checks in functions/coach_talk.js).
    case past
    case tooFar = "too_far"
    case sameDay = "same_day"
    case perDay = "per_day"
    case noSession = "no_session"
    case weekStart = "week_start"
    case day
    case offMenu = "off_menu"
    case kind
    case same
    case notInSession = "not_in_session"
    case noStep = "no_step"
    case rounds
    case dose
    case zone
    case load
    case bounds
    case phases
    case noRetest = "no_retest"
    case alreadyGiven = "already_given"
    case logged
    case running
    // The food shelves' (`food-and-household.md` sections 5 and 13).
    case noItem = "no_item"
    case kitchenFull = "kitchen_full"
    case noAmount = "no_amount"
    /// A household's shelves change only in a transaction, which needs the server; nothing was written or queued.
    case notReached = "not_reached"
    // The meal plan's (`food-and-household.md` section 6).
    /// The device's plan checks refused the plan; the page that saves it shows the check's own words first.
    case planCheck = "plan_check"
    case notHousehold = "not_household"
    /// A coach draft naming a child's allergies, milk-ladder step or other clinical field, which only the parent sets.
    case clinical
    /// Call it's guess with its low end above its high end.
    case range
    // The coach's book (`CoachBook.swift`; the older coach's codes in functions/coach_talk.js).
    /// As many notes, commitments, check-ins, questions or suggestions as it keeps.
    case full
    case notOwed = "not_owed"
    /// A check-in outside 07:00 to 21:59.
    case hour
    /// Words that may not show on a lock screen: a figure, a link or a habit's name.
    case noticeWords = "notice_words"

    public static func < (a: RefusalCode, b: RefusalCode) -> Bool { a.rawValue < b.rawValue }
}

/// The weight units a person reads loads in. No M1 action reads it; it is here so every action has one context.
public enum MassUnits: String, Sendable { case kilograms, pounds }

/// Who, where and when. Units, locale and time zone come from here, never from the caller's text.
public struct ActionContext: Sendable {
    public var person: String
    public var locale: Locale
    public var timeZone: TimeZone
    public var units: MassUnits
    public var now: Date
    /// The surface the action came from, stored as an entry's `loggedVia`. Never `food`: only read on old entries.
    public var via: LoggedVia
    /// Whether `amount` is far above this habit's usual single entry. The "usual" is the insights engine's one
    /// function; actions never compute it.
    public var farAboveUsual: @Sendable (_ habitID: String, _ amount: Double) -> Bool
    /// The habits with an entry on a late day (before 05:00 counts as the evening before), from the journal the
    /// screen already holds; `day.markClean` reads it.
    public var loggedOn: @Sendable (_ day: DayKey) -> Set<String> = { _ in [] }
    /// The person's day mark for a day from the `dayStates` listener's set, nil when it holds none. Unset, a
    /// mark is looked up by a point read, which goes to the server whenever the cache has none.
    public var dayStateOn: (@Sendable (_ day: DayKey) -> SealedRecord?)? = nil
    /// Whether a mood family or word id is in the vocabulary this build ships.
    public var knownMoodID: @Sendable (_ id: String) -> Bool = { _ in true }
    /// The version of that vocabulary, stamped on a new mood as `vocab`.
    public var moodVocabulary: Int64 = 1
    /// Mints record ids once, at the tap, so a retry never makes a second record.
    public var newID: @Sendable () -> String
    /// The table's sessions on a day the coach has not written, from the engine's `upcoming`; the plan actions copy
    /// a week from here before changing it.
    public var tableSessions: @Sendable (_ day: DayKey) -> [CoachState.PlannedSession] = { _ in [] }
    /// A menu item by variant id, from the engine's menu; nil when the menu does not hold it. Unset, the plan
    /// actions check no variant against a menu.
    public var planMenu: (@Sendable (_ variant: String) -> PlanMenuItem?)? = nil
    /// A strength menu item as a session of its own, dosed as the programme doses it this week; nil when the kit
    /// cannot do it or the menu does not hold it. Unset, `session.add` adds no strength.
    public var strengthSession: (@Sendable (_ variant: String) -> SessionSpec?)? = nil
    /// Whether the person's kit makes `kg` for a variant; unset, every load reads as made.
    public var kitMakes: @Sendable (_ variant: String, _ kg: Double) -> Bool = { _, _ in true }
    /// What a missed session costs now, from the intake; a skip stamps it on its ledger entry.
    public var missCost: MissCost = .full
    /// The refs of sessions already logged, and the session under way, if any.
    public var loggedRefs: @Sendable () -> Set<String> = { [] }
    public var runningRef: @Sendable () -> String? = { nil }
    /// The engine's plan checks over a plan about to be saved (`PlanCheck.refusal`): its code, or nil when it
    /// passes. `byHand` is the day of a meal chosen by hand; `extras` the plan's meal extras as they will stand after
    /// the change. Unset, every plan is refused.
    public var mealPlanCheck: (@Sendable (_ plan: MealPlan, _ planID: String?, _ byHand: String?, _ extras: MealExtras?) -> String?)? = nil
    /// The engine's `KitchenTake.recipeTakes` for "I had this": each item's id and the amount the meal takes from
    /// it, at most `maxItems`. Unset, nothing is taken and the meal is not marked, as on master with no kitchen.
    public var recipeTakes:
        (@Sendable (_ meal: PlannedMeal, _ kitchen: [(id: String, item: KitchenItem, createdAtMs: Int64)], _ maxItems: Int?)
            -> [(id: String, amount: Double)])? = nil
    /// The saved foods, the usuals and what an entry's food may be; nil while they have not been heard.
    public var events: EventSource? = nil
    /// Told by "I had this" whether the takes `recipeTakes` gave it were written: false when the shared kitchen could
    /// not be reached. Not told for a leftover or a meal somebody marked cooked first.
    public var kitchenAnswered: (@Sendable (Bool) -> Void)? = nil
    /// Set by the runner.
    var shelf: UndoShelf?

    public init(
        person: String, locale: Locale = Locale(identifier: "en_GB"), timeZone: TimeZone = .current,
        units: MassUnits = .kilograms, now: Date = Date(), via: LoggedVia,
        farAboveUsual: @escaping @Sendable (String, Double) -> Bool = { _, _ in false },
        newID: @escaping @Sendable () -> String = ActionContext.firestoreID
    ) {
        self.person = person
        self.locale = locale
        self.timeZone = timeZone
        self.units = units
        self.now = now
        self.via = via
        self.farAboveUsual = farAboveUsual
        self.newID = newID
    }

    /// Twenty characters from Firestore's auto-id alphabet, as the Flutter app's `doc()` mints them.
    public static let firestoreID: @Sendable () -> String = {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var g = SystemRandomNumberGenerator()
        return String((0..<20).map { _ in alphabet[Int(g.next(upperBound: UInt64(alphabet.count)))] })
    }

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }

    /// The local calendar day of `date`, on the Gregorian calendar whatever the person's calendar setting.
    public func day(of date: Date) -> DayKey {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return DayKey(year: c.year!, month: c.month!, day: c.day!)!
    }

    public var today: DayKey { day(of: now) }
}

/// A record an action touched.
public struct RecordRef: Hashable, Sendable {
    public let collection: StoreCollection
    public let id: String

    public init(_ collection: StoreCollection, _ id: String) {
        self.collection = collection
        self.id = id
    }
}

public enum Outcome: Equatable, Sendable {
    case applied
    case refused([RefusalCode])
    /// Nothing was written: the person must confirm first.
    case needsConfirm
}

/// What a run did. The line the person reads is built from this, never from model prose.
public struct ActionReceipt: Equatable, Sendable {
    public let id: String
    public let action: ActionID
    public let outcome: Outcome
    public let refs: [RecordRef]
    /// The summary for a change, or the words for each refusal, in the person's units and language.
    public let words: String
    public let undo: UndoToken?
}

/// A change an action wants made: its writes in order, the records it touched and how to take it back.
public struct Change: Sendable {
    public var writes: [DocumentWrite]
    public var refs: [RecordRef]
    /// Nil when the action keeps no undo.
    public var undo: [UndoStep]?
    /// When Undo runs out, if sooner than the policy's window (a plan change: midnight).
    public var undoUntil: Date?

    public init(writes: [DocumentWrite], refs: [RecordRef], undo: [UndoStep]?) {
        self.writes = writes
        self.refs = refs
        self.undo = undo
    }

    /// `other` done with this, taken back with it.
    mutating func add(_ other: Change) {
        writes += other.writes
        refs += other.refs
        undo? += other.undo ?? []
    }
}

/// One exercise on the menu, as the plan actions check a session against it.
public struct PlanMenuItem: Equatable, Sendable {
    public var name: String
    /// Variants of one class swap for each other (`swap_exercise`'s `kind`).
    public var variantClass: String
    public var strength: Bool
    public var perSide: Bool
    public init(name: String, variantClass: String, strength: Bool, perSide: Bool = false) {
        self.name = name
        self.variantClass = variantClass
        self.strength = strength
        self.perSide = perSide
    }
}

/// One typed, named change. Screens, Needs, the coach, Siri, widgets and the Watch all call these, and nothing
/// else writes the journal.
public protocol Action: Sendable {
    associatedtype Input: Codable & Sendable
    static var id: ActionID { get }
    static var policy: ApplyPolicy { get }
    static var entryPoints: [EntryPoint] { get }
    /// The input's JSON Schema: the stateless checks, run on the server and again here.
    static var schema: Schema { get }
    /// Every code `check` and the schema can return; each has its own words.
    static var codes: [RefusalCode] { get }
    /// Stateful checks: the record exists, is not locked, the name is free.
    static func check(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode]
    /// True when a change that would normally apply at once must wait for a tap (far above usual).
    static func needsConfirm(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> Bool
    static func apply(_ input: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change
    /// The line for an applied change, read before it was applied.
    static func summary(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> String
    /// This action's own words for a refusal code; nil only for a code it never returns.
    static func words(_ code: RefusalCode) -> String?
}

extension Action {
    public static func needsConfirm(_ input: Input, in journal: Journal, ctx: ActionContext) async throws -> Bool {
        false
    }
}
