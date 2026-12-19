import Foundation
import Store

extension ActionArea {
    /// The stored conversation writes `coachThread` through `Writes.createRecord(.coachThread, …)`; it has no coach tool.
    static var thread: ActionArea { ActionArea() }
}
