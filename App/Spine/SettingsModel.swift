import Actions
import Foundation
import Kit
import Observation
import SwiftUI

/// Every non-security setting: the registry Settings rows, `setting.set` by talk and the app guide share. Each key
/// names the page its row is on.
enum SettingKey: String, CaseIterable, Sendable {
    case units, theme, appearance, reduceMotion, bedtime
    case checkInPace, checkInWindowStart, checkInWindowEnd
    case moodPrompts, stillThereReminders, weighInDay, weighInTime
    /// A notification at a session's time, and "How do you feel today?" the morning after one.
    case sessionReminders, morningChecks
    case crashReports
    /// "What's still in you" on Today: the band on the dial and the line under it.
    case stillInYouOnToday

    var route: Route {
        switch self {
        case .units: .settingsYou
        case .theme, .appearance, .reduceMotion: .settingsAppearance
        case .bedtime, .checkInPace, .checkInWindowStart, .checkInWindowEnd, .moodPrompts, .stillThereReminders,
            .weighInDay, .weighInTime, .sessionReminders, .morningChecks:
            .settingsReminders
        case .crashReports: .settingsPrivacy
        case .stillInYouOnToday: .settingsTracking
        }
    }

    /// Whether "Allow reminders" turns it off.
    var isReminder: Bool {
        switch self {
        case .checkInPace, .moodPrompts, .stillThereReminders, .weighInDay, .sessionReminders, .morningChecks: true
        default: false
        }
    }

    /// What a new account has. Minutes are local clock minutes.
    var initial: SettingValue {
        switch self {
        case .units: .name("kilograms")
        case .theme: .name("paper")
        case .appearance: .name(Appearance.system.rawValue)
        case .reduceMotion: .name(MotionChoice.system.rawValue)
        case .bedtime: .number(23 * 60)
        // Never on unasked: turning Mood on offers them.
        case .checkInPace: .name(CheckInPace.off.rawValue)
        case .checkInWindowStart: .number(9 * 60)
        case .checkInWindowEnd: .number(21 * 60)
        case .moodPrompts: .name(MoodPromptPace.oneInThree.rawValue)
        // Off until the person turns it on after an urge, when notifications are first asked for on its account.
        case .stillThereReminders: .on(false)
        case .sessionReminders, .morningChecks: .on(true)
        case .weighInDay: .number(1)
        case .weighInTime: .number(8 * 60)
        case .crashReports: .on(true)
        case .stillInYouOnToday: .on(false)
        }
    }

    /// The value "Allow reminders", switched off, sets; nil for a key it leaves.
    var off: SettingValue? {
        switch self {
        case .checkInPace: .name(CheckInPace.off.rawValue)
        case .moodPrompts: .name(MoodPromptPace.never.rawValue)
        case .stillThereReminders, .sessionReminders, .morningChecks: .on(false)
        // 0: no weigh-in day.
        case .weighInDay: .number(0)
        default: nil
        }
    }
}

/// How the app treats motion: as the phone does, always reduced, or full whatever the phone says.
enum MotionChoice: String, CaseIterable, Sendable {
    case system, reduce, full
}

/// Light or dark, for a theme that has both.
enum Appearance: String, CaseIterable, Sendable {
    case system, light, dark

