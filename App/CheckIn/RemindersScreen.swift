import Kit
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// Settings › Reminders: "Allow reminders", then check-ins (pace, window, bedtime), weigh-in and mood
/// prompts, then the "Still there?" switch. Every change is offered in the Undo bar.
struct RemindersScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase
    @State private var editing: Editing?
    @State private var permission: NotifyPermission?

    init(editing: Editing? = nil) { _editing = State(initialValue: editing) }

    enum Editing: Equatable { case pace, window, bedtime, moodPrompts, weighIn, weighInTime }

    var body: some View {
        Group {
            if let editing { page(editing) } else { list }
        }
        .changes(on: editing)
        .task(id: phase) { permission = await notifier.permission() }
    }

    private var allOff: Bool { settings.allRemindersOff }

    private var list: some View {
        Page(navigator.settingsBack, back: { navigator.back() }) {
            Text("Reminders").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            RowGroup {
                SwitchRow("Allow reminders", on: Binding(get: { !allOff }, set: { turnOffAll(!$0) }))
                if permission == .denied && !allOff {
                    LinkRow("Notifications are off for Penchant", value: "iPhone Settings") { openSystemSettings() }
                }
                // Settings come back with a phone's backup and iOS's permission does not.
                if permission == .notAsked && settings.checkInPace != .off {
                    LinkRow("Notifications are off for Penchant", value: "Turn on") { askPermission() }
                }
            }
            RowGroup {
                LinkRow("Check-ins on this iPhone", value: paceWords) { editing = .pace }
                if settings.checkInPace != .off {
                    LinkRow("Check-in window", value: windowWords) { editing = .window }
                }
                LinkRow("Bedtime", value: clock(settings.number(.bedtime))) { editing = .bedtime }
                LinkRow("Weigh-in", value: weighInWords) { editing = .weighIn }
                if settings.number(.weighInDay) != 0 {
                    LinkRow("Weigh-in time", value: clock(settings.number(.weighInTime))) { editing = .weighInTime }
                }
                LinkRow("Ask how you feel after a log", value: moodWords) { editing = .moodPrompts }
            }
            if journal.trainingProfile != nil {
                RowGroup {
                    SwitchRow(
                        "When a session is due",
                        on: Binding(
                            get: { settings.isOn(.sessionReminders) },
                            set: { change([.sessionReminders: .on($0)], $0 ? "Session reminders on." : "Session reminders off.") }))
                    SwitchRow(
                        "How you feel the morning after",
                        value: settings.isOn(.morningChecks) ? "09:00" : nil,
                        on: Binding(
                            get: { settings.isOn(.morningChecks) },
                            set: { change([.morningChecks: .on($0)], $0 ? "Morning-after question on." : "Morning-after question off.") }))
                }
            }
            RowGroup {
                SwitchRow(
                    "\u{201C}Still there?\u{201D} after an urge",
                    value: settings.isOn(.stillThereReminders) ? "15 minutes later" : nil,
                    on: Binding(
                        get: { settings.isOn(.stillThereReminders) },
                        set: { change([.stillThereReminders: .on($0)], $0 ? "\u{201C}Still there?\u{201D} on." : "\u{201C}Still there?\u{201D} off.") }))
            }
        }
    }

    // MARK: Words

    private var paceWords: String { paceWords(settings.checkInPace) }

    private func paceWords(_ pace: CheckInPace) -> String {
        switch pace {
        case .off: "Off"
        case .once: "Once a day"
        case .twice: "Twice a day"
        case .three: "3 times a day"
        }
    }

    private var windowWords: String {
        "\(clock(settings.number(.checkInWindowStart))) to \(clock(settings.number(.checkInWindowEnd)))"
    }

    private var moodWords: String {
        switch settings.moodPrompts {
        case .never: "Off"
        case .oneInThree: "1 in 3 logs"
        case .always: "Every log"
        }
    }

    private var weighInWords: String {
        let day = settings.number(.weighInDay)
        guard (1...7).contains(day) else { return "Off" }
        return "\(Self.weekdays[day - 1])s, \(clock(settings.number(.weighInTime)))"
    }

    /// `weighInDay` 1 is Monday; 0 is none.
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    private func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60 % 24, minutes % 60) }

    // MARK: Pages

    @ViewBuilder private func page(_ editing: Editing) -> some View {
        switch editing {
        case .pace: pacePage
        case .window:
            WindowPage(settings: settings, close: { self.editing = nil }) { start, end in
                change(
                    [.checkInWindowStart: .number(start), .checkInWindowEnd: .number(end)],
                    "Check-ins \(clock(start)) to \(clock(end)).")
            }
        case .bedtime:
            TimePage(title: "Bedtime", minutes: settings.number(.bedtime), close: { self.editing = nil }) {
                change([.bedtime: .number($0)], "Bedtime \(clock($0)).")
            }
        case .weighInTime:
            TimePage(title: "Weigh-in time", minutes: settings.number(.weighInTime), close: { self.editing = nil }) {
                change([.weighInTime: .number($0)], "Weigh-in at \(clock($0)).")
            }
        case .moodPrompts:
            choices(
                "Ask how you feel after a log",
                MoodPromptPace.allCases.map { pace in
                    let words =
                        switch pace {
                        case .never: "Never"
                        case .oneInThree: "1 in 3 logs"
                        case .always: "Every log"
                        }
                    return (
                        words, settings.moodPrompts == pace,
                        { change([.moodPrompts: .name(pace.rawValue)], "Ask how you feel: \(words.lowercased()).") }
                    )
                })
        case .weighIn:
            choices(
                "Weigh-in reminder",
                [("Off", settings.number(.weighInDay) == 0, { change([.weighInDay: .number(0)], "Weigh-in off.") })]
                    + Self.weekdays.enumerated().map { i, day in
                        (
                            "\(day)s", settings.number(.weighInDay) == i + 1,
                            {
                                change([.weighInDay: .number(i + 1)], "Weigh-in \(day)s, \(clock(settings.number(.weighInTime))).")
                                askPermission()
                            }
                        )
                    })
        }
    }

    private var pacePage: some View {
        let current = settings.checkInPace
        let offered = [CheckInPace.off, .once] + (current == .twice ? [current] : []) + [.three]
        return choices(
            "Check-ins on this iPhone",
            offered.map { pace in (paceWords(pace), current == pace, { setPace(pace) }) })
    }

    private func choices(_ title: String, _ rows: [(String, Bool, () -> Void)]) -> some View {
        FlowPage(title, back: { editing = nil }) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(rows.indices, id: \.self) { i in
                    ChoiceRow(rows[i].0, selected: rows[i].1) {
                        rows[i].2()
                        editing = nil
                    }
                }
            }
        }
    }

    // MARK: Changes

    /// Every change here goes through the Undo bar.
    private func change(_ changes: [SettingKey: SettingValue], _ words: String) {
        settings.set(changes, words: words, offerIn: journal)
    }

    private func setPace(_ pace: CheckInPace) {
        change([.checkInPace: .name(pace.rawValue)], pace == .off ? "Check-ins off." : "Check-ins \(paceWords(pace).lowercased()).")
        if pace != .off { askPermission() }
    }

    /// At the first yes, never at launch.
    private func askPermission() {
        guard permission == .notAsked else { return }
        Task {
            _ = await notifier.ask()
            permission = await notifier.permission()
            await CheckInSchedule(journal: journal, settings: settings, notifier: notifier).refresh()
            await WeighInReminder(journal: journal, settings: settings, notifier: notifier).refresh()
        }
    }

    private var beforeKey: String { "reminders.before.\(journal.uid)" }

    /// On: everything off, the earlier choices kept on this phone. Off: exactly those choices back.
    private func turnOffAll(_ on: Bool) {
        if on {
            let offs = Dictionary(uniqueKeysWithValues: SettingKey.allCases.compactMap { key in key.off.map { (key, $0) } })
            let made = settings.set(offs, words: "All reminders off.", offerIn: journal)
            let kept = Dictionary(uniqueKeysWithValues: made.previous.map { ($0.key.rawValue, $0.value) })
            if let data = try? JSONEncoder().encode(kept) { UserDefaults.standard.set(data, forKey: beforeKey) }
            Task {
                await notifier.cancelAll(of: .checkIn)
                await notifier.cancelAll(of: .stillThere)
                await notifier.cancelAll(of: .weighIn)
            }
        } else {
            let kept =
                UserDefaults.standard.data(forKey: beforeKey)
                .flatMap { try? JSONDecoder().decode([String: SettingValue].self, from: $0) } ?? [:]
            var previous: [SettingKey: SettingValue] = [:]
            for key in SettingKey.allCases where key.isReminder {
                previous[key] = kept[key.rawValue].flatMap { $0 == key.off ? nil : $0 } ?? key.initial
            }
            change(previous, "Reminders back on.")
            UserDefaults.standard.removeObject(forKey: beforeKey)
        }
    }

    private func openSystemSettings() {
        #if canImport(UIKit)
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        #endif
    }
}

