import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

// M6's blocks in the thread (`coach-kit-and-actions.md` 5.2): a Patterns card or the deeper look's reading, a
// description, a saved letter and a week or year card. Each reads live: a letter deleted since, or a finding the
// engine withdrew, says so.

enum PatternBlock: Equatable, Sendable {
    /// A pattern in the kept report, by id.
    case finding(id: String)
    /// The deeper look's checked account: never a finding, and labelled so.
    case reading(headline: String, body: String)
    /// A plain average, split or count.
    case description(String)
    case letter(id: String)
    case week(DayKey)
    case year(Int)
    /// `ask` handed the question on: "This takes about 30 seconds" and Go.
    case lookOffer(question: String, messageID: String)

    static let readingLabel = "A reading, not a finding"

    var alt: String {
        switch self {
        case .finding: "A pattern."
        case .reading(let headline, _): "\(Self.readingLabel): \(headline)"
        case .description(let words): "\(Description.label): \(words)"
        case .letter: "A letter."
        case .week(let monday): "The week of \(monday.text)."
        case .year(let year): "Your \(String(year))."
        case .lookOffer: "This takes about 30 seconds."
        }
    }

    // MARK: The wire

    /// A server block of one of `CoachCaps.patternBlocks`; nil for any other type, or a malformed one.
    static func block(_ wire: WireBlock) -> CoachBlock? {
        let f = wire.fields
        let kind: PatternBlock? =
            switch wire.type {
            case "finding": f["findingId"]?.string.map { .finding(id: $0) }
            case "description": (f["text"]?.string ?? Self.stripped(wire.alt)).flatMap { $0.isEmpty ? nil : .description($0) }
            case "letter": f["letterId"]?.string.map { .letter(id: $0) }
            case "moment": moment(f)
            default: nil
            }
        if let kind { return CoachBlock(.pattern(kind), id: wire.id) }
        if wire.type == "moment", f["kind"]?.string == "medal", let id = f["ref"]?.string, Medals.known(id) {
            return CoachBlock(.medal(id: id, detail: nil), id: wire.id)
        }
        return nil
    }

    /// `ref`, not `id`: on the flat wire `id` is the block's own.
    private static func moment(_ f: WireValue) -> PatternBlock? {
        moment(kind: f["kind"]?.string, ref: f["ref"]?.string)
    }

    private static func moment(kind: String?, ref: String?) -> PatternBlock? {
        switch kind {
        case "week card": ref.flatMap(DayKey.init(parsing:)).map { .week($0) }
        case "year card": ref.flatMap { Int($0) }.map { .year($0) }
        default: nil
        }
    }

    /// The description's sentence without the label the server puts first in its `alt`.
    private static func stripped(_ alt: String) -> String? {
        let words = alt.hasPrefix(Description.label) ? String(alt.dropFirst(Description.label.count)) : alt
        return words.trimmingCharacters(in: CharacterSet(charactersIn: ":. ").union(.whitespaces))
    }

    // MARK: The stored thread

    var stored: (type: String, fields: JSONObject) {
        switch self {
        case .finding(let id): ("finding", JSONObject(["findingId": .string(id)]))
        case .reading(let headline, let body): ("finding", JSONObject(["headline": .string(headline), "body": .string(body)]))
        case .description(let words): ("description", JSONObject(["text": .string(words)]))
        case .letter(let id): ("letter", JSONObject(["letterId": .string(id)]))
        case .week(let monday): ("moment", JSONObject(["kind": .string("week card"), "ref": .string(monday.text)]))
        case .year(let year): ("moment", JSONObject(["kind": .string("year card"), "ref": .string(String(year))]))
        case .lookOffer(let question, let messageID):
            ("lookOffer", JSONObject(["question": .string(question), "messageId": .string(messageID)]))
        }
    }

    /// `blockID`: a moment stored before `ref` wrote its week or year as `id`, over the block's own.
    static func stored(type: String, _ f: JSONObject, blockID: String) -> PatternBlock? {
        switch type {
        case "finding":
            if let id = f["findingId"]?.string { return .finding(id: id) }
            return f["headline"]?.string.map { .reading(headline: $0, body: f["body"]?.string ?? "") }
        case "description": return f["text"]?.string.map { .description($0) }
        case "letter": return f["letterId"]?.string.map { .letter(id: $0) }
        case "lookOffer":
            return f["question"]?.string.flatMap { q in f["messageId"]?.string.map { .lookOffer(question: q, messageID: $0) } }
        case "moment": return moment(kind: f["kind"]?.string, ref: f["ref"]?.string ?? blockID)
        default: return nil
        }
    }
}

struct PatternBlockView: View {
    let block: PatternBlock
    let blockID: String
    @Environment(ConversationModel.self) private var conversation
    @Environment(SettingsModel.self) private var settings
    @Environment(Navigator.self) private var navigator
    @Environment(PatternsModel.self) private var patterns
    @Environment(JournalModel.self) private var journal

    var body: some View {
        switch block {
        case .finding(let id):
            CoachCard {
                if let pattern = patterns.report?.patterns.first(where: { $0.id == id }) {
                    PatternCard(pattern: pattern)
                    Pill("Why?", filled: false) { navigator.open(.patterns(habitID: pattern.habitIDs.first)) }
                } else {
                    Text("No longer holds").type(TypeScale.rowTitle, .muted)
                    Text("Patterns stopped showing it after new entries.").type(TypeScale.body, .muted)
                }
            }
        case .reading(let headline, let body):
            CoachCard {
                Chip(PatternBlock.readingLabel)
                Text(headline).type(TypeScale.rowTitle).fixedSize(horizontal: false, vertical: true)
                if !body.isEmpty { Text(body).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true) }
            }
            .accessibilityElement(children: .combine)
        case .description(let words):
            CoachCard {
                Chip(Description.label)
                Text(words).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        case .letter(let id):
            CoachCard {
                if let letter = patterns.letters.first(where: { $0.id == id }) {
                    Text(LetterWords.title(letter, journal: journal)).type(TypeScale.rowTitle)
                    if let first = letter.sections.first {
                        Text(first.body).type(TypeScale.body, .muted).lineLimit(3)
                    }
                    Pill("Read", filled: true) { navigator.open(.letter(id: id)) }
                } else {
                    Text("Letter deleted").type(TypeScale.rowTitle, .muted)
                }
            }
        case .week(let monday):
            CoachCard {
                Text(WeekWords.span(monday, journal: journal)).type(TypeScale.rowTitle)
                Pill("Open", filled: true) { navigator.start(.week(monday)) }
            }
        case .year(let year):
            CoachCard {
                Text("Your \(String(year))").type(TypeScale.rowTitle)
                Pill("Open", filled: true) { navigator.open(.year(year)) }
            }
        case .lookOffer(let question, let messageID):
            CoachCard {
                if let turn = LookRuns.shared.running[blockID] {
                    LongWorking(turn: turn)
                    QuietButton("Stop") { turn.stop() }.accessibilityIdentifier("look.stop")
                } else {
                    Text("This takes about 30 seconds").type(TypeScale.rowTitle)
                    Pill("Go", filled: true) {
                        let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
                        Task { await conversation.lookDeeper(question: question, messageID: messageID, offerID: blockID, context: context) }
                    }
                    .accessibilityIdentifier("look.go")
                }
            }
        }
    }
}
