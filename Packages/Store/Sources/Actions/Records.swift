import Foundation
import Store

/// What the born-sealed records' actions share.
enum RecordRules {
    static let id = Schema.string(minUTF16: 1, maxUTF16: 1500)
    static let at = Schema.string(format: "date-time")
    static let day = Schema.string(pattern: Schema.dayPattern)

    static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded(.down)) }

    /// The words every one of them uses for a code unless it has its own.
    static func words(_ code: RefusalCode, thing: String) -> String? {
        switch code {
        case .shape: "That \(thing) didn't come through whole. Try it again."
        case .future: "That time hasn't happened yet. Pick a time up to now."
        case .gone: "That \(thing) isn't there any more."
        case .locked: "That can't be opened on this phone yet, so it can't be changed here. Enter your recovery key first."
        case .long: "That \(thing) is too long to save. Shorten it."
        case .amount: "That \(thing)'s number can't be saved. Try another."
        case .unknownHabit: "There's no habit like that. Add it first."
        case .archived: "That habit is archived. Bring it back first."
        default: nil
        }
    }

    /// The record, or the refusal for one that is missing or will not open.
    static func existing(_ c: StoreCollection, _ id: String, in journal: Journal) async throws
        -> (SealedRecord?, [RefusalCode])
    {
        guard let r = try await journal.record(c, id: id) else { return (nil, [.gone]) }
        return r.locked ? (nil, [.locked]) : (r, [])
    }
}
