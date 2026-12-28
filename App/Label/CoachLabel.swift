import CoachPhone
import Foundation

/// One label photo, sent on the tap that took it, back as the figures the page shows: the model the conversation runs on
/// reads it, as the older app's coach did. Nothing else of the journal goes with it but the card every turn carries.
@MainActor enum CoachLabel {
    enum Failure: Error, Equatable { case gate(Gate), reason(Reason) }

    /// A reading takes two or three seconds; past this the page reads it on the phone.
    static let patience: Duration = .seconds(20)

    static func read(_ photo: CoachPhoto, coach: CoachCenter, context: PhoneTierContext) async -> Result<LabelFields, Failure> {
        let turn = Task { await ask(photo, coach: coach, context: context) }
        let limit = Task {
            try await Task.sleep(for: patience)
            turn.cancel()
        }
        defer { limit.cancel() }
        return await withTaskCancellationHandler { await turn.value } onCancel: { turn.cancel() }
    }

    private static func ask(_ photo: CoachPhoto, coach: CoachCenter, context: PhoneTierContext) async -> Result<LabelFields, Failure> {
        let gate = await coach.gate(needs: [.food])
        guard gate == .open, let consent = coach.consent.record else { return .failure(.gate(gate)) }
        let input = TurnInput(
            ability: .label, text: nil, card: coach.card(hint: nil, thread: [], context: context),
            parts: ["labelPhoto": AttachedPart(.food, .string(photo.jpeg.base64EncodedString()), count: "1 photo")])
        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent) { if case .finished(let done) = update { outcome = done } }
        guard let outcome else { return .failure(.reason(.stopped)) }
        coach.allowance.band = outcome.band
        coach.recordRead(outcome.read, at: context.journal.clock())
        guard outcome.reason == .ok, let read = outcome.reply?.actions.first(where: { $0.tool == "label.read" }) else {
            return .failure(.reason(outcome.reason == .ok ? .unclear : outcome.reason))
        }
        return .success(fields(read.input))
    }

    static func fields(_ read: WireValue) -> LabelFields {
        func table(_ key: String) -> [String: Double] {
            guard case .object(let o)? = read[key] else { return [:] }
            return o.compactMapValues(\.number)
        }
        var out = LabelFields(
            abv: read["abv"]?.number, volumeMl: read["volumeMl"]?.number, caffeineMg: read["caffeineMg"]?.number,
            nicotineMg: read["nicotineMg"]?.number, name: read["name"]?.string)
        out.per100 = table("per100")
        out.perServing = table("perServing")
        out.servingAmount = read["servingAmount"]?.number
        return out.holding(nil)
    }

    static func words(_ failure: Failure) -> String {
        switch failure {
        case .reason(.unclear): "The coach couldn't read it either."
        case .reason(let reason): WorkingWords.failure(reason)
        case .gate(.verify): WorkingWords.failure(.unverified)
        case .gate(.consent): WorkingWords.failure(.noConsent)
        case .gate(.area): "Your coach can't see Food. Turn it on in Settings, Privacy."
        case .gate(.offline): "No connection."
        case .gate(.spent): WorkingWords.failure(.enough)
        case .gate(.open): WorkingWords.failure(.other)
        }
    }
}
