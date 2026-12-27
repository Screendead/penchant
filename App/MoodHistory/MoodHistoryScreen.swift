import Engine
import Kit
import Store
import SwiftUI

/// History › Mood: the last two weeks in a sentence, the map, a month as a calendar, then that month's logs by day.
struct MoodHistoryScreen: View {
    /// Opens with the newest dot on the map named, for renders.
    var namesLatest = false

    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    /// The whole-journal read, records older than the live window; the live ones are read on every pass.
    @State private var older: [SealedRecord]?
    @State private var named: String?
    @State private var shownMonth: DayKey?
    /// The day the page goes to, its moods named under its date.
    @State private var picked: DayKey?

    /// The map's span; the last `fullDays` of it filled.
    static let mapDays = 30
    static let fullDays = 7
    static let stepWords = ["very unpleasant", "unpleasant", "mixed", "pleasant", "very pleasant"]

    var body: some View {
        let records = allRecords
        let points = journal.moodPoints(records).map(spelled)
        Page("History", back: { navigator.back() }) {
            Text("Mood").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if older != nil, records.isEmpty {
                empty
            } else if !records.isEmpty {
                if let summary = MoodSummary.make(points, today: journal.today, dayModel: journal.days) {
                    Text(summary.sentence).type(TypeScale.bodyL).padding(.top, Space.xl)
                }
                week(records).padding(.top, RowGroup<EmptyView>.gap)
                let mapped = points.filter { $0.day > journal.today.adding(days: -Self.mapDays) }
                if !mapped.isEmpty {
                    MoodMap(points: mapped, today: journal.today, named: $named).padding(.top, RowGroup<EmptyView>.gap)
                }
                calendar(points, records: records).padding(.top, RowGroup<EmptyView>.gap)
                logs(records).padding(.top, RowGroup<EmptyView>.gap)
                BeforeHabits(moods: records.compactMap(\.mood)).padding(.top, RowGroup<EmptyView>.gap)
            }
        }
        .task(id: journal.wholeRevision) {
            let read = await journal.allRecords(.moods)
            let live = Set((journal.records[.moods] ?? []).map(\.id))
            older = read.filter { !live.contains($0.id) }
            if namesLatest {
                named = journal.moodPoints(allRecords).last?.id
            }
        }
    }

    private var allRecords: [SealedRecord] {
        let live = journal.records[.moods] ?? []
        let ids = Set(live.map(\.id))
        return ((older ?? []).filter { !ids.contains($0.id) } + live).sorted { $0.createdAt.date < $1.createdAt.date }
    }

    /// The day a mood is about: its own for "Today overall", else the one it was given on.
    private func day(of mood: Mood, _ log: MoodLog) -> DayKey {
        (log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil) ?? journal.days.day(containing: mood.createdAt.date)
    }

    private func logged(_ records: [SealedRecord]) -> [(mood: Mood, log: MoodLog)] {
        records.compactMap { record in
            guard let mood = record.mood, case .log(let log)? = mood.content else { return nil }
            return (mood, log)
        }
    }

