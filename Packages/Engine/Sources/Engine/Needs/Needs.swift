import Foundation
import Store

public enum NeedTier: Int, Comparable, Sendable {
    case closing, today, catchUp, setUp

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public enum ConsentArea: String, Sendable {
    case habits, food, training, mood, notes, health, calendar, findings, account
}

/// Every kind the engine can raise, in the Need table's order, which is the last sort key. Kinds arrive milestone by
/// milestone, each with its source and its inline answer (rule 5); cut features have no case.
public enum NeedKind: String, CaseIterable, Sendable {
    case checkIn, stillThere, nextMorningCheck, sessionFeedback
    case todaysSession, tonight, weighIn
    case yesterdaysGaps, guessThisWeek, refusedChanges
    case logFirstOne, verifyEmail, saveRecoveryKey, saveBackup
    case ladderConfirm

    public var tier: NeedTier {
        switch self {
        case .checkIn, .stillThere, .nextMorningCheck, .sessionFeedback: .closing
        case .todaysSession, .tonight, .weighIn: .today
        case .yesterdaysGaps, .guessThisWeek, .refusedChanges: .catchUp
        case .logFirstOne, .verifyEmail, .saveRecoveryKey, .saveBackup, .ladderConfirm: .setUp
        }
    }

    public var area: ConsentArea {
        switch self {
        case .checkIn: .mood
        case .stillThere, .yesterdaysGaps, .logFirstOne, .guessThisWeek: .habits
        case .nextMorningCheck, .sessionFeedback, .todaysSession: .training
        case .tonight, .weighIn, .ladderConfirm: .food
        case .refusedChanges, .verifyEmail, .saveRecoveryKey, .saveBackup: .account
        }
    }

    /// Call it's guess is a page of the Monday card's flow, opened from the strip (Day 100 fixture), so it never
    /// takes a walk-through page.
    public var inWalkThrough: Bool { self != .guessThisWeek }

    /// Each answer is an action id (seam 1) and its words; one is always "nothing" or "later". `place.open` stands
    /// where the catalogue has no action yet (the key, backups, email links, refused writes): it opens their page.
    public var answers: [NeedAnswer] {
        switch self {
        case .checkIn: [.init("checkIn.answer", "Answer"), .init("need.putAway", "Not now")]
        case .stillThere:
            [.init("urge.resolve", "Passed"), .init("urge.resolve", "Still there"), .init("urge.resolve", "Had one")]
        case .nextMorningCheck: [.init("session.morningCheck", "Fine"), .init("session.morningCheck", "Other")]
        case .sessionFeedback: [.init("session.feedback", "Nothing to report"), .init("session.feedback", "Say more")]
        case .todaysSession: [.init("session.start", "Start"), .init("session.skip", "Not today")]
        case .tonight: [.init("mealPlan.had", "I had this"), .init("meal.log", "Had something else")]
        case .weighIn: [.init("weight.log", "Save"), .init("need.putAway", "Skip this week")]
        case .yesterdaysGaps:
            [.init("entry.log", "+1"), .init("entry.logMany", "Type or say it"), .init("day.markClean", "Nothing to add")]
        case .guessThisWeek: [.init("callIt.guess", "Guess"), .init("need.putAway", "Not this week")]
        case .refusedChanges: [.init("place.open", "Fix"), .init("need.putAway", "Dismiss")]
        case .logFirstOne: [.init("entry.log", "+1"), .init("place.open", "Something else")]
        case .verifyEmail: [.init("place.open", "Send the link again"), .init("need.putAway", "Later")]
        case .saveRecoveryKey: [.init("place.open", "Save it"), .init("need.putAway", "Later")]
        case .saveBackup: [.init("place.open", "Save one"), .init("need.putAway", "Not this month")]
        case .ladderConfirm: [.init("place.open", "Open"), .init("need.putAway", "Later")]
        }
    }
}

public struct NeedAnswer: Hashable, Sendable {
    public let action: String
    public let label: String

    public init(_ action: String, _ label: String) {
        self.action = action
        self.label = label
    }
}

/// Kind, the record it is about and the local day its source made it due: never a name (rule 2). Stable across
/// opens, so a put-away Need stays away.
public struct NeedID: Hashable, Sendable, CustomStringConvertible {
    public let kind: NeedKind
    public let subject: String?
    public let day: DayKey

    public init(kind: NeedKind, subject: String?, day: DayKey) {
        self.kind = kind
        self.subject = subject
        self.day = day
    }

