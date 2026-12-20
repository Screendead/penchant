import CoachPhone
import Foundation

/// `talk` on the phone. The server's router picks the variant (general, food or train) and the phone is not told
/// which, so each part, tool call and reply goes to whichever variant's handler knows it: the food and training
/// handlers first, the general coach for the rest.
struct TalkCoach: AbilityHandling {
    private var food: FoodCoach { FoodCoach() }
    private var training: TrainingCoach { TrainingCoach() }
    private var general: GeneralCoach { GeneralCoach() }

    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { general.needs(ask, context: context) }

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        var out = await general.parts(ask, attach: attach, context: context)
        if ask.trigger != .planDay {
            for (name, part) in await GeneralCoach.talkParts(journal: context.journal) { out[name] = part }
        }
        for (name, part) in await training.parts(ask, attach: attach, context: context) { out[name] = part }
        for (name, part) in await food.parts(ask, attach: attach, context: context) { out[name] = part }
        return out
    }

    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        for handler in [food, training] as [any AbilityHandling] {
            let result = await handler.tool(call, areas: areas, context: context)
            if result.refused != "unknown_tool" { return result }
        }
        return await general.tool(call, areas: areas, context: context)
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        let tools = outcome.reply?.actions.map(\.tool) ?? []
        if tools.contains(where: FoodCoach.applies) || outcome.reply?.blocks.contains(where: { $0.type == "mealDays" }) == true {
            return await food.blocks(outcome, ask: ask, context: context)
        }
        if tools.contains(where: TrainingCoach.applies) {
            return await training.blocks(outcome, ask: ask, context: context)
        }
        return await general.blocks(outcome, ask: ask, context: context)
    }
}