    /// The last seven days, each with its feelings as petals; a tap goes to that day's moods.
    private func week(_ records: [SealedRecord]) -> some View {
        let byDay = Dictionary(grouping: logged(records)) { day(of: $0.mood, $0.log) }
        return HStack(spacing: Space.xxs) {
            ForEach((0..<7).reversed(), id: \.self) { back in
                let d = journal.today.adding(days: -back), moods = byDay[d] ?? []
                Button { picked = d } label: {
                    VStack(spacing: Space.xs) {
                        Text(["M", "T", "W", "T", "F", "S", "S"][d.weekdayIndex]).type(TypeScale.label, .muted)
                        WordFlow(spacing: 1) {
                            ForEach(Array(moods.flatMap(\.log.feelings).prefix(6).enumerated()), id: \.offset) { _, f in
                                PetalMark(hue: look.palette.mood.family(f.family))
                            }
                        }
                        .frame(height: 30, alignment: .top)
                        Text("\(d.day)").type(TypeScale.monoS, d == journal.today ? .text : .muted)
                    }
                    .padding(.vertical, Space.xs)
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .card(.tile)
                .disabled(moods.isEmpty)
                .accessibilityLabel("\(journal.dayWords(d)), \(moods.count == 1 ? "1 mood" : "\(moods.count) moods")")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            Text("No moods logged yet.").type(TypeScale.bodyL, .muted)
            PrimaryButton("Log a mood") { navigator.start(.mood(entryID: nil)) }
        }
        .padding(.top, Space.xl)
    }

    /// The point with its about tags as words: "work", a habit's name.
    private func spelled(_ point: MoodPoint) -> MoodPoint {
        let about = point.about.compactMap { tag -> String? in
            if tag.hasPrefix("habit:") { return journal.habit(String(tag.dropFirst(6)))?.name }
            return Self.subjects.contains(tag) ? tag : nil
        }
        return MoodPoint(
            id: point.id, day: point.day, at: point.at, pleasantness: point.pleasantness, energy: point.energy,
            family: point.family, name: point.name, about: about)
    }

    private static let subjects: Set<String> = ["work", "people", "body", "food", "sleep", "training"]

    // MARK: Calendar

    private func calendar(_ points: [MoodPoint], records: [SealedRecord]) -> some View {
        let today = journal.today
        let month = shownMonth ?? today
        let first = records.first.map { journal.days.day(containing: $0.createdAt.date) } ?? today
        let earliest = min(first, points.map(\.day).min() ?? today)
        let canGoBack = (month.year, month.month) > (earliest.year, earliest.month)
        let canGoOn = (month.year, month.month) < (today.year, today.month)
        let days = MoodCalendar.month(holding: month, points, today: today)
        let lead = days.first?.day.weekdayIndex ?? 0
        let p = look.palette
        return VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: Space.s) {
                Text(monthWords(month)).type(TypeScale.rowTitle).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                RoundButton("\u{2039}", says: "Month before") { shownMonth = previousMonth(month) }
                    .disabled(!canGoBack).opacity(canGoBack ? 1 : 0.3)
                RoundButton("\u{203A}", says: "Month after") { shownMonth = nextMonth(month) }
                    .disabled(!canGoOn).opacity(canGoOn ? 1 : 0.3)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xxs), count: 7), spacing: Space.xxs) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, letter in
                    Text(letter).type(TypeScale.label, .muted).accessibilityHidden(true)
                }
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: Sizes.hitTarget) }
                ForEach(days) { day in
                    Button {
                        picked = day.day
                    } label: {
                        cell(day, today: today)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cellWords(day))
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            HStack(spacing: Space.xs) {
                Text("Unpleasant").type(TypeScale.label, .muted)
                ForEach(0..<5, id: \.self) { step in
                    RoundedRectangle(cornerRadius: look.corner(4))
                        .fill(p.mood.scale(step).fill.color)
                        .frame(width: 18, height: 10)
                }
                Text("Pleasant").type(TypeScale.label, .muted)
            }
            .accessibilityHidden(true)
            .padding(.top, Space.xs)
        }
    }

    private func cell(_ day: MoodCalendarDay, today: DayKey) -> some View {
        let p = look.palette
        let hue = day.pleasantness.map { p.mood.scale(MoodPalette.step($0)) }
        let shape = RoundedRectangle(cornerRadius: look.corner(10))
        return Text("\(day.day.day)")
            .type(TypeScale.body, hue == nil ? .muted : .text)
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
            .background { if let hue { shape.fill(hue.wash.color) } }
            .overlay(alignment: .bottom) {
                if let hue { Capsule().fill(hue.fill.color).frame(width: 16, height: 4).padding(.bottom, 5) }
            }
            .overlay { if day.day == today { shape.strokeBorder(p.outline.color, lineWidth: 1.5) } }
            .contentShape(shape)
    }

    private func cellWords(_ day: MoodCalendarDay) -> String {
        let date = journal.dayWords(day.day)
        guard let mean = day.pleasantness else { return "\(date), no moods" }
        return "\(date), \(day.logs == 1 ? "1 mood" : "\(day.logs) moods"), \(Self.stepWords[MoodPalette.step(mean)])"
    }

    private func monthWords(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).month(.wide).year()
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: day).addingTimeInterval(12 * 3600).formatted(style)
    }

    private func previousMonth(_ day: DayKey) -> DayKey {
        DayKey(year: day.month == 1 ? day.year - 1 : day.year, month: day.month == 1 ? 12 : day.month - 1, day: 1)!
    }

    private func nextMonth(_ day: DayKey) -> DayKey {
        DayKey(year: day.month == 12 ? day.year + 1 : day.year, month: day.month == 12 ? 1 : day.month + 1, day: 1)!
    }

    // MARK: Each day's logs

    /// The shown month's moods, newest day first, "Can't say" included; with a day picked, that day's alone.
    private func logs(_ records: [SealedRecord]) -> some View {
        let month = shownMonth ?? journal.today
        let rows = logged(records).map { (day: day(of: $0.mood, $0.log), mood: $0.mood, log: $0.log) }
            .filter { picked == nil ? $0.day.year == month.year && $0.day.month == month.month : $0.day == picked }
        let days = Dictionary(grouping: rows, by: \.day).sorted { $0.key > $1.key }
        return VStack(alignment: .leading, spacing: Space.xl) {
            if let picked {
                HStack {
                    if rows.isEmpty { Text("\(journal.dayWords(picked)): no moods.").type(TypeScale.body, .muted) }
                    Spacer(minLength: 0)
                    QuietButton("The whole month") { self.picked = nil }
                }
            }
            ForEach(days, id: \.key) { day, rows in
                VStack(alignment: .leading, spacing: 0) {
                    Text(journal.dayWords(day)).type(TypeScale.label, .muted).accessibilityAddTraits(.isHeader)
                    ForEach(rows.sorted { $0.mood.createdAt.date > $1.mood.createdAt.date }, id: \.mood.id) { MoodRow(mood: $0.mood, log: $0.log) }
                }
            }
        }
        .changes(on: picked)
    }
}

