import Foundation

/// The ids one document's content holds of others, renamed as `RestoreID` renames those documents
/// (`_Renames` and `restoredStateBytes` in `lib/backup/restore.dart` on master). A habit or entry the backup does not
/// hold is renamed all the same and stays a name of nothing.
struct RestoreRenames {
    let sourceUid: String
    let destinationUid: String

    func id(_ collection: String, _ old: String) -> String {
        RestoreID.of(collection: collection, docID: old, sourceUid: sourceUid, destinationUid: destinationUid)
    }

    static func isTap(_ meal: JSONValue?) -> Bool { meal?.object?["via"]?.string == "tap" }

    /// A mood log names the entry it was made from, and habits among its about tags.
    func mood(_ content: JSONObject) -> JSONObject {
        var out = content
        if let entry = out["activity"]?.string { out["activity"] = .string(id("activities", entry)) }
        if let about = out["about"]?.array {
            out["about"] = .array(
                about.map { tag in
                    guard let s = tag.string, s.hasPrefix("habit:") else { return tag }
                    return .string("habit:" + id("vices", String(s.dropFirst("habit:".count))))
                })
        }
        return out
    }

    /// A day mark names the habits it covers, or holds "all".
    func dayState(_ content: JSONObject) -> JSONObject {
        var out = content
        if let clean = out["clean"]?.array {
            out["clean"] = .array(clean.map { $0.string.map { .string(id("vices", $0)) } ?? $0 })
        }
        return out
    }

    /// A marked date may name one habit.
    func dateMarker(_ content: JSONObject) -> JSONObject {
        var out = content
        if let habit = out["habit"]?.string { out["habit"] = .string(id("vices", habit)) }
        return out
    }

    /// A week's calls name a habit in each guess.
    func weekCalls(_ content: JSONObject) -> JSONObject {
        var json = JSONValue.object(content)
        eachIn(&json, "guesses") { field(&$0, "habit", "vices") }
        return json.object ?? content
    }

    /// Bytes that are not a JSON map pass on unchanged.
    func mealBytes(_ bytes: Data) -> Data {
        guard var json = try? JSON.decode(bytes), json.object != nil else { return bytes }
        meal(&json)
        return JSON.encode(json)
    }

    /// The coach state with each verdict's and commendation's `messageId` and every habit, entry and meal it names
    /// renamed, and `rev` 1. The album goes, with the undos that name it: a backup holds no photos.
    func stateBytes(_ bytes: Data) -> Data {
        guard var json = (try? JSON.decode(bytes))?.object else { return bytes }
        for records in ["verdicts", "commendations"] {
            guard let list = json[records]?.array else { continue }
            json[records] = .array(
                list.map { record in
                    guard var r = record.object, let messageId = r["messageId"]?.string else { return record }
                    r["messageId"] = .string(id("coachMessages", messageId))
                    return .object(r)
                })
        }
        json["album"] = nil
        if let undos = json["undos"]?.array {
            json["undos"] = .array(undos.filter { $0.object?["changes"]?.object?["album"] == nil })
        }
        var value = JSONValue.object(json)
        state(&value)
        guard var out = value.object else { return bytes }
        if out["rev"] != nil { out["rev"] = .int(1) }
        return JSON.encode(out)
    }

    // MARK: In place, as the Dart walks its maps.

    private func field(_ json: inout JSONValue, _ name: String, _ collection: String) {
        guard case .object(var o) = json, let old = o[name]?.string else { return }
        o[name] = .string(id(collection, old))
        json = .object(o)
    }

    private func eachIn(_ json: inout JSONValue, _ name: String, _ body: (inout JSONValue) -> Void) {
        guard case .object(var o) = json, var list = o[name]?.array else { return }
        for i in list.indices { body(&list[i]) }
        o[name] = .array(list)
        json = .object(o)
    }

    private func member(_ json: inout JSONValue, _ name: String, _ body: (inout JSONValue) -> Void) {
        guard case .object(var o) = json, var value = o[name] else { return }
        body(&value)
        o[name] = value
        json = .object(o)
    }

    private func meal(_ json: inout JSONValue) {
        eachIn(&json, "items") { item in
            eachIn(&item, "counts") { count in
                field(&count, "habit", "vices")
                field(&count, "entry", "activities")
            }
        }
    }

    private func food(_ json: inout JSONValue) {
        member(&json, "counts") { counts in eachIn(&counts, "habits") { field(&$0, "habit", "vices") } }
    }

    private func undo(_ json: inout JSONValue) {
        guard json.object != nil else { return }
        member(&json, "changes") { changes in
            guard changes.object?["foods"] != nil else { return }
            member(&changes, "foods") { foods in
                eachIn(&foods, "add") { food(&$0) }
                eachIn(&foods, "drop") { dropped in member(&dropped, "v") { food(&$0) } }
            }
        }
        member(&json, "took") { took in
            guard let list = took.array else { return }
            took = .array(list.map { $0.string.map { .string(id("activities", $0)) } ?? $0 })
        }
        member(&json, "logged") { logged in if logged.object != nil { change(&logged) } }
        member(&json, "meal") { of in
            guard let o = of.object else { return }
            field(&of, "doc", Self.isTap(o["was"]) ? "activities" : "meals")
            member(&of, "was") { meal(&$0) }
            change(&of)
        }
    }

    /// An event's entries before and after, and the taps' meals it changed.
    private func change(_ of: inout JSONValue) {
        eachIn(&of, "entries") { entry in
            guard entry.object != nil else { return }
            for side in ["was", "now"] {
                member(&entry, side) { e in
                    field(&e, "id", "activities")
                    field(&e, "habit", "vices")
                }
            }
        }
        eachIn(&of, "taps") { tap in
            field(&tap, "doc", "activities")
            member(&tap, "was") { meal(&$0) }
        }
    }

    private func state(_ json: inout JSONValue) {
        eachIn(&json, "foods") { food(&$0) }
        member(&json, "usuals") { usuals in
            guard let o = usuals.object else { return }
            usuals = .object(JSONObject(entries: o.map { (id("vices", $0.key), $0.value) }))
        }
        member(&json, "unshared") { unshared in
            guard let list = unshared.array else { return }
            unshared = .array(list.map { $0.string.map { .string(id("vices", $0)) } ?? $0 })
        }
        eachIn(&json, "undos") { undo(&$0) }
    }
}
