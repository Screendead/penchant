import Foundation
import Store

extension LiveSource {
    /// Nil until the Firestore reader lands: the export rows stay hidden on a real phone.
    var exports: (any ExportSource)? { nil }
}
