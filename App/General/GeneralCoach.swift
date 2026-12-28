import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

/// A talk reply's blocks and settings, as the conversation draws them.
@MainActor enum GeneralCoach {
    // MARK: The reply as blocks

    /// One wire block as the conversation draws it; one this build cannot read, as its `alt`.
    static func block(_ wire: WireBlock, journal: JournalModel) -> CoachBlock? {
        let f = wire.fields
        let alt = wire.alt.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = alt.isEmpty ? nil : CoachBlock(.text(alt), id: wire.id)
        switch wire.type {
        case "text":
            guard let words = f["text"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !words.isEmpty
            else { return fallback }
            return CoachBlock(.text(words), id: wire.id)
        case "link":
            guard let target = target(f["target"], journal: journal) else { return fallback }
            let label = f["label"]?.string ?? alt
            guard !label.isEmpty else { return nil }
            return CoachBlock(.link(label: label, target: target, button: f["style"]?.string == "button"), id: wire.id)
        case "chart":
            return QuickQuestions.chartSpec(f["spec"], habits: journal.habits.map(\.id)).map { CoachBlock(.chart($0), id: wire.id) } ?? fallback
        case "stat":
            // Figure functions do not exist yet, so the sentence is the block's own `alt`.
            return alt.isEmpty ? nil : CoachBlock(.stat(alt), id: wire.id)
        case "replies":
            let options = (f["options"]?.array ?? []).compactMap { option -> String? in
                guard option["tool"] == nil else { return nil }
                let send = option["send"]?.string ?? option["label"]?.string
                return send.flatMap { $0.isEmpty ? nil : $0 }
            }
            guard !options.isEmpty else { return fallback }
            return CoachBlock(.replies(Array(options.prefix(2))), id: wire.id)
        case "meal":
            guard let id = f["meal"]?.string, journal.meals.contains(where: { $0.id == id }) else { return fallback }
            return CoachBlock(.meal(id: id), id: wire.id)
        case "aim": return CoachBlock(.aim, id: wire.id)
        case "mealDays": return nil
        case "planPreview":
            guard let day = f["weekStart"]?.string.flatMap({ DayKey(parsing: $0) }), journal.days.weekday(day) == 1,
                journal.trainingProfile != nil
            else { return fallback }
            return CoachBlock(.planPreview(weekStart: day), id: wire.id)
        case "sessionPreview":
            guard let ref = f["ref"]?.string, SessionRef.parse(.string(ref)) != nil else { return fallback }
            return CoachBlock(.sessionPreview(ref: ref), id: wire.id)
        case "progress": return CoachBlock(.progress, id: wire.id)
        default:
            return PatternBlock.block(wire) ?? fallback
        }
    }

    /// `{route, params}` or `{day}`; nil for a route this build has no page for.
    static func target(_ value: WireValue?, journal: JournalModel) -> BlockTarget? {
        guard let value else { return nil }
        if let day = value["day"]?.string {
            return DayKey(parsing: day).flatMap { $0 <= journal.today ? .day($0) : nil }
        }
        guard let name = value["route"]?.string else { return nil }
        if name == "habit" {
            guard let n = value["params"]?["n"]?.number, n >= 1, Int(n) <= journal.habits.count else { return nil }
            return .route(.habit(id: journal.habits[Int(n) - 1].id))
        }
        return AppGuide.target(named: name, today: journal.today)
    }

    // MARK: Proposed actions

    /// Settings changes, made (`SettingChanges`).
    static func actions(_ actions: [ProposedAction], settings: SettingsModel) -> [CoachBlock] {
        var changes: [SettingKey: SettingValue] = [:]
        var refused = 0
        for action in actions {
            switch action.tool {
            case "setting.set":
                guard let key = action.input["key"]?.string.flatMap(SettingKey.init(rawValue:)),
                    let value = settingValue(action.input["value"], for: key)
                else {
                    refused += 1
                    continue
                }
                changes[key] = value
            case "reminders.allOff":
                for key in SettingKey.allCases { if let off = key.off { changes[key] = off } }
            default:
                refused += 1
            }
        }
        var out: [CoachBlock] = []
        let moving = changes.filter { settings[$0.key] != $0.value }
        if !moving.isEmpty {
            out += SettingChanges.make(moving, settings)
        } else if let key = SettingKey.allCases.first(where: { changes[$0] != nil }) {
            out.append(CoachBlock(.text("\(SettingWords.name(key)): already \(SettingWords.value(key, settings[key])).")))
        }
        if refused > 0 {
            let words = refused == 1 ? "That change wasn't made." : "Those changes weren't made."
            out.append(CoachBlock(.receipt(words: words, undo: nil, refused: true)))
        }
        return out
    }

    /// The value only if it is one the setting's page could set.
    static func settingValue(_ wire: WireValue?, for key: SettingKey) -> SettingValue? {
        switch (key.initial, wire) {
        case (.on, .bool(let on)?): return .on(on)
        case (.number, .number(let n)?):
            guard n == n.rounded() else { return nil }
            let value = Int(n)
            switch key {
            case .weighInDay: return (0...7).contains(value) ? .number(value) : nil
            default: return (0..<24 * 60).contains(value) ? .number(value) : nil
            }
        // The coach's tool knows it as on or off.
        case (.name, .bool(let on)?) where key == .reduceMotion:
            return .name((on ? MotionChoice.reduce : .system).rawValue)
        case (.name, .string(let name)?):
            let allowed: [String]
            switch key {
            case .units: allowed = [MassUnits.kilograms.rawValue, MassUnits.pounds.rawValue]
            case .theme: allowed = Theme.all.map(\.id)
            case .appearance: allowed = Appearance.allCases.map(\.rawValue)
            case .checkInPace: allowed = CheckInPace.allCases.map(\.rawValue)
            case .reduceMotion: allowed = MotionChoice.allCases.map(\.rawValue)
            case .moodPrompts: allowed = MoodPromptPace.allCases.map(\.rawValue)
            default: allowed = []
            }
            return allowed.contains(name) ? .name(name) : nil
        default: return nil
        }
    }
}

// MARK: Recovery

/// Under a reply: "Ask Claude instead" on a phone reply, "Not what I meant" where the journal's counts answered something that
/// was no count. Only under the latest reply to a message, and never while a turn is running.
struct ReplyRecovery: View {
    let message: CoachMessage
    @Environment(ConversationModel.self) private var conversation

    var body: some View {
        if let asked {
            switch message.answeredBy {
            case .phone: QuietButton("Ask Claude instead") { Task { await conversation.askClaude(asked) } }
            case .claude(.ask):
                QuietButton("Not what I meant") { Task { await conversation.askClaude(asked, ability: .talk, trigger: .notWhatIMeant) } }
            case .claude: EmptyView()
            }
        }
    }

    /// The person's message to answer again; nil where nothing would come of it.
    private var asked: String? {
        guard conversation.coach != nil, conversation.working == nil, !conversation.answering else { return nil }
        let thread = conversation.messages
        guard let at = thread.firstIndex(where: { $0.id == message.id }), at > 0 else { return nil }
        // A phone reply does not record the message it answers; it always follows it.
        let asked = message.answers ?? (thread[at - 1].from == .person ? thread[at - 1].id : nil)
        guard let asked, let person = thread.first(where: { $0.id == asked }), person.waitingSince == nil, person.photos.isEmpty,
            !thread[(at + 1)...].contains(where: { $0.answers == asked }),
            message.answeredBy != .phone || !message.blocks.contains(where: { if case .consent = $0.kind { true } else if case .gate = $0.kind { true } else { false } })
        else { return nil }
        return asked
    }
}
