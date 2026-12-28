import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// What a photo is of: something eaten or bought, or their body or kit.
enum PhotoFor: Sendable { case food, train }

/// What the words say about a photo: whether they are about one, and which of the coach's desks it is for.
@MainActor enum PhotoWords {
    static let named: Set<String> = ["photo", "photos", "picture", "pictures", "pic", "pics", "image", "images", "selfie", "snap", "label", "labels"]
    static let sent = #"\b(?:i|i've|i'd) (?:just )?(?:sent|showed|shown) (?:you|it|them)\b|\bsent you\b|\bshowed you\b"#

    /// They speak of a photo sent before, so the coach is given the album's list.
    static func about(_ text: String) -> Bool {
        let said = PhoneTier.plain(text)
        return !named.isDisjoint(with: PhoneTier.words(said)) || said.range(of: sent, options: .regularExpression) != nil
    }

    static let body =
        #"\b(?:how (?:do|did|am) i (?:look|looking|doing)|do i look|my (?:body|belly|stomach|waist|abs|chest|shoulders|back|arms|legs|posture|shape|physique|progress)|progress|physique|before and after|(?:photo|picture|pic) of me|last (?:month|week|time)(?:'?s)?|since (?:last|the last))\b"#
    static let kit: Set<String> = ["kit", "equipment", "weights", "bench", "barbell", "rack", "bands", "band", "mat", "bike", "treadmill", "rower"]

    static let eaten = #"\b(?:had|ate|eaten|eating|drank|drinking|having|cooked|log|calories|kcal|protein|\d+ ?(?:g|ml|grams?))\b"#

    /// Training's, for their body and their kit; else food's, unless only training may be read. What the coach last said
    /// ("send me one from the front") counts for a photo with nothing plainer.
    static func domain(_ text: String, after last: String?, ticked: Set<CoachArea>) -> PhotoFor {
        desk(text) ?? last.flatMap(desk) ?? (ticked.contains(.food) || !ticked.contains(.training) ? .food : .train)
    }

    static let training: Set<String> = [
        "train", "training", "session", "sessions", "workout", "workouts", "exercise", "gym", "dumbbell", "dumbbells", "kettlebell", "kettlebells",
    ]
    static let food: Set<String> = [
        "meal", "meals", "dinner", "lunch", "breakfast", "protein", "recipe", "cook", "fridge", "freezer", "kitchen", "shopping", "shop", "groceries",
    ]

    /// What plain words about a photo say it is of.
    static func desk(_ text: String) -> PhotoFor? {
        let said = PhoneTier.plain(text), words = Set(PhoneTier.words(said))
        if said.range(of: body, options: .regularExpression) != nil || !words.isDisjoint(with: kit) { return .train }
        if words.contains("label") || words.contains("labels") || said.range(of: eaten, options: .regularExpression) != nil { return .food }
        let trains = !words.isDisjoint(with: training), eats = !words.isDisjoint(with: food)
        return trains == eats ? nil : trains ? .train : .food
    }
}

/// The photos on the wire: a message's own, the album as words, and the old ones the coach asks to see.
@MainActor enum PhotoParts {
    static let mostListed = 60, mostSeen = 4

    static func day(_ at: Date, _ journal: JournalModel) -> WireValue { .string(journal.days.day(containing: at).text) }

    static func row(_ id: String, _ day: WireValue, _ jpeg: Data) -> WireValue {
        .object(["id": .string(id), "day": day, "data": .string(jpeg.base64EncodedString())])
    }

    /// The state as written, which the listener may not show yet.
    static func album(_ journal: JournalModel) async -> [CoachState.AlbumPhoto] {
        (try? await journal.runner.journal.coachState())?.state.album ?? journal.coachState.album
    }

    /// The areas a photo is under: Training, and Food too for a label or a meal, as a note about food is.
    static func areas(_ kind: CoachState.PhotoKind?) -> Set<CoachArea> { kind == .label || kind == .meal ? [.training, .food] : [.training] }

    static func listed(_ journal: JournalModel) async -> AttachedPart? {
        let album = await album(journal).suffix(mostListed)
        guard !album.isEmpty else { return nil }
        let rows = album.map { p in
            var o: [String: WireValue] = ["id": .string(p.id), "day": day(p.at, journal)]
            if let kind = p.kind { o["kind"] = .string(kind.rawValue) }
            if let note = p.note { o["note"] = .string(note) }
            return WireValue.object(o)
        }
        return AttachedPart(
            .training, .array(rows), count: TalkParts.counted(rows.count, "photo's note", "photos' notes"),
            rows: .init(areas: album.map { areas($0.kind) }, one: "photo's note", many: "photos' notes"))
    }

