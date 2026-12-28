import Foundation
import Kit

/// A setting changed by saying it: a whole request in one of these shapes is made. Anything beside the
/// request leaves it to Claude.
extension PhoneTier {
    static func settings(_ said: String, _ settings: SettingsModel) -> [CoachBlock]? {
        guard let (keys, value) = settingAsked(said) else { return nil }
        var changes: [SettingKey: SettingValue] = [:]
        for key in keys { if let v = value ?? key.off, settings[key] != v { changes[key] = v } }
        if !changes.isEmpty { return SettingChanges.make(changes, settings) }
        guard keys.count == 1 else { return [CoachBlock(.text("Reminders: already off."))] }
        return [CoachBlock(.text("\(SettingWords.name(keys[0])): already \(SettingWords.value(keys[0], settings[keys[0]])).")) ]
    }

    /// What each switch is called, whole.
    private static let switches: [(SettingKey, String)] = [
        (.checkInPace, "check-?\\s?ins?"), (.moodPrompts, "mood (?:prompts?|questions?)"),
        (.stillThereReminders, "still there\\??(?: reminders?| notifications?)?"),
        (.sessionReminders, "(?:session|training|workout) reminders?"),
        (.morningChecks, "(?:the )?morning[- ]after questions?|morning checks?"), (.crashReports, "crash reports?|crash reporting"),
    ]

    /// `value` nil: each key's own off.
    private static func settingAsked(_ said: String) -> (keys: [SettingKey], value: SettingValue?)? {
        func whole(_ shape: String) -> [String]? { PatternAsk.match(said, "^(?:please |can you |could you )*(?:\(shape))(?: please)?$") }
        let mine = "(?:all |of |the |my )*"
        func off(_ thing: String) -> Bool {
            whole("(?:turn|switch) off \(mine)(?:\(thing))|(?:turn|switch) \(mine)(?:\(thing)) off|(?:stop|disable|mute|no more) \(mine)(?:\(thing))|\(mine)(?:\(thing)) off") != nil
        }
        func on(_ thing: String) -> Bool {
            whole("(?:turn|switch) on \(mine)(?:\(thing))|(?:turn|switch) \(mine)(?:\(thing)) on|(?:start|enable) \(mine)(?:\(thing))|\(mine)(?:\(thing)) on") != nil
        }
        for (key, thing) in switches {
            if off(thing) { return ([key], key.off ?? .on(false)) }
            if on(thing) {
                switch key {
                case .checkInPace: return ([key], .name(CheckInPace.once.rawValue))
                case .moodPrompts: return ([key], .name(MoodPromptPace.oneInThree.rawValue))
                default: return ([key], .on(true))
                }
            }
        }
        if off("reminders|notifications") { return (SettingKey.allCases.filter { $0.isReminder && $0.off != nil }, nil) }
        if on("reduce motion|reduced motion") || off("animations?|the animations?") { return ([.reduceMotion], .name(MotionChoice.reduce.rawValue)) }
        if off("reduce motion|reduced motion") || on("animations?") { return ([.reduceMotion], .name(MotionChoice.full.rawValue)) }
        if let pace = whole("(?:set |change |make |do )?(?:my |the )?check-?\\s?ins?(?: with me)?(?: to)? (once|twice|three times|3 times)(?: (?:a|per|every) day| daily)?")
            ?? whole("check in with me (once|twice|three times|3 times)(?: (?:a|per|every) day| daily)?")
        {
            let value: CheckInPace = pace.contains("once") ? .once : pace.contains("twice") ? .twice : .three
            return ([.checkInPace], .name(value.rawValue))
        }
        if whole("(?:set |change |make |do )?(?:my |the )?check-?\\s?ins?(?: with me)?(?: to)? (?:every (?:waking )?hour|hourly)") != nil
            || whole("check in with me (?:every (?:waking )?hour|hourly)") != nil
        {
            return ([.checkInPace], .name(CheckInPace.hourly.rawValue))
        }
        if whole("(?:always |)ask (?:me )?(?:about )?my mood (?:every time|after every entry|on every entry)|mood prompts? (?:always|every time|on every entry)") != nil {
            return ([.moodPrompts], .name(MoodPromptPace.always.rawValue))
        }
        let units = "(?:use|switch to|change to|show (?:me )?|show weights? in|set (?:my |the )?units to|change (?:my |the )?units to|switch (?:my |the )?units to|weights? in)"
        if whole("\(units) (?:pounds|lbs?)") != nil { return ([.units], .name("pounds")) }
        if whole("\(units) (?:kilos?|kilograms?|kgs?)") != nil { return ([.units], .name("kilograms")) }
        if let mode = whole("(?:use|switch to|change to|turn on|go) (?:the )?(light|dark)(?: mode| theme)?") {
            return ([.appearance], .name((mode.contains("dark") ? Appearance.dark : .light).rawValue))
        }
        if let named = whole("(?:use|switch to|change to|change (?:my |the )?theme to|set (?:my |the )?theme to|go) (?:the )?([a-z]+)(?: theme| look)?|(?:the )?([a-z]+) theme")
            ?? whole("(\(Theme.all.map(\.id).joined(separator: "|")))(?: mode| look)?"),
            let theme = Theme.all.first(where: { named.contains($0.id) })
        {
            return ([.theme], .name(theme.id))
        }
        return nil
    }
}