/// The check-in window: from and to, at least 3 hours apart.
private struct WindowPage: View {
    let close: () -> Void
    let save: (Int, Int) -> Void
    @State private var start: Int
    @State private var end: Int

    init(settings: SettingsModel, close: @escaping () -> Void, save: @escaping (Int, Int) -> Void) {
        self.close = close
        self.save = save
        _start = State(initialValue: settings.number(.checkInWindowStart))
        _end = State(initialValue: settings.number(.checkInWindowEnd))
    }

    private var long: Bool { end - start >= CheckInSchedule.shortestWindow }

    var body: some View {
        FlowPage(
            "Check-in window", back: close,
            primary: FlowAction("Save", enabled: long) {
                save(start, end)
                close()
            }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ClockPicker(label: "From", minutes: $start)
                ClockPicker(label: "To", minutes: $end)
                Text(long ? " " : "At least 3 hours.").type(TypeScale.body, .muted)
            }
        }
    }
}

/// One time of day.
private struct TimePage: View {
    let title: String
    let close: () -> Void
    let save: (Int) -> Void
    @State private var minutes: Int

    init(title: String, minutes: Int, close: @escaping () -> Void, save: @escaping (Int) -> Void) {
        self.title = title
        self.close = close
        self.save = save
        _minutes = State(initialValue: minutes)
    }

    var body: some View {
        FlowPage(
            title, back: close,
            primary: FlowAction("Save") {
                save(minutes)
                close()
            }
        ) {
            ClockPicker(label: title, minutes: $minutes)
        }
    }
}

/// A 24-hour time of day, as local clock minutes.
struct ClockPicker: View {
    let label: String
    @Binding var minutes: Int
    @Environment(\.look) private var look

    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .gmt
        return c
    }

    var body: some View {
        DatePicker(
            label,
            selection: Binding(
                get: { Date(timeIntervalSince1970: Double(minutes) * 60) },
                set: {
                    let parts = Self.calendar.dateComponents([.hour, .minute], from: $0)
                    minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                }),
            displayedComponents: .hourAndMinute
        )
        .font(look.font(TypeScale.rowTitle))
        .environment(\.timeZone, .gmt)
        .environment(\.locale, Locale(identifier: "en_GB"))
    }
}