    var title: String {
        switch self {
        case .system: "Match system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

enum CheckInPace: String, CaseIterable, Sendable {
    case off, once, twice, three
    /// Once in every waking hour.
    case hourly
}
enum MoodPromptPace: String, CaseIterable, Sendable { case never, oneInThree, always }

enum SettingValue: Equatable, Sendable, Codable {
    case on(Bool)
    case number(Int)
    case name(String)
}

/// One settings change, for the Undo bar and the conversation's confirm card.
struct SettingChange: Equatable, Sendable {
    let changes: [SettingKey: SettingValue]
    let previous: [SettingKey: SettingValue]
}

/// The person's settings on this phone, per sign-in. They stay on the device until `accountState` has rules
/// (`data-sync-and-sealing.md` section 8); nothing here is journal content.
@MainActor @Observable final class SettingsModel {
    private(set) var values: [SettingKey: SettingValue] = [:]
    /// Counts changes, for views that reschedule on any of them.
    private(set) var revision = 0

    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let prefix: String
    @ObservationIgnored private var cleared: Date?

    /// `defaults` nil keeps everything in memory, for previews and renders.
    init(uid: String, defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        prefix = "setting.\(uid)."
        for key in SettingKey.allCases {
            guard let data = defaults?.data(forKey: prefix + key.rawValue),
                let value = try? JSONDecoder().decode(SettingValue.self, from: data)
            else { continue }
            values[key] = key == .reduceMotion ? Self.motion(value) : value
        }
    }

    /// Reduce motion was an on-or-off switch before it was three choices.
    private static func motion(_ value: SettingValue) -> SettingValue {
        guard case .on(let on) = value else { return value }
        return .name((on ? MotionChoice.reduce : .system).rawValue)
    }

    /// Keeps `kept` as this person's settings where they have not chosen here already.
    static func keep(_ kept: [SettingKey: SettingValue], for uid: String, in defaults: UserDefaults) {
        for (key, value) in kept { keep(value, "setting.\(uid).\(key.rawValue)", in: defaults) }
    }

    static func keep(appearance: String, for uid: String, in defaults: UserDefaults) {
        keep(.name(appearance), "setting.\(uid).appearance", in: defaults)
    }

    private static func keep(_ value: SettingValue, _ key: String, in defaults: UserDefaults) {
        guard defaults.data(forKey: key) == nil, let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    subscript(key: SettingKey) -> SettingValue { values[key] ?? key.initial }

    func isOn(_ key: SettingKey) -> Bool { if case .on(let on) = self[key] { on } else { false } }
    func number(_ key: SettingKey) -> Int { if case .number(let n) = self[key] { n } else { 0 } }
    func name(_ key: SettingKey) -> String { if case .name(let s) = self[key] { s } else { "" } }

    /// When the conversation was last cleared: nothing said before it is shown again.
    var threadClearedAt: Date? {
        get { cleared ?? (defaults?.object(forKey: prefix + "threadClearedAt") as? Date) }
        set {
            cleared = newValue
            defaults?.set(newValue, forKey: prefix + "threadClearedAt")
        }
    }

    var units: MassUnits { MassUnits(rawValue: name(.units)) ?? .kilograms }
    var theme: Theme { Theme.named(name(.theme)) }
    var motion: MotionChoice { MotionChoice(rawValue: name(.reduceMotion)) ?? .system }
    var appearance: Appearance { Appearance(rawValue: name(.appearance)) ?? .system }
    var checkInPace: CheckInPace { CheckInPace(rawValue: name(.checkInPace)) ?? .off }
    var moodPrompts: MoodPromptPace { MoodPromptPace(rawValue: name(.moodPrompts)) ?? .oneInThree }
    var allRemindersOff: Bool { SettingKey.allCases.allSatisfy { $0.off == nil || self[$0] == $0.off } }

    /// `setting.set`: returns the change so the caller can offer Undo with `restore`.
    @discardableResult
    func set(_ key: SettingKey, _ value: SettingValue) -> SettingChange { apply([key: value]) }

    /// Several keys in one change, with one Undo.
    @discardableResult
    func set(_ changes: [SettingKey: SettingValue]) -> SettingChange { apply(changes) }

    /// A change made away from a settings page, offered in the Undo bar as `words`. On the page the control is still there
    /// to turn back.
    @discardableResult
    func set(_ changes: [SettingKey: SettingValue], words: String, offerIn journal: JournalModel) -> SettingChange {
        let change = apply(changes)
        journal.offer(change, words: words) { [weak self] in self?.restore(change) }
        return change
    }

    /// `reminders.allOff`.
    @discardableResult
    func turnOffAllReminders() -> SettingChange {
        apply(Dictionary(uniqueKeysWithValues: SettingKey.allCases.compactMap { key in key.off.map { (key, $0) } }))
    }

    /// `reminders.restore`, and Undo for any change.
    func restore(_ change: SettingChange) { apply(change.previous) }

    private func apply(_ changes: [SettingKey: SettingValue]) -> SettingChange {
        let previous = Dictionary(uniqueKeysWithValues: changes.keys.map { ($0, self[$0]) })
        for (key, value) in changes {
            values[key] = value
            if let data = try? JSONEncoder().encode(value) { defaults?.set(data, forKey: prefix + key.rawValue) }
        }
        revision += 1
        return SettingChange(changes: changes, previous: previous)
    }
}
