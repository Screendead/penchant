import Engine
import Foundation
import Store

// The measurements stage-3 section 10 names as owed: how often a range holds the truth, how many findings change
// state a week later, what the model shows when the windows are taken from the future, and the second generator.

func planted(_ seed: UInt64, _ days: Int, _ links: [PlantedLink], scenario: Scenario = .planted) -> TruthPerson {
    truthPerson(seed: seed, salt: UInt64(scenario.rawValue * 1000 + days), TruthSpec(days: days, links: scenario == .nullData ? [] : links))
}

func verdict(_ verdicts: [PairVerdict], _ l: PlantedLink) -> PairVerdict? {
    verdicts.first { truthNode($0.best.source) == l.source && truthNode($0.best.target) == l.target }
}

/// How often a pair's 95% range holds the truth. The truth of a planted link, window by window, is the size the
/// model gives it on one person of `truthDays` days, drawn apart from the people judged.
public func coverage(people: Int, firstSeed: UInt64, days: Int, links: [PlantedLink], settings: PatternSettings, truthDays: Int = 20_000, threads: Int = 2) -> String {
    let long = settings.with {
        $0.maxDays = truthDays
        // The long person is fitted as a person of `days` is: the same windows, the same terms held.
        $0.widerDays = days >= settings.widerDays ? 0 : Int.max
        $0.line = 0
    }
    let truthPersonLong = truthPerson(seed: 0xC0FFEE, salt: 77, TruthSpec(days: truthDays, links: links))
    let truths = PatternModel.run(truthPersonLong.input, settings: long).verdicts
    var sizes: [String: Double] = [:]
    for l in links {
        guard let v = verdict(truths, l), v.best.slope != 0 else { continue }
        for w in v.windows { sizes["\(l)@\(w.lag)"] = w.slope * (v.size / v.best.slope) }
    }
    let truth = sizes
    let every = settings.with { $0.rangeForEveryPair = true }
    let all: [[(inside: Bool, shown: Bool, width: Double)]] = inParallel(people, threads: threads) { p in
        let person = planted(firstSeed + UInt64(p), days, links)
        let verdicts = PatternModel.run(person.input, settings: every).verdicts
        return links.compactMap { l in
            guard let v = verdict(verdicts, l), let range = v.range, let t = truth["\(l)@\(v.best.lag)"], range.lowerBound.isFinite else { return nil }
            return (range.contains(t), v.shown, (range.upperBound - range.lowerBound) / abs(t))
        }
    }
    let flat = all.flatMap { $0 }
    let shown = flat.filter(\.shown)
    return "\(days) days: ranges holding the truth, every planted pair \(Share(flat.filter(\.inside).count, flat.count).withCount); shown pairs only \(Share(shown.filter(\.inside).count, shown.count).withCount)"
}

/// The input as it stood `back` days earlier: everything after that day gone.
public func earlier(_ input: InsightsInput, back: Int) -> InsightsInput {
    let zone = input.journal.dayModel
    let today = input.today.adding(days: -back)
    func keep(_ at: Date) -> Bool { zone.lateDay(of: at) <= today }
    var out = input
    out.today = today
    out.journal = JournalDays(dayModel: zone, habits: input.journal.habits, uses: input.journal.uses.filter { zone.day(of: $0) <= today })
    out.moods = input.moods.filter { keep($0.at) }
    out.meals = input.meals.filter { keep($0.at) }
    out.sessions = input.sessions.filter { $0.day <= today }
    out.weights = input.weights.filter { keep($0.at) }
    out.urges = input.urges.filter { keep($0.at) }
    out.checkIns = input.checkIns.filter { keep($0.at) }
    out.health = input.health.map { $0.filter { $0.day <= today } }
    return out
}

