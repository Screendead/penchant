import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

// Owner 4. `talk.general`: the coach itself, and looser questions about the app from the cached guide. Also the
// two recoveries from a misroute.

@MainActor struct GeneralCoach: AbilityHandling {
    /// The journal's loaded window is eight weeks and a day; a longer range would read days it does not hold.
    static let lookUpDays = 56
    static let partDays = 28
    /// The server's block check allows twelve.
    static let maxBlocks = 12

    // No `needs`: this is also the handler for a routed message, and an app question needs no area.

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        guard attach.contains("habits") else { return [:] }
        return ["habits": Self.habitTotals(days: Self.partDays, journal: context.journal)]
    }

    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        guard call.tool == "look_up", call.input["part"]?.string == "habits" else {
            return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
        }
        guard areas.contains(.habits) else { return ToolResult(id: call.id, tool: call.tool, refused: "area") }
        let asked = Int(call.input["range"]?["days"]?.number ?? Double(Self.partDays))
        let part = Self.habitTotals(days: min(max(asked, 1), Self.lookUpDays), journal: context.journal)
        return ToolResult(id: call.id, tool: call.tool, output: part.value, areas: [.habits])
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        let ran = await Self.runPatternActions(outcome.reply?.actions ?? [], journal: context.journal)
        return Self.blocks(
            outcome.reply, messageID: ask.messageID ?? "", journal: context.journal, settings: context.settings, ran: ran)
    }

    /// A talk turn's round 0 parts for the pattern abilities: the habits with their ids, which `call_it` and
    /// `mark_date` name, and `PatternParts`.
    static func talkParts(journal: JournalModel) async -> [String: AttachedPart] {
        var out = await PatternParts.all(journal)
        if !journal.habits.isEmpty { out["habits"] = habitTotals(days: partDays, journal: journal) }
        return out
    }

    /// Each habit's daily totals, oldest day first; habits by their card number. A day is an evening's day, as on
    /// Trends, so a figure the coach works out from these agrees with the chart.
    static func habitTotals(days: Int, journal: JournalModel) -> AttachedPart {
        let model = journal.days
        let first = journal.today.adding(days: -(days - 1))
        var totals: [String: [Double]] = [:]
        for entry in journal.entries {
            let offset = first.days(to: model.day(of: HabitUse(entry: entry), counting: .evening))
            guard offset >= 0, offset < days else { continue }
            totals[entry.viceID, default: Array(repeating: 0, count: days)][offset] += journal.amount(of: entry)
        }
        let habits = journal.habits.enumerated().map { index, habit -> WireValue in
            .object([
                "n": .number(Double(index + 1)),
                "id": .string(habit.id),
                "totals": .array((totals[habit.id] ?? Array(repeating: 0, count: days)).map { .number($0) }),
            ])
        }
        let value = WireValue.object(["from": .string(first.text), "days": .number(Double(days)), "habits": .array(habits)])
        return AttachedPart(.habits, value, count: "\(days) days of habit totals")
    }

    // MARK: The reply as blocks

    /// Never empty: a reply with nothing drawable becomes the failure card, so an `ok` turn never lands blank.
    /// `ran`: what became of the pattern actions, already run; the rest of the reply's actions are decided here.
    static func blocks(
        _ reply: Reply?, messageID: String, journal: JournalModel, settings: SettingsModel, ran: PatternRun = PatternRun()
    ) -> [CoachBlock] {
        guard let reply else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        var out: [CoachBlock] = []
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prose.isEmpty { out.append(CoachBlock(.text(prose))) }
        for wire in reply.blocks {
            if let block = block(wire, journal: journal) { out.append(block) }
        }
        out += ran.receipts
        out += actions(reply.actions.filter { !patternTools.contains($0.tool) || !ran.handled }, settings: settings)
        guard !out.isEmpty else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        return Array(out.prefix(maxBlocks))
    }

    /// One wire block as this ability draws it; anything else, or anything malformed, as its `alt`.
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

    /// The pattern actions a talk reply may propose (`patterns1`).
    static let patternTools: Set<String> = [MarkerAdd.id.rawValue, MarkerRemove.id.rawValue, CallItGuess.id.rawValue]

    struct PatternRun: Equatable {
        /// A receipt for each action run or refused, and a confirm card for each that waits for a tap.
        var receipts: [CoachBlock] = []
        /// False before the run, so a reply drawn without one refuses them as any unknown action.
        var handled = false
    }

    /// Each pattern action through the catalogue, as Look back and the week card run it: one that applies at once
    /// lands with Undo on its receipt, one whose policy is confirm becomes a confirm card that runs it on the tap,
    /// and a refusal says why.
    static func runPatternActions(_ actions: [ProposedAction], journal: JournalModel) async -> PatternRun {
        var run = PatternRun(handled: true)
        var applied = false
        for action in actions where patternTools.contains(action.tool) {
            let (block, landed) = await runOne(action, journal: journal)
            run.receipts.append(block)
            applied = applied || landed
        }
        if applied { await journal.patterns?.loadRecords() }
        return run
    }

    private static func runOne(_ action: ProposedAction, journal: JournalModel) async -> (CoachBlock, applied: Bool) {
        func refused(_ words: String) -> (CoachBlock, applied: Bool) {
            (CoachBlock(.receipt(words: words, undo: nil, refused: true)), false)
        }
        guard let data = try? JSONEncoder().encode(action.input),
            let receipt = try? await journal.runner.run(tool: action.tool, input: data, ctx: journal.context(via: .coach))
        else { return refused("That wasn't saved. Try it again.") }
        switch receipt.outcome {
        case .applied:
            journal.refreshWhole(receipt.refs)
            return (CoachBlock(.receipt(words: receipt.words, undo: receipt.undo?.id, refused: false)), true)
        case .refused: return refused(receipt.words)
        case .needsConfirm:
            guard let proposal = await proposal(action, journal: journal) else { return refused("That change wasn't made.") }
            return (CoachBlock(.confirm(.action(proposal))), false)
        }
    }

    /// The card for a catalogue action that passed its checks and waits for a tap; nil for one with no card words.
    static func proposal(_ action: ProposedAction, journal: JournalModel) async -> ActionProposal? {
        switch action.tool {
        case MarkerRemove.id.rawValue:
            guard let id = action.input["markerId"]?.string,
                let marker = try? await journal.runner.journal.record(.dateMarkers, id: id)?.dateMarker
            else { return nil }
            let day = marker.dayKey.map { ", " + journal.dayWords($0) } ?? ""
            return ActionProposal(action: action, line: "Remove \(marker.name)\(day)?", button: "Remove")
        default:
            return nil
        }
    }

    /// Settings changes wait on a confirm card, whose tap is the write. Any other proposed action is not run until
    /// the shared action check exists, and says so, so prose never stands in for a change.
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
        let line = SettingKey.allCases.compactMap { key in
            moving[key].map { SettingWords.line(key, from: settings[key], to: $0) }
        }.joined(separator: "\n")
        if let proposal = SettingProposal(changes: moving, line: line) {
            out.append(CoachBlock(.confirm(.settings(proposal))))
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
        case (.name, .string(let name)?):
            let allowed: [String]
            switch key {
            case .units: allowed = [MassUnits.kilograms.rawValue, MassUnits.pounds.rawValue]
            case .theme: allowed = Theme.all.map(\.id)
            case .checkInPace: allowed = CheckInPace.allCases.map(\.rawValue)
            case .moodPrompts: allowed = MoodPromptPace.allCases.map(\.rawValue)
            default: allowed = []
            }
            return allowed.contains(name) ? .name(name) : nil
        default: return nil
        }
    }
}

