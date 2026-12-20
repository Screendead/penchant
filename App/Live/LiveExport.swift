import Foundation
import Store

extension LiveSource {
    /// Nil until the Firestore reader lands.
    var exports: (any ExportSource)? { nil }
}
