import Foundation
import Store

/// Full: the person's own data as this phone holds it open, each document as `{id, data}` in the stored shape
/// (`DiagDocument`), so `tools/debug-bundle/` parses it with the frozen app's own parsers. Entries and the
/// born-sealed collections are the loaded window. Plain JSON: a Full bundle is for its owner's own Mac.
enum FullSections {
    static let prefix = "full."

    @MainActor static let all: [DiagSection] = [
        DiagSection(id: prefix + "vices", collect: habits),
        DiagSection(id: prefix + "activities", collect: entries),
        DiagSection(id: prefix + "dayNotes", collect: dayNotes),
    ] + StoreCollection.allCases.filter(\.bornSealed).map { collection in
        DiagSection(id: prefix + collection.rawValue) { records($0, collection) }
    } + [
        DiagSection(id: prefix + "settings", collect: { try StateSections.settings($0, full: true) })
    ]

    static func plain(ownerID: String, createdAt: Timestamp) -> JSONObject {
        JSONObject(["ownerID": .string(ownerID), "createdAt": DiagDocument.timestamp(createdAt)])
    }

    static func joined(_ base: JSONObject, _ content: JSONObject) -> JSONObject {
        var o = base
        for (k, v) in content { o[k] = DiagDocument.value(v) }
        return o
    }

    @MainActor static func habits(_ c: DiagContext) throws -> JSONValue {
        guard let journal = c.journal else { return .null }
        return .array(
            journal.habits.map { h in
                var base = plain(ownerID: h.ownerID, createdAt: h.createdAt)
                if h.archived { base["archived"] = .bool(true) }
                return DiagDocument.json(id: h.id, data: h.locked ? base : joined(base, h.content))
            })
    }

    @MainActor static func entries(_ c: DiagContext) throws -> JSONValue {
        guard let journal = c.journal else { return .null }
        return .array(
            journal.entries.map { e in
                var base = JSONObject(["viceID": .string(e.viceID), "quantity": .int(e.quantity)])
                if let amount = e.amount { base["amount"] = .double(amount) }
                for (k, v) in plain(ownerID: e.ownerID, createdAt: e.createdAt) { base[k] = v }
                return DiagDocument.json(id: e.id, data: e.locked ? base : joined(base, e.content.content))
            })
    }

    @MainActor static func dayNotes(_ c: DiagContext) throws -> JSONValue {
        guard let journal = c.journal else { return .null }
        return .array(
            journal.dayNotes.map { n in
                var base = plain(ownerID: n.ownerID, createdAt: n.createdAt)
                base["day"] = .string(n.day)
                return DiagDocument.json(id: n.id, data: n.locked ? base : joined(base, n.content))
            })
    }

    /// A born-sealed collection's documents with their envelopes opened.
    @MainActor static func records(_ c: DiagContext, _ collection: StoreCollection) -> JSONValue {
        guard let journal = c.journal else { return .null }
        return .array(
            (journal.records[collection] ?? []).map {
                DiagDocument.json(id: $0.id, data: DiagDocument.data($0.document, opened: $0.opened))
            })
    }
}
