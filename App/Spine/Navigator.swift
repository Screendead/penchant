import Engine
import Kit
import Observation
import Store
import SwiftUI

/// The bar's places, in its order. Training and Food show only for people who chose them (`JournalModel.chosen`).
enum Place: String, Hashable, Sendable, CaseIterable {
    case today, history, training, food

    var name: String {
        switch self {
        case .today: "Today"
        case .history: "History"
        case .training: "Training"
        case .food: "Food"
        }
    }
}

/// How the conversation opens over the place shown.
enum CoachEntry: Hashable, Sendable {
    /// The thread, the keyboard down: a reply's notification, a link.
    case reading
    /// The keyboard up: a tap on a place's coach row.
    case typing
    /// Listening at once: the coach row's microphone.
    case listening
    /// Asking for a photo of a plate, a label or the shelves.
    case photo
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
    /// Every exercise ever logged, and one's own page by its menu id.
    case lifts
    case lift(String)
    /// Every medal, earned and to earn, with grades and re-tests.
    case medals
    case trainingSettings
    /// "About you": what the person has told the coach, by section.
    case trainingAbout
    /// One logged session: its sets, its heart rate, Edit and Delete.
    case sessionLog(id: String)
    /// One day's meals, energy and protein against the aim.
    case foodDay(DayKey)
    /// Saved foods.
    case foods
    /// One saved food, by its name.
    case food(String)
    /// The meal guide with its reasons.
    case mealGuide
    /// The protein aim and the guide's other items, with Why.
    case nutritionGoals
    /// Food › Trends on one nutrient, by its id.
    case foodTrends(String)
    /// History › Compare: other habits, mood, weight and one Health measure on Trends' chart.
    case trendsCompare
    /// History › When it happens: the hour ring and the average week over Trends' range.
    case trendsWhen
    /// History › What set it off: tagged entries by area over Trends' range.
    case trendsTriggers
    /// One day opened from a chart, read-only, with "Open on Today". `habitID`: the habit whose chart was tapped.
    case historyDay(DayKey, habitID: String?)
    /// Every entry of one habit, newest first, paged.
    case habitEntries(id: String)
    /// Everything the person wrote, with History's search at its top.
    case journal
    case moodHistory
    /// "What's still in you": the 24 hours around now.
    case stillInYou
    /// Food › Kitchen: what is in the fridge, the freezer and the cupboard.
    case kitchen
    /// Food › Week: the meal plan, a day a row, with the week's shops as one line.
    case mealWeek
    /// One planned meal: its chips, figures, portions, ingredients and steps. Where a calendar block's link opens.
    case recipe(planID: String, mealID: String)
    /// Food › Shopping: what the plan needs less what the kitchen holds, and lines added by hand.
    case shopping
    /// Weigh-ins, Health's body mass and the trend.
    case weight
    /// "When you eat": the usual first and last meal over the last 28 days.
    case whenYouEat
    /// Food › Food settings: the answers, the supermarket, the dinner time, the household and children.
    case foodSettings
    /// The household: who is in it, what you share, Leave.
    case household
    /// Household › What you share: the four switches.
    case householdShare
    case children
    case child(id: String)
    /// Settings › You › App lock: the switch and what it does not cover.
    case settingsAppLock
    /// Settings › About › Licences.
    case settingsLicences
    /// Settings › About › Diagnostics: what happened recently, Send a debug bundle.
    case settingsDiagnostics
    /// History › Patterns: findings, what your journal shows, what changed and when. `habitID` keeps it to one habit.
    case patterns(habitID: String?)
    /// History › Look back: the year, letters, past weeks and marked dates.
    case lookBack
    /// The year's cards; nil is the year in season, else last year.
    case year(Int?)
    /// One saved letter.
    case letter(id: String)
    /// Every photo sent to the coach, newest first.
    case photos
    /// The photos of the person's body, two side by side.
    case bodyPhotos
}

