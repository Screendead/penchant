import Engine
import Kit
import Store
import SwiftUI

/// A time of day in a pill; a tap opens the dial to set it.
struct TimePill: View {
    let label: String
    @Binding var minutes: Int
    var limit: Int?
    @State private var open = false

    var body: some View {
        PickerPill(label: label, value: BodyWords.clock(minutes), open: $open) {
            TimeDial(minutes: $minutes, limit: limit)
        }
    }
}

/// A named time of day in a row.
struct ClockPicker: View {
    let label: String
    @Binding var minutes: Int

    var body: some View {
        HStack {
            Text(label).type(TypeScale.cardRow)
            Spacer(minLength: Space.s)
            TimePill(label: label, minutes: $minutes)
        }
        .frame(minHeight: Sizes.cardRow)
    }
}

/// A day in a pill; a tap opens a month to pick it from.
struct DayPill: View {
    let label: String
    @Binding var day: DayKey
    var from: DayKey?
    var through: DayKey?
    @State private var open = false
    @Environment(JournalModel.self) private var journal

    var body: some View {
        PickerPill(label: label, value: journal.nearDayWords(day), open: $open) {
            MonthGridPicker(day: $day, from: from, through: through)
        }
    }
}

private struct PickerPill<Picker: View>: View {
    let label: String
    let value: String
    @Binding var open: Bool
    @ViewBuilder let picker: () -> Picker

    var body: some View {
        ChoiceChip(value, on: false) { open = true }
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .popup(isPresented: $open) {
                VStack(spacing: Space.l) {
                    picker()
                    PrimaryButton("Done") { open = false }
                }
            }
    }
}

/// A month at a time, Monday first, with a year back and on for dates long ago.
struct MonthGridPicker: View {
    @Binding var day: DayKey
    var from: DayKey?
    var through: DayKey?
    /// Steps by years too.
    var years = false
    @State private var month: DayKey?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let first = month ?? DayKey(year: day.year, month: day.month, day: 1)!
        VStack(spacing: Space.m) {
            HStack(spacing: Space.xs) {
                if years { step(-12, "A year back", from: first, double: true) }
                step(-1, "Month before", from: first)
                Text(title(first)).type(TypeScale.displayM).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                step(1, "Month after", from: first)
                if years { step(12, "A year on", from: first, double: true) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: Space.xxs) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, letter in
                    Text(letter).type(TypeScale.bodyS, .muted).accessibilityHidden(true)
                }
                ForEach(0..<first.weekdayIndex, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(days(first), id: \.self) { cell($0) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func step(_ months: Int, _ says: String, from first: DayKey, double: Bool = false) -> some View {
        let next = Self.moved(first, by: months)
        let last = Self.moved(next, by: 1).adding(days: -1)
        let on = (from.map { last >= $0 } ?? true) && (through.map { next <= $0 } ?? true)
        return GlyphButton(says: says) {
            month = next
        } mark: {
            HStack(spacing: -10) {
                ForEach(0..<(double ? 2 : 1), id: \.self) { _ in AppIcon(.back, size: 18) }
            }
            .scaleEffect(x: months > 0 ? -1 : 1)
        }
        .disabled(!on)
    }

    private func cell(_ d: DayKey) -> some View {
        let on = d == day
        let out = from.map { d < $0 } ?? false || through.map { d > $0 } ?? false
        return Button { day = d } label: {
            Text("\(d.day)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background { if on { look.dot.fill(look.palette.accent.color).frame(width: 40, height: 40) } }
                .overlay { if d == journal.today, !on { look.dot.strokeBorder(look.palette.outline.color, lineWidth: 1.5).frame(width: 40, height: 40) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.glyph))
        .disabled(out)
        .opacity(out ? 0.3 : 1)
        .accessibilityLabel(journal.longDayWords(d))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func days(_ first: DayKey) -> [DayKey] {
        (0..<31).map { first.adding(days: $0) }.filter { $0.month == first.month }
    }

    private static func moved(_ first: DayKey, by months: Int) -> DayKey {
        let index = first.year * 12 + first.month - 1 + months
        return DayKey(year: index / 12, month: index % 12 + 1, day: 1)!
    }

    private func title(_ first: DayKey) -> String {
        var style = Date.FormatStyle(locale: journal.locale, timeZone: journal.timeZone).month(.wide).year()
        style.calendar = Calendar(identifier: .gregorian)
        return journal.days.start(of: first).addingTimeInterval(12 * 3600).formatted(style)
    }
}

extension JournalModel {
    /// `date`'s minutes past its local midnight, and its day, as bindings to set it by.
    func minutes(of date: Binding<Date>) -> Binding<Int> {
        Binding(
            get: { self.days.clockMinutes(of: date.wrappedValue) },
            set: { date.wrappedValue = self.date(self.days.day(containing: date.wrappedValue), minutes: $0) })
    }

    func day(of date: Binding<Date>) -> Binding<DayKey> {
        Binding(
            get: { self.days.day(containing: date.wrappedValue) },
            set: { date.wrappedValue = self.date($0, minutes: self.days.clockMinutes(of: date.wrappedValue)) })
    }

    /// On the day the clocks change a wall time is not its minutes after midnight.
    private func date(_ day: DayKey, minutes: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: days.start(of: day))
            ?? days.start(of: day).addingTimeInterval(Double(minutes) * 60)
    }
}