    public var description: String { "\(kind.rawValue):\(subject ?? "-"):\(day.text)" }
}

public struct Need: Identifiable, Hashable, Sendable {
    public let id: NeedID
    public let appears: Date
    /// Nil: stays until resolved or put away.
    public let expires: Date?
    /// The page's sentence, from the kind.
    public let title: String
    /// Habit ids for the gaps row and the first log; the record id otherwise.
    public let subjects: [String]

    public var kind: NeedKind { id.kind }
    public var tier: NeedTier { id.kind.tier }
    public var area: ConsentArea { id.kind.area }
    public var answers: [NeedAnswer] { id.kind.answers }
}

/// The status line's second part: a moment scheduled later today.
public struct ScheduledMoment: Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case session, checkIn, dinner }

    public let kind: Kind
    /// What it sorts by: a session's time, the check-in window's end, 16:00 for dinner.
    public let at: Date
    /// "Session at 18:00."
    public let words: String
}

public struct NeedsResult: Hashable, Sendable {
    /// Ordered and complete; surfaces cut it, never reorder it.
    public let needs: [Need]
    /// The pages the walk-through opens with: every Closing Need, then up to three in all.
    public let walkThrough: [Need]
    /// Eligible pages past the cap: the last page's "N more".
    public let more: Int
    public let nextUp: [ScheduledMoment]
    public let statusLine: String

    /// "3 things today" over two or more pages; with one, its page opens directly.
    public var cover: String? { walkThrough.count >= 2 ? "\(walkThrough.count) things today" : nil }

    /// Whether this open shows the walk-through unasked: always, unless "Not now" was tapped under two hours ago
    /// and no Closing Need has appeared since.
    public func opensAtLaunch(state: NeedState, now: Date) -> Bool {
        guard !walkThrough.isEmpty else { return false }
        guard let notNow = state.notNow else { return true }
        if now.timeIntervalSince(notNow.at) >= Needs.reopenAfter { return true }
        return walkThrough.contains { $0.tier == .closing && !notNow.closing.contains($0.id) }
    }
}

public enum Needs {
    public static let walkThroughPages = 3
    public static let reopenAfter: TimeInterval = 2 * 3600
    static let checkInOpenFor: TimeInterval = 60 * 60
    static let urgeFollowUpAfter: TimeInterval = 15 * 60
    static let morningCheckFrom: TimeInterval = 12 * 3600
    static let afterSessionFor: TimeInterval = 48 * 3600
    static let sessionShowsBefore: TimeInterval = 3600
    /// When tonight's dinner becomes a Need (16:00 is the plan's inferred choice).
    static let dinnerFromMinutes = 16 * 60
    static let recoveryKeyAfterDays = 7
    /// The recovery key Need's sentence, also the page's when Settings opens it with no Need raised.
    public static let recoveryKeyTitle = "Save your recovery key. It is the only way back in if you lose this phone."
    static let recoveryKeyLaterDays = 7
    static let backupEveryDays = 30
    /// A habit logged on this many of the 7 days before yesterday is a gap when yesterday has none.
    static let gapHabitDays = 5

