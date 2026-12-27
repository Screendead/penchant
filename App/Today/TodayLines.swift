import Engine
import Kit
import Store
import SwiftUI

/// Offline: what is shown is this phone's, and how many of its entries are still to go.
struct OfflineLines: View {
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let waiting = journal.entries(on: journal.day).filter { journal.pending.contains($0.id) }.count
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text("Offline. Showing what this device has saved; new entries sync when you reconnect.").type(TypeScale.bodyS)
            if waiting > 0 { Text("\(waiting) \(waiting == 1 ? "entry" : "entries") not yet synced").type(TypeScale.bodyS, .accent) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.m)
        .padding(.vertical, Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.tile)
        .accessibilityElement(children: .combine)
    }
}

/// Under the dial, the day's feelings, each at its time, and how the day went overall. It opens the mood history; with
/// none given it is the way in.
struct MoodDayLine: View {
    let day: DayKey
    static let shown = 3
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    private var logs: [(mood: Mood, log: MoodLog)] {
        journal.moods.compactMap { mood in
            guard case .log(let log)? = mood.content else { return nil }
            let on = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            return (on ?? journal.days.day(containing: mood.createdAt.date)) == day ? (mood, log) : nil
        }
    }

    var body: some View {
        let logs = logs, recent = logs.suffix(Self.shown)
        Button { navigator.open(.moodHistory) } label: {
            HStack(spacing: Space.xs) {
                if recent.isEmpty {
                    Text("How you\u{2019}ve felt").type(TypeScale.bodyS, .muted)
                } else {
                    // On one line, centred, while it fits; wrapped when it does not.
                    ViewThatFits(in: .horizontal) {
                        flow(recent, of: logs.count).fixedSize()
                        flow(recent, of: logs.count)
                    }
                }
                Image(systemName: "chevron.right").type(TypeScale.bodyS, .muted).accessibilityHidden(true)
            }
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.xxs)
            .frame(minHeight: 36)
            .pillGround()
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.quietButton))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(logs.isEmpty ? "How you\u{2019}ve felt" : logs.map { says($0.mood, $0.log) }.joined(separator: ", "))
        .accessibilityHint("Opens your mood history")
        .accessibilityAddTraits(.isButton)
    }

    private func flow(_ recent: ArraySlice<(mood: Mood, log: MoodLog)>, of count: Int) -> some View {
        WordFlow(spacing: Space.xs) {
            ForEach(recent, id: \.mood.id) { item($0.mood, $0.log) }
            if count > recent.count { Text("+\(count - recent.count)").type(TypeScale.bodyS, .muted) }
        }
    }

    private func when(_ mood: Mood, _ log: MoodLog) -> String { log.span == .today ? "Overall" : journal.timeWords(mood.createdAt.date) }
    private func says(_ mood: Mood, _ log: MoodLog) -> String { "\(when(mood, log)) \(MoodStrength.says(log).joined(separator: " and "))" }

    private func item(_ mood: Mood, _ log: MoodLog) -> some View {
        HStack(spacing: Space.xxs) {
            Text(when(mood, log)).type(TypeScale.monoS, .muted)
            PetalMark(hue: log.feelings.first.map { look.palette.mood.family($0.family) })
            Text(
                log.feelings.isEmpty
                    ? "Can\u{2019}t say" : log.feelings.map { MoodVocabulary.shared.label(word: $0.word, family: $0.family) }.joined(separator: ", ")
            )
            .type(TypeScale.bodyS)
        }
        .lineLimit(1)
    }
}

/// A feeling's petal as the dial draws it, small and upright; hollow for "can't say".
struct PetalMark: View {
    let hue: MoodHue?
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 12
    @Environment(\.look) private var look

    var body: some View {
        ZStack {
            if let hue { Petal().fill(hue.fill.color) } else { Petal().stroke(look.palette.text.color, lineWidth: 1) }
        }
        .frame(width: size * 0.7, height: size)
        .accessibilityHidden(true)
    }
}

private struct Petal: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.minX - r.width * 0.45, y: r.minY + r.height * 0.45))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX + r.width * 0.45, y: r.minY + r.height * 0.45))
        return p
    }
}

