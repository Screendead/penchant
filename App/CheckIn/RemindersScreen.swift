import Kit
import SwiftUI

#if canImport(UIKit)
    import UIKit
#endif

/// Settings › Reminders: check-ins (pace, window, bedtime), mood prompts, "Still there?", and "Turn off all
/// reminders" (`settings.turnOffAllReminders()`, undone with `settings.restore`).
struct RemindersScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings
    @Environment(JournalModel.self) private var journal
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase
    @State private var editing: Editing?
    @State private var permission: NotifyPermission?

    init(editing: Editing? = nil) { _editing = State(initialValue: editing) }

    enum Editing: Equatable { case pace, window, bedtime, moodPrompts, weighIn }

    var body: some View {
        Group {
            if let editing { page(editing) } else { list }
        }
        .changes(on: editing)
        .task(id: phase) { permission = await notifier.permission() }
    }

    private var allOff: Bool { settings.allRemindersOff }

    private var list: some View {
        Page("Settings", back: { navigator.back() }) {
            Text("Reminders").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                SwitchRow("Turn off all reminders", on: Binding(get: { allOff }, set: { turnOffAll($0) }))
                if permission == .denied && !allOff {
                    LinkRow("Notifications are off for Penchant", value: "iPhone Settings") { openSystemSettings() }
                }
            }
            .padding(.top, Space.xxl)
            VStack(spacing: 0) {
                LinkRow("Check-ins on this iPhone", value: paceWords) { editing = .pace }
                if settings.checkInPace != .off {
                    LinkRow("Check-in window", value: windowWords) { editing = .window }
                }
                SwitchRow(
                    "\u{201C}Still there?\u{201D} after an urge",
                    value: settings.isOn(.stillThereReminders) ? "15 minutes later" : "Off",
                    on: Binding(get: { settings.isOn(.stillThereReminders) }, set: { settings.set(.stillThereReminders, .on($0)) }))
                LinkRow("Weigh-in", value: weighInWords) { editing = .weighIn }
                LinkRow("Ask how you feel after a log", value: moodWords) { editing = .moodPrompts }
                LinkRow("Bedtime", value: clock(settings.number(.bedtime))) { editing = .bedtime }
            }
            .padding(.top, Space.xl)
        }
    }

    // MARK: Words

    private var paceWords: String {
        switch settings.checkInPace {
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
        return "\(Self.weekdays[day - 1])s, 08:00"
    }

    /// `weighInDay` 1 is Monday; 0 is none.
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    private func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60 % 24, minutes % 60) }

    // MARK: Pages

    @ViewBuilder private func page(_ editing: Editing) -> some View {
        switch editing {
        case .pace: pacePage
        case .window: WindowPage(settings: settings, close: { self.editing = nil })
        case .bedtime:
            TimePage(title: "Bedtime", minutes: settings.number(.bedtime), close: { self.editing = nil }) {
                settings.set(.bedtime, .number($0))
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
                    return (words, settings.moodPrompts == pace, { settings.set(.moodPrompts, .name(pace.rawValue)) })
                })
        case .weighIn:
            choices(
                "Weigh-in reminder",
                [("Off", settings.number(.weighInDay) == 0, { settings.set(.weighInDay, .number(0)) })]
                    + Self.weekdays.enumerated().map { i, day in
                        ("\(day)s, 08:00", settings.number(.weighInDay) == i + 1, { settings.set(.weighInDay, .number(i + 1)) })
                    })
        }
    }

    /// Off and once a day; a higher pace shows only once a pattern has asked for it and the person agreed.
    private var pacePage: some View {
        let current = settings.checkInPace
        let offered = [CheckInPace.off, .once] + (current == .twice || current == .three ? [current] : [])
        return choices(
            "Check-ins on this iPhone",
            lead: "A few quick questions at random times. They let Penchant compare how you feel when you use a habit "
                + "with how you feel the rest of the day.",
            offered.map { pace in
                let words =
                    switch pace {
                    case .off: "Off"
                    case .once: "Once a day"
                    case .twice: "Twice a day"
                    case .three: "3 times a day"
                    }
                return (words, current == pace, { setPace(pace) })
            })
    }

    private func choices(
        _ title: String, lead: String? = nil, _ rows: [(String, Bool, () -> Void)]
    ) -> some View {
        FlowPage(title, lead: lead, back: { editing = nil }) {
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

    private func setPace(_ pace: CheckInPace) {
        let wasOff = settings.checkInPace == .off
        settings.set(.checkInPace, .name(pace.rawValue))
        // Permission is asked at the first yes, never at launch.
        if wasOff && pace != .off && permission == .notAsked {
            Task {
                _ = await notifier.ask()
                permission = await notifier.permission()
                await CheckInSchedule(journal: journal, settings: settings, notifier: notifier).refresh()
            }
        }
    }

    private var beforeKey: String { "reminders.before.\(journal.uid)" }

    /// On: everything off, the earlier choices kept on this phone. Off: exactly those choices back.
    private func turnOffAll(_ on: Bool) {
        if on {
            let change = settings.turnOffAllReminders()
            let kept = Dictionary(uniqueKeysWithValues: change.previous.map { ($0.key.rawValue, $0.value) })
            if let data = try? JSONEncoder().encode(kept) { UserDefaults.standard.set(data, forKey: beforeKey) }
            Task {
                await notifier.cancelAll(of: .checkIn)
                await notifier.cancelAll(of: .stillThere)
            }
        } else {
            let kept =
                UserDefaults.standard.data(forKey: beforeKey)
                .flatMap { try? JSONDecoder().decode([String: SettingValue].self, from: $0) } ?? [:]
            var previous: [SettingKey: SettingValue] = [:]
            for key in SettingKey.allCases where key.isReminder {
                previous[key] = kept[key.rawValue].flatMap { $0 == key.off ? nil : $0 } ?? key.initial
            }
            settings.restore(SettingChange(changes: [:], previous: previous))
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
    let settings: SettingsModel
    let close: () -> Void
    @State private var start: Int
    @State private var end: Int

    init(settings: SettingsModel, close: @escaping () -> Void) {
        self.settings = settings
        self.close = close
        _start = State(initialValue: settings.number(.checkInWindowStart))
        _end = State(initialValue: settings.number(.checkInWindowEnd))
    }

    private var long: Bool { end - start >= CheckInSchedule.shortestWindow }

    var body: some View {
        FlowPage(
            "Check-in window", back: close,
            primary: FlowAction("Save", enabled: long) {
                settings.set(.checkInWindowStart, .number(start))
                settings.set(.checkInWindowEnd, .number(end))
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
