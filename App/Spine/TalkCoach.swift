import CoachPhone
import Foundation

/// `talk` on the phone: the parts it carries, the reads it answers and what its reply becomes.
struct TalkCoach: AbilityHandling {
    /// What the older app sent with every message, whatever its words; `CoachClient` drops each part whose area is not ticked.
    static let always: [String] = [
        "habits", "entries", "checkIns", "meals", "foods", "aim", "mealGuide", "kitchen", "household", "person", "trainingNow", "intake", "plan", "logs",
        "ledger", "standing", "sessionHearts", "outsideTraining", "remembered", "coachBook", "health", "body", "moodDays", "calendar",
    ]

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        let journal = context.journal
        // One day of the meal plan is asked for by the phone itself, and reads food only.
        guard ask.trigger != .planDay else {
            return await TalkParts.parts(TalkParts.food + ["mealGuide", "person", "intake", "remembered"], journal: journal)
        }
        var names = Set(Self.always).union(attach)
        if Self.speaksOfOne(ask.text) { names.formUnion(TalkParts.records) }
        if ask.photos > 0 || PhotoWords.about(ask.text) { names.insert("album") }
        let named = await TalkParts.parts(names, journal: journal)
        return named.merging(await PatternParts.all(journal)) { a, _ in a }
    }

    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        if call.tool == "see_photos" { return await PhotoParts.see(call, areas: areas, journal: context.journal) }
        return await TalkParts.lookUp(call, areas: areas, journal: context.journal)
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        await TalkReply.blocks(outcome.reply, heard: ask.text, messageID: ask.messageID ?? "", context: context)
    }

    static let one: Set<String> = ["last", "latest", "that", "those", "one", "urge", "craving"]

    /// The words change something, or speak of one thing already logged: the turn carries the urges and moods with their ids too.
    static func speaksOfOne(_ text: String) -> Bool {
        let said = PhoneTier.plain(text)
        return PhoneTier.asksForAChange(said) || PhoneTier.words(said).contains(where: one.contains)
    }
}