// MARK: Clarify

/// "Did you mean": each option sends the message again as that ability, uncharged. Once Claude has answered the
/// message the options go quiet.
struct ClarifyCard: View {
    let question: String
    let options: [Ability]
    let messageID: String
    @Environment(ConversationModel.self) private var conversation

    /// The abilities this build runs from a message.
    static let offered: [Ability] = [.log, .ask, .talk, .notes, .tags]

    var body: some View {
        let settled = conversation.answeredByClaude(messageID) || conversation.working != nil
        CoachCard {
            Text(question.isEmpty ? "Did you mean:" : question).type(TypeScale.rowTitle)
            AdaptiveRow(spacing: Space.l) {
                ForEach(Self.choices(options), id: \.self) { ability in
                    Pill(Self.label(ability), filled: false) {
                        Task { await conversation.askClaude(messageID, ability: ability, trigger: .retry) }
                    }
                }
            }
            .disabled(settled)
            .opacity(settled ? 0.4 : 1)
        }
    }

    /// The router's options this build can run, in its order; log and ask when it sent none.
    static func choices(_ options: [Ability]) -> [Ability] {
        var seen = Set<Ability>()
        let kept = options.filter { offered.contains($0) && seen.insert($0).inserted }
        return kept.isEmpty ? [.log, .ask] : kept
    }

