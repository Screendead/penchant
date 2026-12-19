import Foundation
import Store

extension ActionArea {
    /// `session.start`, `.pause`, `.resume`, `.next`, `.setDone`, `.end`, `.decide`, `.feedback`, `.morningCheck`, `.fixSet`, `.deleteLog`: `trainingSessions` documents.
    static var sessions: ActionArea { ActionArea() }
}