/// Findings that change state between one day and a week later on the same person: shown on one and not the other,
/// over those shown on either.
public func flicker(people: Int, firstSeed: UInt64, days: Int, links: [PlantedLink], settings: PatternSettings, threads: Int = 2) -> String {
    let all: [(changed: Int, either: Int, before: Int)] = inParallel(people, threads: threads) { p in
        let person = planted(firstSeed + UInt64(p), days + 7, links)
        let then = Set(PatternModel.run(earlier(person.input, back: 7), settings: settings).shown.map { finding($0).key })
        let now = Set(PatternModel.run(person.input, settings: settings).shown.map { finding($0).key })
        return (then.symmetricDifference(now).count, then.union(now).count, then.count)
    }
    let changed = all.reduce(0) { $0 + $1.changed }, either = all.reduce(0) { $0 + $1.either }
    return "\(days) days and a week on: \(Share(changed, either).withCount) of findings shown on either day changed state"
}

/// The negative control: every window taken from the days after the target's. Nothing can be a cause there, so
/// what is shown should match what is shown with no link at all.
public func futureWindows(people: Int, firstSeed: UInt64, days: Int, links: [PlantedLink], settings: PatternSettings, threads: Int = 2) -> String {
    let future = settings.with { $0.futureWindows = true }
    let all: [(backwards: Int, forwards: Int, other: Int, nullFuture: Int, nullPlain: Int)] = inParallel(people, threads: threads) { p in
        let person = planted(firstSeed + UInt64(p), days, links)
        var backwards = 0, forwards = 0, other = 0
        for f in PatternModel.run(person.input, settings: future).shown.map(finding) {
            // A planted link read from its effect back to its cause is the link itself, seen backwards.
            if links.contains(where: { $0.source == f.target && $0.target == f.source }) {
                backwards += 1
            } else if links.contains(where: { $0.source == f.source && $0.target == f.target }) {
                forwards += 1
            } else {
                other += 1
            }
        }
        let none = planted(firstSeed + UInt64(p), days, links, scenario: .nullData)
        return (backwards, forwards, other, PatternModel.run(none.input, settings: future).shown.count, PatternModel.run(none.input, settings: settings).shown.count)
    }
    func perPerson(_ n: Int) -> String { String(format: "%.3f", Double(n) / Double(people)) }
    return "\(days) days, windows from the future, shown per person: on no planted pair \(perPerson(all.reduce(0) { $0 + $1.other })) (people with any \(Share(all.filter { $0.other > 0 }.count, people)))"
        + "; a planted link seen backwards \(perPerson(all.reduce(0) { $0 + $1.backwards }))"
        + "; a planted pair the right way round, carried by the source's own run of days \(perPerson(all.reduce(0) { $0 + $1.forwards }))"
        + "; with no link planted, future windows \(perPerson(all.reduce(0) { $0 + $1.nullFuture })), usual windows \(perPerson(all.reduce(0) { $0 + $1.nullPlain }))"
}

/// A year of days with `entries` habit entries: the made-up person's own three habits and two more logged many
/// times a day.
public func heavyPerson(entries: Int) -> InsightsInput {
    let person = truthPerson(seed: 424_242, salt: 9, TruthSpec(days: 365, links: TruthLinks.wide))
    var uses = person.input.journal.uses
    var r = TruthRandom(seed: 7, salt: 7)
    var day = 0
    while uses.count < entries {
        let id = uses.count % 2 == 0 ? "water" : "vape"
        uses.append(HabitUse(habitID: id, at: truthTime(truthStart.adding(days: day % 365), 420 + r.nextInt(900)), measure: 1))
        day += 1
    }
    var input = person.input
    let created = truthTime(truthStart, 0)
    input.journal = JournalDays(
        dayModel: truthZone, habits: ["wine", "coffee", "snack", "water", "vape"].map { HabitInfo(id: $0, createdAt: created, archived: false) },
        uses: uses)
    input.habitNames["water"] = "Water"
    input.habitNames["vape"] = "Vape"
    return input
}