    static func label(_ ability: Ability) -> String {
        switch ability {
        case .log: "Log it"
        case .ask, .look: "Ask about it"
        case .notes: "Tag the note"
        case .tags: "Tidy my tags"
        default: "Talk about it"
        }
    }
}

// MARK: Recovery

/// Under a reply: "Ask Claude instead" on a phone reply, "Not what I meant" on Claude's. Only under the latest
/// reply to a message, and never while a turn is running.
struct ReplyRecovery: View {
    let message: CoachMessage
    @Environment(ConversationModel.self) private var conversation
    @Environment(\.recoveryOpen) private var openAtStart
    @State private var choosing = false

    /// The readings "Not what I meant" offers, less the one that answered.
    static let readings: [Ability] = [.log, .ask, .talk]

    var body: some View {
        switch offer {
        case .askClaude(let asked)?:
            QuietButton("Ask Claude instead") { Task { await conversation.askClaude(asked) } }
        case .notWhatIMeant(let asked, let answered)?:
            if choosing || openAtStart {
                AdaptiveRow(spacing: Space.l) {
                    ForEach(Self.readings.filter { $0 != answered }, id: \.self) { ability in
                        Pill(ClarifyCard.label(ability), filled: false) {
                            choosing = false
                            Task { await conversation.askClaude(asked, ability: ability, trigger: .notWhatIMeant) }
                        }
                    }
                }
            } else {
                QuietButton("Not what I meant") { choosing = true }
            }
        case nil:
            EmptyView()
        }
    }

    private enum Offer {
        case askClaude(String)
        case notWhatIMeant(String, answered: Ability)
    }

    private var offer: Offer? {
        guard conversation.coach != nil, conversation.working == nil, !conversation.answering else { return nil }
        let thread = conversation.messages
        guard let at = thread.firstIndex(where: { $0.id == message.id }), at > 0 else { return nil }
        // A phone reply does not record the message it answers; it always follows it.
        let asked = message.answers ?? (thread[at - 1].from == .person ? thread[at - 1].id : nil)
        guard let asked, let person = thread.first(where: { $0.id == asked }), person.waitingSince == nil else {
            return nil
        }
        guard !thread[(at + 1)...].contains(where: { $0.answers == asked }) else { return nil }
        switch message.answeredBy {
        case .phone:
            let card = message.blocks.contains {
                switch $0.kind {
                case .consent, .gate, .clarify: true
                default: false
                }
            }
            return card ? nil : .askClaude(asked)
        case .claude(let ability):
            let answered = ability.flatMap { Self.readings.contains($0) ? $0 : nil } ?? .talk
            return .notWhatIMeant(asked, answered: answered)
        }
    }
}

extension ConversationModel {
    /// Whether Claude has replied to the person's message.
    func answeredByClaude(_ messageID: String) -> Bool {
        messages.contains { message in
            guard message.answers == messageID, case .claude = message.answeredBy else { return false }
            return true
        }
    }
}

extension EnvironmentValues {
    /// Renders only: "Not what I meant" drawn with its readings showing.
    @Entry var recoveryOpen = false
}
