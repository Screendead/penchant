import Foundation

// The pictures the person sends their coach (docs/fitness/coach-food-photos.md, "Photos"): `coachPhotos/{id}`, listed in
// `CoachState.album`.

public enum CoachPhotoFile {
    /// `maxPhotoBytes`: the rules' 512 KiB bucket less its length prefix, and the most the coach may be sent.
    public static let maxBytes = 520_000

    public static func isJPEG(_ bytes: Data) -> Bool { bytes.starts(with: [0xFF, 0xD8, 0xFF]) }
}

/// One photo's document, read.
public enum PhotoRead: Equatable, Sendable {
    case jpeg(Data)
    /// There is no such document: it was deleted, or a restore left it behind.
    case gone
    /// It is there and this phone's key does not open it.
    case locked

    public static func open(_ d: StoredDocument?, sealer: Sealer) -> PhotoRead {
        guard let d else { return .gone }
        guard let envelope = d["sealed"]?.bytes,
            let jpeg = try? sealer.openFile(envelope, context: SealContext.document(StoreCollection.coachPhotos.rawValue, d.id)),
            CoachPhotoFile.isJPEG(jpeg)
        else { return .locked }
        return .jpeg(jpeg)
    }
}

extension CoachState.AlbumPhoto {
    public var at: Date { Date(timeIntervalSince1970: Double(atMs) / 1000) }
}

extension CoachState {
    public static let maxPhotoNote = 120
    /// The most the album may take of the state's JSON: past it the oldest go, whatever their number.
    static let maxAlbumBytes = 40 * 1024

    public func photo(doc: String) -> AlbumPhoto? { album.first { $0.doc == doc } }

    /// Lists a photo under the next `f<n>`, which is never given twice; one already listed stays as it is.
    package mutating func addPhoto(doc: String, atMs: Int64) {
        guard photo(doc: doc) == nil else { return }
        album.append(AlbumPhoto(id: "f\(nextPhoto)", doc: doc, atMs: atMs, kind: nil, note: nil))
        nextPhoto += 1
        var room = Self.maxAlbumBytes, from = album.count
        while from > 0, album.count - from < Self.maxAlbum {
            room -= JSON.encode(album[from - 1].json).count + 1
            if room < 0 { break }
            from -= 1
        }
        album.removeFirst(from)
    }

    /// `withoutPhoto`: off the album, with any undo of the older app's that holds its note.
    package mutating func removePhoto(doc: String) {
        album.removeAll { $0.doc == doc }
        let named = JSON.encode(.string(doc))
        undos.removeAll { u in u.changes["album"].map { JSON.encode($0).range(of: named) != nil } ?? false }
    }
}