/// The day's note, its first line; a tap opens it.
struct DayNoteLine: View {
    let day: DayKey
    let note: String
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Button { navigator.start(.dayNote(day: day)) } label: {
            Text(note.split(whereSeparator: \.isNewline).first.map(String.init) ?? note).type(TypeScale.body).lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .padding(.horizontal, Space.m)
                .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.card))
        .card(.tile)
        .accessibilityLabel("Note: \(note)")
        .accessibilityHint("Opens the note")
    }
}

/// "About 140 mg in you now, 70 mg at 23:00", a line a habit whose strength is known; a tap opens the hours.
struct StillInYouLine: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings

    var body: some View {
        // The amount falls by the minute.
        let _ = journal.minute
        let lines = journal.day == journal.today ? journal.inYouLines(bedtime: settings.number(.bedtime)) : []
        if !lines.isEmpty {
            Button { navigator.open(.stillInYou) } label: {
                VStack(spacing: Space.xxs) { ForEach(lines, id: \.self) { Text($0).type(TypeScale.bodyS).multilineTextAlignment(.center) } }
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.xxs)
                    .frame(minHeight: 36)
                    .pillGround()
                    .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.quietButton))
            .accessibilityElement(children: .combine)
        }
    }
}

extension JournalModel {
    /// "Caffeine: about 140 mg in you now, 70 mg at 23:00", for each thing with some still there.
    func inYouLines(bedtime minute: Int) -> [String] {
        let now = clock(), bed = BodyLoad.nextBedtime(after: now, minute: minute, timeZone: timeZone)
        return bodyLoad(bedtime: bed).compactMap { band in
            // Between the two points either side of this minute.
            guard let after = band.points.firstIndex(where: { $0.at > now }), after > 0 else { return nil }
            let a = band.points[after - 1], b = band.points[after]
            let here = a.middle + (b.middle - a.middle) * now.timeIntervalSince(a.at) / b.at.timeIntervalSince(a.at)
            guard here > 0.05 else { return nil }
            let say: @MainActor (Double) -> String = { [self] x in
                band.substance == .caffeine ? "\(number((x / 5).rounded() * 5)) mg" : "\(number((x * 10).rounded() / 10)) units"
            }
            let name = firstHabit(of: band.substance).flatMap(habit)?.name ?? ""
            let later = band.atBedtime.map { $0.middle < 0.05 ? ", clear by \(timeWords(bed ?? now))" : ", \(say($0.middle)) at \(timeWords(bed ?? now))" } ?? ""
            return "\(name): about \(say(here)) in you now\(later)"
        }
    }

    /// Today's hours shaded by how much was, is or will be left, against the most of them.
    func bodyBand(on day: DayKey) -> [DialBand] {
        guard day == today else { return [] }
        let from = days.start(of: day), to = days.start(of: day.adding(days: 1))
        return bodyLoad(bedtime: nil).flatMap { band -> [DialBand] in
            let points = band.points.filter { $0.at >= from && $0.at < to }
            guard let most = points.map(\.middle).max(), most > 0, let slot = firstHabit(of: band.substance).map(slot(of:)) else { return [] }
            return points.filter { $0.middle / most > 0.03 }.map { p in
                let minute = Double(days.clockMinutes(of: p.at))
                return DialBand(from: minute, to: min(minute + Double(BodyLoad.stepMinutes), 1440), depth: p.middle / most, slot: slot)
            }
        }
    }

    /// The day's sessions not yet done, hollow at their times on the dial's rim.
    func sessionsToCome(on day: DayKey) -> [RimMark] {
        guard day == today, chosen.contains(.training) else { return [] }
        return scheduled().filter { days.day(containing: $0.at) == day && $0.plan.kind != .snack }.compactMap { session in
            guard let ref = session.ref else { return nil }
            return RimMark(
                id: "coming-\(ref)", minute: days.clockMinutes(of: session.at), minutes: session.plan.minutes, done: false,
                label: "\(session.plan.title) at \(timeWords(session.at)), \(session.plan.minutes) minutes, to do")
        }
    }
}
