import Foundation
import Store

extension ActionArea {
    /// The photos sent to the coach, and their album in its state.
    static var photos: ActionArea {
        ActionArea(
            actions: [PhotoAdd.self, PhotoList.self, PhotoNote.self, PhotoDelete.self],
            what: [
                (PhotoAdd.id, "A photo for your coach"), (PhotoList.id, "A photo in your coach's album"),
                (PhotoNote.id, "What a photo shows"), (PhotoDelete.id, "Deleting a photo"),
            ])
    }
}

enum PhotoRules {
    static let doc = Schema.string(minUTF16: 1, maxUTF16: 128, pattern: "^[A-Za-z0-9_-]+$")
    static let most = 6

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That photo can't be kept."
        case .long: "That's too long to save."
        case .amount: "That number is out of range."
        case .gone: "That photo isn't there any more."
        case .locked: "A newer version of Penchant wrote what your coach keeps. Update Penchant to change it."
        default: nil
        }
    }

    /// The album's row for an album id or a document's.
    static func find(_ photo: String, _ s: CoachState) -> CoachState.AlbumPhoto? {
        s.album.first { $0.id == photo } ?? s.photo(doc: photo)
    }
}

/// `photo.add`: a message's new photos, sealed, each under the id the message names it by. Quiet: no receipt, no Undo.
public enum PhotoAdd: Action {
    public struct Photo: Codable, Sendable, Equatable {
        public var doc: String
        /// Base64.
        public var jpeg: String
        public init(doc: String, jpeg: Data) {
            self.doc = doc
            self.jpeg = jpeg.base64EncodedString()
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var photos: [Photo]
        public init(photos: [Photo]) { self.photos = photos }
    }

    public static let id = ActionID("photo.add")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("coach")]
    public static let schema = Schema.object(
        properties: [
            ("photos", .array(items: .object(properties: [("doc", PhotoRules.doc), ("jpeg", .string(minUTF16: 4))], required: ["doc", "jpeg"]),
                maxItems: PhotoRules.most)),
        ], required: ["photos"])
    public static let codes: [RefusalCode] = [.shape, .long]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        i.photos.isEmpty || i.photos.contains { Data(base64Encoded: $0.jpeg) == nil } ? [.shape] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let writes = try i.photos.map {
            try Writes.createPhoto(id: $0.doc, ownerID: ctx.person, jpeg: Data(base64Encoded: $0.jpeg) ?? Data(), createdAt: ctx.now, sealer: sealer)
        }
        return Change(writes: writes, refs: i.photos.map { RecordRef(.coachPhotos, $0.doc) }, undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "" }
    public static func words(_ code: RefusalCode) -> String? { PhotoRules.words(code) }
}

/// `photo.list`: a message's photos put in the coach's album, once the message naming them is kept. One already listed
/// stays, so asking again lists nothing twice.
public enum PhotoList: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var docs: [String]
        public var at: Date
        public init(docs: [String], at: Date) {
            self.docs = docs
            self.at = at
        }
    }

    public static let id = ActionID("photo.list")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("coach")]
    public static let schema = Schema.object(
        properties: [("docs", .array(items: PhotoRules.doc, maxItems: PhotoRules.most)), ("at", RecordRules.at)], required: ["docs", "at"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { _ in }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let state = try await PlanRules.state(in: journal)
        if i.docs.contains(where: { state.photo(doc: $0) == nil }) {
            _ = try await PlanRules.rewrite(id, in: journal, ctx: ctx, sealer: sealer) { s in
                for doc in i.docs { s.addPhoto(doc: doc, atMs: PlanRules.ms(i.at)) }
            }
        }
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "" }
    public static func words(_ code: RefusalCode) -> String? { PhotoRules.words(code) }
}

/// `photo.note`: what a photo shows, in the coach's words, for its page and for the coach to know it by later. Quiet: the
/// photo's own page shows it.
public enum PhotoNote: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// `f<n>`.
        public var photo: String
        /// A `CoachState.PhotoKind`.
        public var kind: String
        public var note: String
        public init(photo: String, kind: String, note: String) {
            self.photo = photo
            self.kind = kind
            self.note = note
        }
    }

    public static let id = ActionID("photo.note")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.coach]
    public static let schema = Schema.object(
        properties: [
            ("photo", .string(pattern: "^f[0-9]{1,6}$", refusal: .gone)),
            ("kind", .string(values: CoachState.PhotoKind.allCases.map(\.rawValue))),
            ("note", .string(minUTF16: 1, maxUTF16: CoachState.maxPhotoNote, refusal: .long)),
        ], required: ["photo", "kind", "note"])
    public static let codes: [RefusalCode] = [.shape, .long, .gone, .locked]

    static func change(_ i: Input, _ s: inout CoachState) throws(PlanRefusal) {
        let note = CoachBook.tidy(i.note)
        guard !note.isEmpty, !note.contains(where: \.isNewline), let kind = CoachState.PhotoKind(rawValue: i.kind) else { throw PlanRefusal(code: .shape) }
        guard let at = s.album.firstIndex(where: { $0.id == i.photo }) else { throw PlanRefusal(code: .gone) }
        s.album[at].kind = kind
        s.album[at].note = note
    }

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.dryRun(in: journal) { s throws(PlanRefusal) in try change(i, &s) }
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        _ = try await PlanRules.rewrite(id, in: journal, ctx: ctx, sealer: sealer) { s throws(PlanRefusal) in try change(i, &s) }
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { CoachBook.tidy(i.note) }
    public static func words(_ code: RefusalCode) -> String? { PhotoRules.words(code) }
}

/// `photo.delete`: a photo, its place in the album and what the coach noted on it. It cannot be taken back, so it always
/// asks.
public enum PhotoDelete: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// `f<n>`, or its document's id for one the album no longer lists.
        public var photo: String
        public init(photo: String) { self.photo = photo }
    }

    public static let id = ActionID("photo.delete")
    public static let policy = ApplyPolicy.confirm(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("coach.photos"), .coach]
    public static let schema = Schema.object(properties: [("photo", PhotoRules.doc)], required: ["photo"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let copy = try await journal.coachState() else { return i.photo.wholeMatch(of: /f[0-9]{1,6}/) == nil ? [] : [.gone] }
        guard PhotoRules.find(i.photo, copy.state) != nil else { return i.photo.wholeMatch(of: /f[0-9]{1,6}/) == nil ? [] : [.gone] }
        return copy.state.writable ? [] : [.locked]
    }

    /// The album first: a row left behind would offer the coach a photo that is gone.
    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let row = PhotoRules.find(i.photo, try await PlanRules.state(in: journal))
        let doc = row?.doc ?? i.photo
        var refs = [RecordRef(.coachPhotos, doc)]
        if row != nil {
            _ = try await PlanRules.rewrite(id, in: journal, ctx: ctx, sealer: sealer) { s in s.removePhoto(doc: doc) }
            refs.append(RecordRef(.coachState, ctx.person))
        }
        return Change(writes: [Writes.delete(.coachPhotos, id: doc)], refs: refs, undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Photo deleted" }
    public static func words(_ code: RefusalCode) -> String? { PhotoRules.words(code) }
}
