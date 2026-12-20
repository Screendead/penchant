import Foundation
import Store
import StoreFirebase

extension LiveAccount {
    /// Beside the journal's folders, not inside one: the wipe removes those and the mark must outlive them.
    var marks: FileEraseMarks { FileEraseMarks(url: files.appending(path: "erase-mark.json")) }

    func pendingErase() -> EraseMark? { marks.read() }

    func erase(_ source: (any JournalSource)?, uid: String, appleCode: String?) -> AsyncStream<EraseEvent> {
        AsyncStream { continuation in
            // No Firestore door yet: nothing is removed and no mark is written.
            continuation.yield(.stopped(.failed, removing: false))
            continuation.finish()
        }
    }

    func finishWipe() async {}
}
