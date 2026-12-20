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
    /// The log open in the mood flow, read again when the flow closes.
    @State private var opened: String?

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
                let mapped = points.filter { $0.day > journal.today.adding(days: -Self.mapDays) }
                if !mapped.isEmpty {
                    MoodMap(points: mapped, today: journal.today, named: $named).padding(.top, Space.xxl)
                }
                calendar(points, records: records).padding(.top, Space.xxxl)
                logs(records, points: points).padding(.top, Space.xxl)
            }
        }
        .task {
            let read = await journal.allRecords(.moods)
            let live = Set((journal.records[.moods] ?? []).map(\.id))
            older = read.filter { !live.contains($0.id) }
            if namesLatest {
                named = journal.moodPoints(allRecords).last?.id
            }
        }
        .onChange(of: navigator.flow == nil) { _, closed in
            guard closed, let id = opened else { return }
            opened = nil
            Task { await reread(id) }
        }
    }

    private var allRecords: [SealedRecord] {
        let live = journal.records[.moods] ?? []
        let ids = Set(live.map(\.id))
        return ((older ?? []).filter { !ids.contains($0.id) } + live).sorted { $0.createdAt.date < $1.createdAt.date }
    }

    /// An older log changed or went in the flow; the live window already shows its own changes.
    private func reread(_ id: String) async {
        guard var list = older, let at = list.firstIndex(where: { $0.id == id }) else { return }
        if let fresh = await journal.record(.moods, byID: id) {
            list[at] = fresh
        } else {
            list.remove(at: at)
        }
        older = list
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
                        navigator.open(.historyDay(day.day, habitID: nil))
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

    private struct Row: Identifiable {
        let id: String
        let day: DayKey
        let at: Date
        let title: String
        let overall: Bool
    }

    /// The shown month's logs, newest day first, "Can't say" included.
    private func logs(_ records: [SealedRecord], points: [MoodPoint]) -> some View {
        let month = shownMonth ?? journal.today
        let byID = Dictionary(points.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let rows: [Row] = records.compactMap { record in
            guard let mood = record.mood, case .log(let log)? = mood.content else { return nil }
            let at = mood.createdAt.date
            let point = byID[mood.id]
            let described = log.span == .today ? log.day.flatMap(DayKey.init(parsing:)) : nil
            let day = point?.day ?? described ?? journal.days.day(containing: at)
            let title = log.cantSay ? "Can\u{2019}t say" : point.map { $0.name.prefix(1).uppercased() + $0.name.dropFirst() }
            guard let title else { return nil }
            return Row(id: mood.id, day: day, at: at, title: title, overall: log.span == .today)
        }
        .filter { $0.day.year == month.year && $0.day.month == month.month }
        let days = Dictionary(grouping: rows, by: \.day).sorted { $0.key > $1.key }
        return VStack(alignment: .leading, spacing: Space.xl) {
            ForEach(days, id: \.key) { day, rows in
                VStack(alignment: .leading, spacing: 0) {
                    Text(journal.dayWords(day)).type(TypeScale.label, .muted).accessibilityAddTraits(.isHeader)
                    ForEach(rows.sorted { $0.at > $1.at }) { row in
                        LinkRow(row.title, lead: row.overall ? "Overall" : journal.timeWords(row.at)) {
                            opened = row.id
                            navigator.start(.moodEdit(id: row.id))
                        }
                    }
                }
            }
        }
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
                                Circle().fill(hue.fill.color)
                            } else {
                                Circle().strokeBorder(hue.fill.color, lineWidth: 2.5)
                            }
                        }
                        .frame(width: size, height: size)
                        .overlay { if on { Circle().strokeBorder(p.text.color, lineWidth: 2).padding(-4) } }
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
                    Circle().fill(p.mood.family(point.family).fill.color).frame(width: 10, height: 10)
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
                    Circle().fill(look.palette.mood.family(family.id).fill.color).frame(width: 10, height: 10)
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