    /// The one pure function: same inputs, same list, on every surface. `pages`: the kinds the surface has a page for;
    /// the walk-through's pages and its "N more" are shared out among those alone. `counted`: `input`'s habits and uses
    /// as calendar days, for a caller that already holds them.
    public static func needs(
        _ input: NeedsInput, state: NeedState, now: Date, dayModel: DayModel,
        pages: Set<NeedKind> = Set(NeedKind.allCases), counted: JournalDays? = nil
    ) -> NeedsResult {
        let days = counted ?? JournalDays(dayModel: dayModel, habits: input.habits.map(\.info), uses: input.uses)
        let today = dayModel.day(containing: now)
        let endOfToday = dayModel.start(of: today.adding(days: 1))
        var raised: [Need] = []
        func raise(_ kind: NeedKind, _ subject: String?, appears: Date, expires: Date?, _ title: String,
                   subjects: [String]? = nil) {
            let id = NeedID(kind: kind, subject: subject, day: dayModel.day(containing: appears))
            if let until = state.putAway[id], until > now { return }
            raised.append(Need(id: id, appears: appears, expires: expires, title: title,
                               subjects: subjects ?? subject.map { [$0] } ?? []))
        }

        // Closing.
        if let checkIns = input.checkIns {
            for m in checkIns.moments where !m.answered && !m.withdrawn {
                let closes = m.at.addingTimeInterval(checkInOpenFor)
                if m.at <= now, now < closes { raise(.checkIn, m.id, appears: m.at, expires: closes, "Any urge right now?") }
            }
        }
        for u in input.urges where u.followUpAccepted && !u.outcomeSaved {
            let due = u.at.addingTimeInterval(urgeFollowUpAfter)
            let ends = dayModel.start(of: dayModel.day(containing: u.at).adding(days: 1))
            if due <= now, now < ends { raise(.stillThere, u.id, appears: due, expires: ends, "Still there?") }
        }
        for s in input.sessions {
            guard let done = s.doneAt else { continue }
            let leaves = done.addingTimeInterval(afterSessionFor)
            guard now < leaves else { continue }
            if !s.feedbackSaved { raise(.sessionFeedback, s.id, appears: done, expires: leaves, "How did it go?") }
            let from = done.addingTimeInterval(morningCheckFrom)
            if !s.morningCheckAnswered, from <= now {
                raise(.nextMorningCheck, s.id, appears: from, expires: leaves, "How do you feel this morning?")
            }
        }

        // Today.
        for s in input.sessions where s.day == today && s.doneAt == nil && !s.declined {
            let appears = s.at.map { $0.addingTimeInterval(-sessionShowsBefore) } ?? dayModel.start(of: today)
            guard appears <= now else { continue }
            let time = s.at.map { ", \(clock(dayModel.clockMinutes(of: $0)))" } ?? ""
            raise(.todaysSession, s.id, appears: appears, expires: endOfToday,
                  "Today: \(s.title), \(s.minutes) min\(time)")
        }
        let dinnerFrom = dayModel.instant(today, minute: dinnerFromMinutes)
        if let dinner = input.dinnerToday, !dinner.eaten, dinnerFrom <= now {
            raise(.tonight, dinner.id, appears: dinnerFrom, expires: endOfToday, "Tonight: \(dinner.name)")
        }
        if let w = input.weighIn, w.weekdayIndex == today.weekdayIndex, !w.weighedToday,
            case let from = dayModel.instant(today, minute: w.minute), from <= now
        {
            raise(.weighIn, nil, appears: from, expires: endOfToday, "Weigh-in")
        }

        // Catch-up.
        raiseGaps(input, days: days, now: now, dayModel: dayModel, raise: raise)
        if input.models.callItOpen {
            let monday = today.monday
            raise(.guessThisWeek, nil, appears: dayModel.start(of: monday),
                  expires: dayModel.start(of: monday.adding(days: 7)), "Guess this week")
        }
        if input.account.refusedWrites > 0, let oldest = input.account.oldestRefusedAt {
            let n = input.account.refusedWrites
            raise(.refusedChanges, nil, appears: oldest, expires: nil,
                  n == 1 ? "1 change wasn't saved" : "\(n) changes weren't saved")
        }

        // Set-up.
        let firstUse = input.uses.filter { $0.measure > 0 }.map(\.at).min()
        let live = input.habits.filter { !$0.info.archived }
        if input.uses.isEmpty, !live.isEmpty {
            raise(.logFirstOne, nil, appears: live.map(\.info.createdAt).min()!, expires: nil,
                  "Log your first one.", subjects: live.map(\.id))
        }
        if let consent = input.account.consentGivenAt, !input.account.emailVerified {
            raise(.verifyEmail, nil, appears: consent, expires: nil, "Verify your email")
        }
        if input.account.recoveryKeySavedAt == nil, let first = firstUse {
            let appears = dayModel.start(of: dayModel.day(containing: first).adding(days: recoveryKeyAfterDays))
            if appears <= now {
                raise(.saveRecoveryKey, nil, appears: appears, expires: nil, recoveryKeyTitle)
            }
        }
        if let saved = input.account.recoveryKeySavedAt {
            let since = max(saved, input.account.lastBackupAt ?? saved)
            let due = dayModel.start(of: dayModel.day(containing: since).adding(days: backupEveryDays))
            if due <= now { raise(.saveBackup, nil, appears: due, expires: nil, "Save a backup") }
        }
        for childID in input.ladderUnconfirmed {
            raise(.ladderConfirm, childID, appears: dayModel.start(of: today), expires: nil, "Milk ladder: confirm the step")
        }

        let order = Dictionary(uniqueKeysWithValues: NeedKind.allCases.enumerated().map { ($1, $0) })
        let sorted = raised.sorted { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            switch (a.expires, b.expires) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: break
            }
            if a.kind != b.kind { return order[a.kind]! < order[b.kind]! }
            return a.appears < b.appears
        }

