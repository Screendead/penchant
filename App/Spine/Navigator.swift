import Observation
import Store
import SwiftUI

/// A page pushed inside Today; the bar stays.
enum Route: Hashable {
    case habit(id: String)
    case settings
}

/// A task that takes the whole window.
enum FlowRoute: Hashable, Identifiable {
    /// "What are you logging?", for entries on `day`.
    case log(day: DayKey)
    /// The amount, the time and "What was going on?" for one habit on `day`.
    case logHabit(id: String, day: DayKey)
    /// The same pages on an existing entry, with Delete.
    case entryEdit(id: String)
    case habitNew
    case habitEdit(id: String)
    case habitLine(id: String)

    var id: Self { self }
}

/// Where the person is. Screens open pages and flows only through this.
@MainActor @Observable final class Navigator {
    var path: [Route] = []
    var flow: FlowRoute?

    func open(_ route: Route) { path.append(route) }

    /// Back from a pushed page.
    func back() { if !path.isEmpty { path.removeLast() } }

    func start(_ flow: FlowRoute) { self.flow = flow }

    /// Closes the flow in the window; what it wrote already shows in the Undo bar.
    func endFlow() { flow = nil }

    func home() {
        flow = nil
        path = []
    }
}
