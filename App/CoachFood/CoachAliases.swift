import Actions
import CoachPhone
import Foundation

/// The names the coach reads for the people at the table: `you`, `partner`, and `c1` to `c4` for children, oldest
/// first. Member uids and child document ids never go to the coach (food-and-household.md, what the coach sees), so
/// every part that names a person goes through `alias`, and every proposal through `realIDs` before it runs.
struct CoachAliases: Equatable {
    static let you = "you"
    static let partner = "partner"

    let uid: String
    let partnerID: String?
    /// Child document ids in the coach's order; `c1` is the first.
    let children: [String]

    init(uid: String, partnerID: String?, children: [String]) {
        self.uid = uid
        self.partnerID = partnerID
        self.children = children
    }

    @MainActor init(_ journal: JournalModel) {
        self.init(
            uid: journal.uid, partnerID: journal.partnerID,
            children: journal.children.prefix(FoodParts.maxChildren).map(\.id))
    }

    /// What the coach calls `id`, a member or a child; nil for anyone else.
    func alias(_ id: String) -> String? {
        if id == uid { return Self.you }
        if let partnerID, id == partnerID { return Self.partner }
        return children.firstIndex(of: id).map { "c\($0 + 1)" }
    }

    func member(_ alias: String) -> String? {
        switch alias {
        case Self.you: uid
        case Self.partner: partnerID
        default: nil
        }
    }

    func child(_ alias: String) -> String? {
        guard alias.hasPrefix("c"), let n = Int(alias.dropFirst()), n >= 1, n <= children.count,
            "c\(n)" == alias
        else { return nil }
        return children[n - 1]
    }

    /// The proposal with the real ids in place of the coach's names; nil when it names someone no alias stands for,
    /// a real id included.
    func realIDs(_ action: ProposedAction) -> ProposedAction? {
        guard case .object(var fields) = action.input else { return action }
        switch action.tool {
        case MealPlanSetCook.id.rawValue:
            guard let cooks = fields["cooks"]?.array else { return action }
            var ids: [WireValue] = []
            for cook in cooks {
                guard let id = cook.string.flatMap(member) else { return nil }
                ids.append(.string(id))
            }
            fields["cooks"] = .array(ids)
        case ChildDraft.id.rawValue, ChildOffMeals.id.rawValue, ChildRemove.id.rawValue:
            switch fields["childId"] {
            case nil, .null?: return action
            case .string(let alias)?:
                guard let id = child(alias) else { return nil }
                fields["childId"] = .string(id)
            default: return nil
            }
        default:
            return action
        }
        return ProposedAction(tool: action.tool, input: .object(fields))
    }
}