        let (walk, more) = walkThrough(sorted.filter { pages.contains($0.kind) }, state: state, today: today, dayModel: dayModel)
        let next = nextUp(input, raised: sorted, now: now, today: today, dayModel: dayModel)
        let line = StatusLine.make(habits: input.habits, days: days, sessionDoneToday: input.sessions.contains {
            $0.doneAt.map { dayModel.day(containing: $0) == today } ?? false
        }, next: next.first, now: now)
        return NeedsResult(needs: sorted, walkThrough: walk, more: more, nextUp: next, statusLine: line)
    }

    /// Every Closing Need, then Today and Catch-up up to three in all, then one Set-up Need (the oldest) only when
    /// fewer than three show and none was closed today.
    static func walkThrough(_ needs: [Need], state: NeedState, today: DayKey, dayModel: DayModel)
        -> (pages: [Need], more: Int) {
        let eligible = needs.filter(\.kind.inWalkThrough)
        var pages = eligible.filter { $0.tier == .closing }
        for n in eligible where n.tier == .today || n.tier == .catchUp {
            if pages.count < walkThroughPages { pages.append(n) }
        }
        let setUpPaced = state.setUpClosedAt.map { dayModel.day(containing: $0) < today } ?? true
        if pages.count < walkThroughPages, setUpPaced,
           let oldest = eligible.filter({ $0.tier == .setUp }).min(by: { $0.appears < $1.appears }) {
            pages.append(oldest)
        }
        let more = eligible.filter { $0.tier != .setUp }.count - pages.filter { $0.tier != .setUp }.count
        return (pages, more)
    }

    /// About the day before the late-day of `now`, from 05:00 until the calendar day ends: before 05:00 the evening
    /// just past is still today. Uses count on their late day, so a 01:00 drink fills the evening before.
    static func raiseGaps(
        _ input: NeedsInput, days: JournalDays, now: Date, dayModel: DayModel,
        raise: (NeedKind, String?, Date, Date?, String, [String]?) -> Void
    ) {
        let yesterday = dayModel.lateDay(of: now).adding(days: -1)
        guard !input.cleanDays.contains(yesterday),
              let first = input.uses.lazy.filter({ $0.measure > 0 }).map(\.at).min(),
              yesterday >= dayModel.day(containing: first) else { return }
        let live = input.habits.filter { !$0.info.archived }
        let logged = live.filter { days.lateDayTotal($0.id, on: yesterday) > 0 }
        let gaps: [String]
        if logged.isEmpty {
            gaps = live.map(\.id)
        } else {
            gaps = live.filter { h in
                days.lateDayTotal(h.id, on: yesterday) == 0
                    && (1...7).filter { days.lateDayTotal(h.id, on: yesterday.adding(days: -$0)) > 0 }.count
                        >= gapHabitDays
            }.map(\.id)
        }
        guard !gaps.isEmpty else { return }
        let appears = dayModel.instant(yesterday.adding(days: 1), minute: DayModel.lateNightCutoffHour * 60)
        let ends = dayModel.start(of: yesterday.adding(days: 2))
        guard appears <= now, now < ends else { return }
        raise(.yesterdaysGaps, nil, appears, ends, "Anything to add to yesterday?", gaps)
    }

    static func nextUp(_ input: NeedsInput, raised: [Need], now: Date, today: DayKey, dayModel: DayModel)
        -> [ScheduledMoment] {
        var moments: [ScheduledMoment] = []
        func isNeed(_ kind: NeedKind, _ subject: String? = nil) -> Bool {
            raised.contains { $0.kind == kind && (subject == nil || $0.id.subject == subject) }
        }
        for s in input.sessions where s.day == today && s.doneAt == nil && !s.declined {
            guard let at = s.at, at > now, !isNeed(.todaysSession, s.id) else { continue }
            moments.append(.init(kind: .session, at: at, words: "Session at \(clock(dayModel.clockMinutes(of: at)))."))
        }
        if let c = input.checkIns, !isNeed(.checkIn) {
            let end = dayModel.instant(today, minute: c.windowEnd)
            let pending = c.moments.contains {
                !$0.answered && !$0.withdrawn && $0.at > now && dayModel.day(containing: $0.at) == today
            }
            if pending, end > now {
                moments.append(.init(kind: .checkIn, at: end, words: "Check-in before \(clock(c.windowEnd))."))
            }
        }
        let dinnerFrom = dayModel.instant(today, minute: dinnerFromMinutes)
        if let d = input.dinnerToday, !d.eaten, !isNeed(.tonight), dinnerFrom > now {
            moments.append(.init(kind: .dinner, at: dinnerFrom, words: "Tonight: \(d.name)."))
        }
        return moments.sorted { $0.at < $1.at }
    }

    static func clock(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return (h < 10 ? "0" : "") + "\(h):" + (m < 10 ? "0" : "") + "\(m)"
    }
}