/// One mood: when, each feeling with its colour and how strong, what it was about, what asked for it, and its note.
struct MoodRow: View {
    let mood: Mood
    let log: MoodLog
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    private var details: String {
        let about = log.about.compactMap { MoodPages.aboutWords($0, journal) }.joined(separator: ", ")
        let asked = log.promptKind == .checkIn || log.via == .checkIn ? "Check-in" : log.promptKind == .entry || log.activityID != nil ? "After a log" : nil
        return [about.isEmpty ? nil : about, asked].compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        Button { navigator.start(.moodEdit(id: mood.id)) } label: {
            HStack(alignment: .top, spacing: Space.m) {
                Text(log.span == .today ? "Overall" : journal.timeWords(mood.createdAt.date)).type(TypeScale.monoM, .muted)
                    .frame(minWidth: 52, alignment: .leading)
                VStack(alignment: .leading, spacing: Space.xxs) {
                    WordFlow(spacing: Space.s) {
                        if log.cantSay || log.feelings.isEmpty {
                            Text("Can\u{2019}t say").type(TypeScale.rowTitle)
                        }
                        ForEach(Array(log.feelings.enumerated()), id: \.offset) { _, f in
                            HStack(spacing: Space.xxs) {
                                PetalMark(hue: look.palette.mood.family(f.family))
                                Text(MoodStrength.says(.init(family: f.family, word: f.word, strength: f.strength.map(Int.init)))).type(TypeScale.rowTitle)
                            }
                        }
                    }
                    if !details.isEmpty { Text(details).type(TypeScale.bodyS, .muted) }
                    if let note = log.note { Text(note).type(TypeScale.body).lineLimit(3).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").type(TypeScale.bodyS, .muted).accessibilityHidden(true)
            }
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { LineRule() }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// For each habit, how many of its last 30 days' entries had a feeling given in the two hours before or with it, and
/// which. Counted as they are.
private struct BeforeHabits: View {
    let moods: [Mood]
    @State private var entries: [Entry] = []
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private struct Found: Identifiable {
        let id: String
        let had: Int
        let of: Int
        let feelings: [(family: String, word: String?, count: Int)]
    }

    private var found: [Found] {
        let timed = moods.compactMap { mood -> (at: Date, entry: String?, feelings: [MoodFeeling])? in
            guard case .log(let log)? = mood.content, log.span == .now, !log.cantSay, !log.feelings.isEmpty else { return nil }
            return (mood.createdAt.date, log.activityID, log.feelings)
        }
        return journal.activeHabits.compactMap { habit in
            let own = entries.filter { $0.viceID == habit.id }
            func before(_ t: (at: Date, entry: String?, feelings: [MoodFeeling]), _ e: Entry) -> Bool {
                let gap = e.createdAt.date.timeIntervalSince(t.at)
                return t.entry == e.id || (gap >= 0 && gap <= 2 * 3600)
            }
            var counts: [String: (family: String, word: String?, count: Int)] = [:]
            for t in timed where own.contains(where: { before(t, $0) }) {
                for f in t.feelings { counts["\(f.family)/\(f.word ?? "")", default: (f.family, f.word, 0)].count += 1 }
            }
            guard !counts.isEmpty else { return nil }
            return Found(
                id: habit.id, had: own.filter { e in timed.contains { before($0, e) } }.count, of: own.count,
                feelings: counts.sorted { (-$0.value.count, $0.key) < (-$1.value.count, $1.key) }.map(\.value))
        }
    }

    var body: some View {
        let found = found
        RowGroup("Before your habits") {
            if found.isEmpty { Text("Nothing logged in the two hours before a habit entry yet.").type(TypeScale.body, .muted).padding(.vertical, Space.s) }
            ForEach(found) { row in
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.xs) {
                        HabitDot(slot: journal.slot(of: row.id), diameter: 10)
                        Text(journal.habit(row.id)?.name ?? "").type(TypeScale.rowTitle)
                    }
                    Text("Before \(row.had) of \(row.of) \(row.of == 1 ? "entry" : "entries")").type(TypeScale.bodyS, .muted)
                    WordFlow(spacing: Space.m) {
                        ForEach(Array(row.feelings.prefix(8).enumerated()), id: \.offset) { _, f in
                            HStack(spacing: Space.xxs) {
                                PetalMark(hue: look.palette.mood.family(f.family))
                                Text(MoodVocabulary.shared.label(word: f.word, family: f.family)).type(TypeScale.body)
                                Text("\(f.count)").type(TypeScale.monoS, .muted)
                            }
                        }
                    }
                }
                .padding(.vertical, Space.s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { LineRule() }
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: journal.wholeRevision) { entries = await journal.entries(from: journal.today.adding(days: -29)) }
    }
}

/// Energy up, pleasantness across, each log a dot in its family's colour, the last week's filled and older ones
/// rings; a tap names the nearest dot.
struct MoodMap: View {
    let points: [MoodPoint]
    let today: DayKey
    @Binding var named: String?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    private static let dot: CGFloat = 12
    private static let reach: CGFloat = 44

    var body: some View {
        let p = look.palette
        VStack(alignment: .leading, spacing: Space.s) {
            Text("High energy").type(TypeScale.label, .muted).frame(maxWidth: .infinity)
            GeometryReader { box in
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(p.line.color, lineWidth: 1)
                    p.line.color.frame(width: 1).frame(maxWidth: .infinity)
                    p.line.color.frame(height: 1).frame(maxHeight: .infinity)
                    ForEach(points) { point in
                        let on = point.id == named
                        let hue = p.mood.family(point.family)
                        let size = on ? Self.dot * 1.6 : Self.dot
                        Group {
                            if on || isRecent(point) {
                                look.dot.fill(hue.fill.color)
                            } else {
                                look.dot.strokeBorder(hue.fill.color, lineWidth: 2.5)
                            }
                        }
                        .frame(width: size, height: size)
                        .overlay { if on { look.dot.strokeBorder(p.text.color, lineWidth: 2).padding(-4) } }
                        .position(place(point, in: box.size))
                            .zIndex(on ? 1 : 0)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { at in named = nearest(to: at, in: box.size) }
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement()
            .accessibilityLabel("Energy and pleasantness, last \(MoodHistoryScreen.mapDays) days")
            .accessibilityValue(summaryWords)
            HStack {
                Text("Unpleasant").type(TypeScale.label, .muted)
                Spacer(minLength: Space.xs)
                Text("Low energy").type(TypeScale.label, .muted)
                Spacer(minLength: Space.xs)
                Text("Pleasant").type(TypeScale.label, .muted)
            }
            .accessibilityHidden(true)
            if let point = points.first(where: { $0.id == named }) {
                HStack(spacing: Space.xs) {
                    look.dot.fill(p.mood.family(point.family).fill.color).frame(width: 10, height: 10)
                    Text(point.name.prefix(1).uppercased() + point.name.dropFirst()).type(TypeScale.rowTitle)
                    Text("\(journal.dayWords(point.day)), \(journal.timeWords(point.at))").type(TypeScale.body, .muted)
                }
                .padding(.top, Space.xs)
                .accessibilityElement(children: .combine)
            }
            key.padding(.top, Space.s)
        }
    }

    /// The families on the map, in the wheel's order, each with its colour.
    private var key: some View {
        let shown = Set(points.map(\.family))
        let families = MoodVocabulary.shared.families.filter { shown.contains($0.id) }
        return WordFlow(spacing: Space.s) {
            ForEach(families) { family in
                HStack(spacing: Space.xxs) {
                    look.dot.fill(look.palette.mood.family(family.id).fill.color).frame(width: 10, height: 10)
                    Text(family.label).type(TypeScale.bodyS, .muted)
                }
                .padding(.trailing, Space.xs)
            }
        }
        .accessibilityHidden(true)
    }

    private func isRecent(_ point: MoodPoint) -> Bool { point.day > today.adding(days: -MoodHistoryScreen.fullDays) }

    private func place(_ point: MoodPoint, in size: CGSize) -> CGPoint {
        let (jx, jy) = Self.jitter(point.id)
        let inset = Self.dot
        let x = min(max((point.pleasantness + 1) / 2 + jx, 0), 1)
        let y = min(max(1 - (point.energy + 1) / 2 + jy, 0), 1)
        return CGPoint(x: inset + (size.width - 2 * inset) * x, y: inset + (size.height - 2 * inset) * y)
    }

    private func nearest(to at: CGPoint, in size: CGSize) -> String? {
        let hit = points.map { p -> (String, CGFloat) in
            let c = place(p, in: size)
            return (p.id, hypot(c.x - at.x, c.y - at.y))
        }
        .min { $0.1 < $1.1 }
        guard let hit, hit.1 <= Self.reach else { return nil }
        return hit.0
    }

    /// Up to 0.04 of the map either way, fixed by the log's id so logs of one word sit apart and stay put.
    static func jitter(_ id: String) -> (Double, Double) {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in id.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01B3
        }
        let x = Double(hash & 0xFFFF) / 0xFFFF
        let y = Double(hash >> 16 & 0xFFFF) / 0xFFFF
        return ((x - 0.5) * 0.08, (y - 0.5) * 0.08)
    }

    private var summaryWords: String {
        let pleasant = points.filter { $0.pleasantness > 0 }.count
        let unpleasant = points.filter { $0.pleasantness < 0 }.count
        let high = points.filter { $0.energy > 0 }.count
        let low = points.filter { $0.energy < 0 }.count
        return "\(points.count) moods: \(pleasant) pleasant, \(unpleasant) unpleasant; \(high) high energy, \(low) low energy"
    }
}
