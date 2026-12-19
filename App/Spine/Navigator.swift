import Observation
import Store
import SwiftUI

/// The bar's places. Training and Food show only for people who chose them (`JournalModel.chosen`). History joins
/// at M5.
enum Place: String, Hashable, Sendable {
    case coach, today, training, food

    var name: String {
        switch self {
        case .coach: "Coach"
        case .today: "Today"
        case .training: "Training"
        case .food: "Food"
        }
    }
}

/// A page pushed inside the place shown; the bar stays.
enum Route: Hashable {
    case habit(id: String)
    case settings
    case settingsReminders
    case settingsAppearance
    case settingsTracking
    case settingsYou
    case settingsPrivacy
    /// Settings › Privacy › What leaves the device.
    case settingsLeaves
    case settingsData
    case settingsAbout
    /// Settings › Privacy › Screen Time.
    case settingsScreenTime
    /// This week, next week and what the plan builds to.
    case trainingPlan
    case trainingProgress
    case trainingSettings
    /// "About you": what the person has told the coach, by section.
    case trainingAbout
    /// One logged session: its sets, its heart rate, Edit and Delete.
    case sessionLog(id: String)
    /// One day's meals, energy and protein against the aim.
    case foodDay(DayKey)
    /// Saved foods.
    case foods
    /// The protein aim and the guide's other items, with Why.
    case nutritionGoals
}

/// What a label read is for: where its values go when the flow ends.
enum LabelTarget: Hashable, Sendable {
    /// From the Log chooser's "Read a label": the person picks or makes the habit after the read.
    case log(day: DayKey)
    /// From the habit form's strength line; nil for a habit not saved yet. The form shows `LabelFlow` as one of
    /// its own pages and takes the values from its `done`.
    case habitStrength(habitID: String?)
    /// From the amount flow's More, for one entry of `habitID` on `day`.
    case amount(habitID: String, day: DayKey)
    /// From the meal flow's first page: the food read becomes an item of the meal being logged on `day`.
    case meal(day: DayKey)
    /// From Foods' "Add from a label": the read becomes a saved food.
    case food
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
    /// The Needs walk-through, from the top of today's list.
    case needs
    /// The wheel. `entryID`: the entry this mood was asked after.
    case mood(entryID: String?)
    case moodEdit(id: String)
    /// `habitID` nil: the flow asks which habit first.
    case urge(habitID: String?)
    case stillThere(urgeID: String)
    case checkIn(promptID: String)
    case dayNote(day: DayKey)
    case weight
    case workout
    case label(LabelTarget)
    /// Make a backup file and save it somewhere other than this phone.
    case backup
    case restore
    /// "Let your coach read your journal?" and its areas page.
    case consent
    /// Suggested merges of the person's own tags, one decision a page.
    case tagTidy
    /// What, how much, check and save, for a meal on `day`.
    case meal(day: DayKey)
    case mealEdit(id: String)
    /// A saved food by hand; nil makes a new one.
    case foodEdit(id: String?)
    /// The six answers the nutrition goals need, one a page.
    case foodAnswers
    /// What for, where and with what, when, where you are starting from.
    case trainingSetup
    case startWeek
    /// A session before it starts: its steps, "last time", Start. `ref` is a `SessionRef`'s text.
    case sessionPreview(ref: String)
    /// The running session. It only shows `SessionHost.run`; closing it ends nothing.
    case player
    case sessionFeedback(logID: String)
    case morningCheck(logID: String)
    /// The Family Controls ask, then the app and category picker.
    case screenTimeSetup
    /// A planned session's page and the short flows to move, skip, swap or change it. `ref` is a `SessionRef`'s text.
    case plannedSession(ref: String)
    /// A walk, a run or a stretch on a day.
    case addSession
    /// A week or block the coach proposed, with Use it.
    case planProposal(id: String)

    var id: Self { self }
}

/// Where the person is. Screens open places, pages and flows only through this.
@MainActor @Observable final class Navigator {
    var place: Place = .coach
    var path: [Route] = []
    var flow: FlowRoute?
    /// The last notification tap, with any Lock Screen answer, for the flow it opened to read.
    private(set) var lastTap: NotificationTap?

    /// The bar: shows a place with nothing pushed on it.
    func show(_ place: Place) {
        self.place = place
        path = []
    }

    func open(_ route: Route) { path.append(route) }

    /// Back from a pushed page.
    func back() { if !path.isEmpty { path.removeLast() } }

    func start(_ flow: FlowRoute) { self.flow = flow }

    /// Opens the flow a notification tap asks for; `lastTap` holds the tap.
    func start(_ flow: FlowRoute, from tap: NotificationTap) {
        lastTap = tap
        self.flow = flow
    }

    /// Closes the flow in the window; what it wrote already shows in the Undo bar.
    func endFlow() { flow = nil }

    func home() {
        flow = nil
        path = []
    }
}