    /// A message's own photos, for one desk. Nil when none is left to send.
    static func new(_ photos: [(doc: String, jpeg: Data)], for domain: PhotoFor, _ journal: JournalModel) async -> (name: String, part: AttachedPart)? {
        let album = await album(journal)
        var spare = 999_999
        let rows = photos.map { photo -> WireValue in
            guard let listed = album.first(where: { $0.doc == photo.doc }) else {
                // The album could not be written: the coach still sees it, and what it notes is dropped.
                defer { spare -= 1 }
                return row("f\(spare)", day(journal.clock(), journal), photo.jpeg)
            }
            return row(listed.id, day(listed.at, journal), photo.jpeg)
        }
        guard !rows.isEmpty else { return nil }
        let count = TalkParts.counted(rows.count, "photo", "photos")
        return domain == .train
            ? ("trainPhotos", AttachedPart(.training, .array(rows), count: count)) : ("foodPhotos", AttachedPart(.food, .array(rows), count: count))
    }

    /// `see_photos {photos: [f1]}`: each photo as it may be sent, and those that are gone. One that will not open or load
    /// is in neither.
    static func see(_ call: ToolCall, areas ticked: Set<CoachArea>, journal: JournalModel) async -> ToolResult {
        let wanted = (call.input["photos"]?.array ?? []).compactMap(\.string).prefix(mostSeen)
        let album = await album(journal)
        var shown: [WireValue] = [], gone: [WireValue] = [], held: Set<CoachArea> = []
        for id in wanted {
            guard let photo = album.first(where: { $0.id == id }) else {
                gone.append(.string(id))
                continue
            }
            let areas = areas(photo.kind)
            guard areas.isSubset(of: ticked) else { continue }
            switch await journal.photos.read(photo.doc) {
            case .jpeg(let bytes):
                guard let jpeg = await CoachPhoto.sendable(bytes) else { continue }
                shown.append(row(id, day(photo.at, journal), jpeg))
                held.formUnion(areas)
            case .gone: gone.append(.string(id))
            case .locked, .unreached: continue
            }
        }
        if shown.isEmpty, gone.isEmpty, !ticked.contains(.training) { return ToolResult(id: call.id, tool: call.tool, refused: "area") }
        return ToolResult(
            id: call.id, tool: call.tool, output: .object(["photos": .array(shown), "gone": .array(gone)]), areas: CoachArea.allCases.filter(held.contains))
    }

    /// "[Photos: f3, f4]": how a message of the conversation says it had photos.
    static func line(_ docs: [String], _ journal: JournalModel) -> String {
        guard !docs.isEmpty else { return "" }
        let ids = docs.compactMap { journal.coachState.photo(doc: $0)?.id }
        let lost = docs.count - ids.count
        return "[Photos: \((ids + (lost > 0 ? ["\(lost) no longer kept"] : [])).joined(separator: ", "))]"
    }
}

extension ConversationModel {
    /// Photos picked or taken for the next message, in order; what is no picture says so.
    func attach(_ loads: [@Sendable () async -> Data?]) {
        attaching = true
        let before = attachTask
        attachTask = Task {
            await before?.value
            var missed = false
            for load in loads {
                guard let data = await load(), let photo = await CoachPhoto.made(from: data) else {
                    missed = true
                    continue
                }
                if attached.count < CoachPhoto.most { attached.append(photo) }
            }
            attaching = false
            if missed { journal.say("That photo couldn't be read.") }
        }
    }

    func detach(_ id: String) { attached.removeAll { $0.id == id } }

    /// Keeps the photos, sealed, before a message names them. False when they could not be kept: they stay in the composer.
    func keepPhotos(_ photos: [CoachPhoto]) async -> Bool {
        let input = PhotoAdd.Input(photos: photos.map { .init(doc: $0.id, jpeg: $0.jpeg) })
        guard let receipt = try? await journal.runner.run(PhotoAdd.self, input, ctx: journal.context(via: .coach)), receipt.outcome == .applied else {
            journal.say("That wasn't saved. Try it again.")
            return false
        }
        for photo in photos { journal.photos.keep(photo.id, photo.jpeg) }
        return true
    }

    /// Lists a message's photos in the album; those listed already stay as they are.
    func listPhotos(_ docs: [String]) async {
        guard !docs.isEmpty else { return }
        _ = try? await journal.runner.run(PhotoList.self, .init(docs: docs, at: journal.clock()), ctx: journal.context(via: .coach))
    }
}
