import CoachPhone
import Foundation

/// `talk` on the phone, whichever of its coaches answers: the parts it carries, the reads it answers and what its reply
/// becomes. The words, and the coach the router named, choose what goes beyond the glance.
struct TalkCoach: AbilityHandling {
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        let journal = context.journal
        // One day of the meal plan is asked for by the phone itself, and reads food only.
        guard ask.trigger != .planDay else { return await TalkParts.parts(TalkParts.food + ["intake", "remembered"], journal: journal) }
        var names = Set(["habits", "foodToday", "trainingNow", "checkIns", "remembered", "coachBook"]).union(attach)
        if Self.speaksOfOne(ask.text) { names.formUnion(TalkParts.records) }
        if ask.domain == .food || FoodCoach.aboutFood(ask.text, journal: journal) { names.formUnion(TalkParts.food + ["intake"]) }
        if ask.domain == .train || TrainingCoach.aboutTraining(ask.text) { names.formUnion(["plan", "logs", "intake", "outsideTraining"]) }
        if journal.live?() != nil { names.formUnion(["plan", "logs"]) }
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

    /// The words change something, or speak of one thing already logged: the turn carries the recent records' ids.
    static func speaksOfOne(_ text: String) -> Bool {
        let said = PhoneTier.plain(text)
        return PhoneTier.asksForAChange(said) || PhoneTier.words(said).contains(where: one.contains)
    }
}