/// What a label read is for: where its values go when the flow ends.
enum LabelTarget: Hashable, Sendable {
    /// From the Log chooser's "Read a label": the person picks or makes the habit after the read.
    case log(day: DayKey)
    /// From the habit's strength page; nil for a habit not saved yet. The page shows `LabelFlow` as one of its own
    /// and takes the values from its `done`.
    case habitStrength(habitID: String?)
    /// From the strength page of one entry of `habitID` on `day`.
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
    /// "What was going on?" for one entry: its note and tags.
    case entryNote(id: String)
    case habitNew
    case habitEdit(id: String)
    case habitLine(id: String)
    /// The Needs walk-through, from the top of today's list.
    case needs
    /// The recovery key page alone, from Settings › Your data.
    case recoveryKey
    /// The wheel. `entryID`: the entry this mood was asked after.
    case mood(entryID: String?)
    case moodEdit(id: String)
    /// `habitID` nil: the flow asks which habit first.
    case urge(habitID: String?)
    case stillThere(urgeID: String)
    /// An urge noted earlier, from the day that lists it.
    case urgeEdit(id: String)
    case checkIn(promptID: String)
    /// How they feel, after a check-in answered on its card, a widget or the Watch.
    case checkInMood(promptID: String)
    case dayNote(day: DayKey)
    case weight
    /// One weigh-in, to change or delete.
    case weighIn(id: String)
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
    /// What an entry already logged was, as food.
    case entryFood(id: String)
    /// The food of an entry: how much, another, what it counts as, or none.
    case entryFoodChange(id: String)
    /// What a saved food counts as, from its own page, or for the meal just logged.
    case foodCounts(food: String, mealID: String? = nil)
    /// Days missed out of the last 14, filled in one after another.
    case earlierDays
    /// A saved food by hand; nil makes a new one.
    case foodEdit(id: String?)
    /// The six answers the nutrition goals need, one a page.
    case foodAnswers
    /// The coach's own questions still open, one a page.
    case coachQuestions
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
    /// A day of the meal plan, or a child's details, the coach proposed, with Keep.
    case planDay(id: String)
    /// The one-page report: its habits and period, the preview, Share. `habitID` presets it from where it was opened.
    case report(habitID: String?)
    /// A kitchen item by hand; nil adds one.
    case kitchenItem(id: String?)
    /// What to have in one slot of the plan: dishes you've had, saved foods, or a name. `slot` is a `MealSlot`'s name.
    case planSlot(day: DayKey, slot: String)
    /// The dinners flow for the plan of the week starting `week`: who is eating, a dinner a page, the dinner time
    /// the first time, the week, Add to calendar.
    case dinners(week: DayKey)
    case dinnerTime
    /// "Log a shop": a total, typed or read from a receipt. `id` edits one.
    case shop(id: String?)
    /// The supermarket the shopping list's lines search.
    case supermarket
    /// What you share, then the code as a QR and as text.
    case householdStart
    /// A code for the phone of someone already in the household that can no longer open it.
    case householdPair
    /// Scan the code or type it.
    case householdJoin
    /// Copy the kitchen and plan to your own account first, or not; then leave.
    case householdLeave
    /// A child's page as a form, opened at `at`; nil adds one.
    case childEdit(id: String?, at: ChildEditFlow.Step = .name)
    /// Raising a child's milk-ladder step: the child, the step, what it newly allows, who advised it, Confirm.
    case ladderStep(childID: String)
    /// Export my data: progress in words, the share sheet, what it answered.
    case export
    /// Delete account: Export first, prove it is you, confirm. The erase itself is `AppModel.Phase.erasing`.
    case deleteAccount
    case changeEmail
    /// Send a debug bundle: State only, or Full behind its warning; then the share sheet.
    case debugBundle
    /// The weekly card for the week starting `week`: the week, training, last week's guess, this week's guess, done.
    /// Call it's Need opens it at `.guess`.
    case week(DayKey, at: WeekFlow.Step = .week)
    /// A day and a name; `habitID` when marked from a habit's page.
    case markDate(habitID: String?)
    /// The letter's confirm: the period, what would be sent, Send and write. Nil takes the season's usual period.
    case letterWrite(LetterSpan?)
    /// "Connect your calendar", then the system's sheet.
    case connectCalendar
    /// A photo sent to the coach, over the whole window; a swipe goes through `among`.
    case photo(doc: String, among: [String])

    var id: Self { self }
}

/// Where the person is. Screens open places, pages and flows only through this.
@MainActor @Observable final class Navigator {
    var place: Place = .today
    var path: [Route] = [] {
        didSet {
            if !path.isEmpty { coach = nil }
        }
    }
    var flow: FlowRoute?
    /// The conversation, open over the place shown; nil while it is closed. A flow covers it and returns to it.
    private(set) var coach: CoachEntry?
    /// What Trends, History's root, is showing; nil until something chooses, when it shows the first habit.
    var trends: TrendsSelection?
    /// The Need the walk-through opens on; nil opens it on its first.
    @ObservationIgnored var needWanted: NeedID?
    /// The last notification tap, with any Lock Screen answer, for the flow it opened to read.
    private(set) var lastTap: NotificationTap?

    /// The bar: shows a place with nothing pushed on it.
    func show(_ place: Place) {
        let change = {
            self.coach = nil
            self.place = place
            self.path = []
        }
        if place != self.place { move(.placeSwitched, change) } else if !path.isEmpty, coach == nil { move(.pagePopped, change) } else { change() }
    }

    func open(_ route: Route) { move(.pagePushed) { self.path.append(route) } }

    /// Pictures what is being left, for a theme that does away with it in its own way; true once it has.
    @ObservationIgnored var leaving: ((SkinTransition) -> Bool)?

    /// The change at once under the picture, or with the system's own movement where there is none.
    private func move(_ transition: SkinTransition, _ change: @escaping () -> Void) {
        guard flow == nil, leaving?(transition) == true else { return change() }
        var plain = Transaction()
        plain.disablesAnimations = true
        withTransaction(plain, change)
    }

    /// Opens the conversation over wherever the person is.
    func openCoach(_ entry: CoachEntry = .reading) {
        coach = entry
    }

    func closeCoach() {
        coach = nil
    }

    /// History at Trends on `selection`: a habit page's chart, a coach chart's tap, a strip line.
    func showTrends(_ selection: TrendsSelection) {
        trends = selection
        flow = nil
        show(.history)
    }

    /// Back from a pushed page.
    func back() { if !path.isEmpty { move(.pagePopped) { self.path.removeLast() } } }

    /// What a settings page says on its way back: Settings, or the place whose own row opened it.
    var settingsBack: String { path.count > 1 ? "Settings" : place.name }

    func start(_ flow: FlowRoute) { self.flow = flow }

    /// Opens the flow a notification tap asks for; `lastTap` holds the tap.
    func start(_ flow: FlowRoute, from tap: NotificationTap) {
        lastTap = tap
        self.flow = flow
    }

    /// A step the bar offers on what it has just named.
    func step(_ flow: FlowRoute, _ journal: JournalModel) {
        journal.dismissOffer()
        start(flow)
    }

    /// Closes the flow in the window; what it wrote already shows in the Undo bar.
    func endFlow() { flow = nil }

    func home() {
        flow = nil
        coach = nil
        path = []
    }
}
