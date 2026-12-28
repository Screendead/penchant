import Engine
import Store
import Kit
import SwiftUI

/// The window: one screen per session phase. Needs `AppModel` and its `Navigator` in the environment.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var navigator = navigator
        Group {
            switch app.phase {
            case .starting: StartGround()
            case .signedOut: SignInScreen()
            case .waitingForKey: KeyWaitScreen()
            case .needsRecoveryKey(let otherKeyHere): RecoveryKeyScreen(otherKeyHere: otherKeyHere)
            case .secondAccount: SecondAccountScreen()
            case .firstRun:
                if let journal = app.journal { FirstRunFlow().undoHost().session(app, journal) }
            case .erasing: ErasingScreen()
            case .ready:
                if let journal = app.journal {
                    Shell().keepsCheckInsScheduled().keepsSessionsRemembered().keepsFoodNeeds().keepsWeighInsRemembered().keepsEveningSpans().session(app, journal)
                        .environment(\.weekWords, WeekRead.source(app))
                }
            }
        }
        .changes(on: app.phase)
        .onChange(of: scenePhase, initial: true) { _, phase in
            app.appLock.scene(active: phase == .active)
            if phase == .active { app.foregrounded() }
        }
        .modifier(MomentHost())
        // Above every phase and, in the cover below, every flow: a locked journal is never drawn.
        .appLockCover(app.appLock)
        .themed(following: app.settings)
        // Here, not in the shell, so first run can open a flow too.
        .fullScreenCover(isPresented: Binding(get: { navigator.flow != nil }, set: { if !$0 { navigator.flow = nil } })) {
            FlowCover(app: app, navigator: navigator)
        }
    }
}

/// The theme's own ground, until there is something to show on it.
struct StartGround: View {
    @Environment(\.look) private var look

    var body: some View { look.palette.bg.color.ignoresSafeArea() }
}

/// The one cover every flow is shown in. A flow that opens another (the Log chooser's rows) swaps its page here: a
/// cover keyed on the flow itself made the system dismiss it and present it again, about 0.6 s before the next page
/// began to show.
private struct FlowCover: View {
    let app: AppModel
    let navigator: Navigator

    var body: some View {
        FlowSwap(app: app, navigator: navigator).appLockCover(app.appLock).themed(following: app.settings)
    }
}

/// Inside the cover's theme, so the swap moves as the theme does and fades under Reduce Motion.
private struct FlowSwap: View {
    let app: AppModel
    let navigator: Navigator
    /// The flow drawn: the navigator's, held through the cover's own dismissal after it goes nil.
    @State private var shown: FlowRoute?
    /// What could be undone when the cover opened: the page under it shows that, and shows it again after.
    @State private var before: String?

    init(app: AppModel, navigator: Navigator) {
        self.app = app
        self.navigator = navigator
        _shown = State(initialValue: navigator.flow)
        _before = State(initialValue: app.journal?.offer?.id)
    }

    var body: some View {
        ZStack {
            if let shown, let journal = app.journal {
                FlowSteps(shown) { flow in
                    flow.page.undoHost(except: before).session(app, journal).environment(\.weekWords, WeekRead.source(app))
                }
            }
        }
        .onChange(of: navigator.flow) { _, new in if let new { shown = new } }
    }
}

extension View {
    /// Everything a signed-in screen reads: the session, its navigator, the journal, the settings, the
    /// conversation and the live services. Every host (the shell, a flow cover, a preview, a render) uses this.
    @MainActor func session(_ app: AppModel, _ journal: JournalModel) -> some View {
        environment(app).environment(app.navigator).environment(journal).environment(app.patterns).environment(app.settings)
            .environment(app.conversation).environment(app.coach).environment(\.accountFeed, app.accountFeed)
            .environment(app.sessionHost).environment(\.householdDoor, journal.householdDoor)
            .services(app.services)
    }
}

/// Lets a tap through to what is under a page from the moment the page starts to leave.
private struct Touchable: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View { content.allowsHitTesting(on) }

    static var untilLeaving: AnyTransition { .modifier(active: Touchable(on: false), identity: Touchable(on: true)) }
}

private struct LookKey: Equatable {
    let theme: String
    let still: Bool

    init(_ look: Look) { (theme, still) = (look.theme.id, look.reduceMotion) }
}

/// The place shown, the pages pushed inside it and the bar under them; a flow covers all of it.
struct Shell: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.scenePhase) private var phase
    @Environment(\.look) private var look
    /// Set in a render, which would catch a page mid-change.
    @Environment(\.ambientTime) private var fixed

    var body: some View {
        @Bindable var navigator = navigator
        ZStack {
            // Stacked, not an inset on the stack: an inset never reaches the pages inside it, so the end of every page
            // lay behind the bar. The bar stays put while pages slide over it.
            VStack(spacing: 0) {
                NavigationStack(path: $navigator.path) {
                    Places(shown: navigator.place)
                    // Here, not on Today: the report and Needs need it whichever place is shown.
                    .patternsUpkeep()
                    // Once, under every place, so none can miss it.
                    .ground()
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Route.self) { route in
                        route.page.toolbar(.hidden, for: .navigationBar)
                    }
                }
                .overlay { LeavingLayer() }
                .overlay(alignment: .bottom) { PageOffer() }
                BottomChrome()
            }
            .overlayPreferenceValue(OfferSpot.self) { FieldOffer(spot: $0) }
            .accessibilityHidden(navigator.coach != nil)
            if let entry = navigator.coach {
                ConversationScreen(entry: entry)
                    .transition(look.transition(.move(edge: .bottom)).combined(with: Touchable.untilLeaving))
                    .zIndex(1)
            }
        }
        .animation(look.change(), value: navigator.coach != nil)
        .modifier(OpensForTheWrist())
        .onChange(of: LookKey(look), initial: true) {
            navigator.leaving = fixed == nil ? { [look] in Leaving.shared.take($0, look: look) } : nil
        }
        .task {
            for await tap in notifier.taps() { await open(tap) }
        }
        // Each time the app comes to the front: the mood a check-in answered elsewhere still owes, then the silences due.
        .task(id: phase == .active) {
            guard phase == .active else { return }
            await journal.firstLoad()
            if navigator.flow == nil, navigator.coach == nil, let promptID = MoodAsks.owed(journal)?.checkInID {
                navigator.start(.checkInMood(promptID: promptID))
            }
            await MoodAsks.settle(journal)
        }
        .onOpenURL { url in
            if let link = SurfaceLink(url) {
                open(link)
            } else if let recipe = RecipeLink(url) {
                navigator.flow = nil
                navigator.show(.food)
                navigator.open(.recipe(planID: recipe.planID, mealID: recipe.mealID))
            }
        }
        .onChange(of: navigator.place) { AmbientClock.shared.touch() }
        .onChange(of: navigator.path) { AmbientClock.shared.touch() }
        .onChange(of: navigator.flow) { _, flow in
            AmbientClock.shared.covered = flow != nil
            AmbientClock.shared.touch()
            if case .mood(_?) = flow { journal.holdOffer(true) } else { journal.holdOffer(false) }
        }
    }

    /// A tap on a widget.
    private func open(_ link: SurfaceLink) {
        switch link {
        case .today: navigator.show(.today)
        case .needs: journal.walkThrough.isEmpty ? navigator.show(.today) : navigator.start(.needs)
        case .checkIn(let promptID): navigator.start(.checkIn(promptID: promptID))
        case .entryNote(let entryID): if journal.entry(entryID) != nil { navigator.start(.entryNote(id: entryID)) }
        }
    }

    private func open(_ tap: NotificationTap) async {
        switch tap.kind {
        case .checkIn: navigator.start(.checkIn(promptID: tap.id), from: tap)
        case .replyReady, .coachCheckIn: navigator.openCoach()
        case .sessionDue: navigator.start(.plannedSession(ref: tap.id), from: tap)
        case .sessionStep: navigator.start(.player, from: tap)
        case .morningCheck: navigator.start(.morningCheck(logID: tap.id), from: tap)
        case .weighIn: navigator.start(.weight, from: tap)
        case .training: navigator.show(.training)
        case .week: navigator.start(.week(journal.today.monday.adding(days: -7)), from: tap)
        case .dayNote: navigator.start(.dayNote(day: DayKey(parsing: tap.id) ?? journal.today), from: tap)
        case .log: navigator.start(.log(day: journal.today), from: tap)
        case .stillThere:
            guard let outcome = tap.outcome, let urge = journal.urge(tap.id),
                await UrgeWords.resolve(urge.id, outcome, journal: journal, notifier: notifier)
            else {
                navigator.start(.stillThere(urgeID: tap.id), from: tap)
                return
            }
            if outcome == .hadOne { navigator.start(.logHabit(id: urge.viceID, day: journal.today), from: tap) }
        }
    }
}

/// The one Undo bar, wherever the journal has something to say.
struct UndoSlot: View {
    /// Room under the bar while it shows.
    var gap: CGFloat = 0
    /// An offer shown elsewhere.
    var except: String?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        ZStack {
            if let offer = journal.offer, offer.id != except {
                UndoBar(offer: offer, navigator, journal)
                    .padding(.horizontal, Space.gutter)
                    .padding(.bottom, gap)
                    .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                    .id(offer.id)
            }
        }
        .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
        .modifier(OfferHaptics())
    }
}

/// A log, an Undo and a refusal, felt once wherever the offer is drawn.
struct OfferHaptics: ViewModifier {
    @Environment(JournalModel.self) private var journal

    func body(content: Content) -> some View {
        content
            .haptic(.log, trigger: journal.flash)
            .haptic(.log, trigger: journal.savedByHand)
            .haptic(.undo, trigger: journal.undone)
            .haptic(.error, trigger: journal.refusals)
    }
}

extension View {
    /// Shows the Undo bar at the foot of a full-window screen. The shell and every flow already have it.
    func undoHost(except: String? = nil) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { UndoSlot(gap: Space.xs, except: except) }
    }
}

extension Route {
    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .habit(let id): HabitScreen(habitID: id)
        case .settings: SettingsScreen()
        case .settingsReminders: RemindersScreen()
        case .settingsAppearance: AppearanceSettingsScreen()
        case .settingsTracking: TrackingSettingsScreen()
        case .settingsYou: YouSettingsScreen()
        case .settingsPrivacy: PrivacySettingsScreen()
        case .settingsLeaves: WhatLeavesScreen()
        case .settingsData: DataSettingsScreen()
        case .settingsAbout: AboutSettingsScreen()
        case .settingsScreenTime: ScreenTimeSettingsScreen()
        case .trainingPlan: PlanScreen()
        case .trainingProgress: ProgressScreen()
        case .lifts: LiftsScreen()
        case .lift(let variant): LiftScreen(variant: variant)
        case .medals: RecordScreen()
        case .trainingSettings: TrainingSettingsScreen()
        case .trainingAbout: AboutYouScreen()
        case .sessionLog(let id): SessionLogScreen(logID: id)
        case .foodDay(let day): FoodDayScreen(day: day)
        case .foods: FoodsScreen()
        case .food(let name): SavedFoodScreen(name: name)
        case .mealGuide: MealGuideScreen()
        case .nutritionGoals: NutritionGoalsScreen()
        case .foodTrends(let id): FoodTrendsScreen(nutrient: id)
        case .trendsCompare: TrendsCompareScreen()
        case .trendsWhen: TrendsWhenScreen()
        case .trendsTriggers: TrendsTriggersScreen()
        case .historyDay(let day, let habitID): HistoryDayScreen(day: day, habitID: habitID)
        case .habitEntries(let id): HabitEntriesScreen(habitID: id)
        case .journal: JournalScreen()
        case .moodHistory: MoodHistoryScreen()
        case .stillInYou: StillInYouScreen()
        case .kitchen: KitchenScreen()
        case .mealWeek: MealWeekScreen()
        case .recipe(let planID, let mealID): RecipeScreen(planID: planID, mealID: mealID)
        case .shopping: ShoppingScreen()
        case .weight: WeightScreen()
        case .whenYouEat: WhenYouEatScreen()
        case .foodSettings: FoodSettingsScreen()
        case .household: HouseholdScreen()
        case .householdShare: HouseholdShareScreen()
        case .children: ChildrenScreen()
        case .child(let id): ChildScreen(childID: id)
        case .settingsAppLock: AppLockScreen()
        case .settingsLicences: LicencesScreen()
        case .settingsDiagnostics: DiagnosticsScreen()
        case .patterns(let habitID): PatternsScreen(habitID: habitID)
        case .lookBack: LookBackScreen()
        case .year(let year): YearScreen(year: year)
        case .letter(let id): LetterScreen(letterID: id)
        case .photos: PhotosScreen()
        case .bodyPhotos: BodyPhotosScreen()
        }
    }
}

extension FlowRoute {
    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .log(let day): LogChooser(day: day)
        case .logHabit(let id, let day): LogHabitFlow(habitID: id, day: day)
        case .entryEdit(let id): EntryEditFlow(entryID: id)
        case .entryNote(let id): EntryNoteFlow(entryID: id)
        case .habitNew: HabitEditFlow(habitID: nil)
        case .habitEdit(let id): HabitEditFlow(habitID: id)
        case .habitLine(let id): HabitLineFlow(habitID: id)
        case .needs: NeedsWalkThrough()
        case .recoveryKey: RecoveryKeyFlow()
        case .mood(let entryID): MoodFlow(entryID: entryID)
        case .moodEdit(let id): MoodFlow(editing: id)
        case .urge(let habitID): UrgeFlow(habitID: habitID)
        case .stillThere(let urgeID): StillThereFlow(urgeID: urgeID)
        case .urgeEdit(let id): UrgeEditFlow(urgeID: id)
        case .checkIn(let promptID): CheckInFlow(promptID: promptID)
        case .checkInMood(let promptID): CheckInFlow(promptID: promptID, answered: true)
        case .dayNote(let day): DayNoteFlow(day: day)
        case .weight: WeightFlow()
        case .weighIn(let id): WeightFlow(weighInID: id)
        case .workout: WorkoutFlow()
        case .label(let target): LabelFlow(target: target)
        case .backup: BackupFlow()
        case .restore: RestoreFlow()
        case .consent: ConsentFlow()
        case .tagTidy: TagTidyFlow()
        case .meal(let day): MealFlow(day: day)
        case .mealEdit(let id): MealFlow(editing: id)
        case .entryFood(let id): EntryFoodFlow(entryID: id)
        case .entryFoodChange(let id): EntryFoodFlow(changing: id)
        case .foodCounts(let food, let mealID): FoodCountsFlow(food: food, mealID: mealID)
        case .earlierDays: EarlierDaysFlow()
        case .foodEdit(let id): FoodEditFlow(foodID: id).environment(\.bareWords, true)
        case .foodAnswers: FoodAnswersFlow()
        case .coachQuestions: CoachQuestionsFlow()
        case .trainingSetup: TrainingSetupFlow()
        case .startWeek: StartWeekFlow()
        case .sessionPreview(let ref): PlannedSessionFlow(ref: ref).environment(\.bareWords, true)
        case .player: PlayerScreen()
        case .sessionFeedback(let logID): SessionFeedbackFlow(logID: logID).environment(\.bareWords, true)
        case .morningCheck(let logID): MorningCheckFlow(logID: logID)
        case .screenTimeSetup: ScreenTimeSetupFlow()
        case .plannedSession(let ref): PlannedSessionFlow(ref: ref).environment(\.bareWords, true)
        case .addSession: AddSessionFlow()
        case .planDay(let id): PlanDayFlow(id: id)
        case .report(let habitID): ReportFlow(habitID: habitID)
        case .kitchenItem(let id): KitchenItemFlow(itemID: id)
        case .planSlot(let day, let slot): PlanSlotFlow(day: day, slot: slot)
        case .dinners(let week): DinnersFlow(week: week)
        case .dinnerTime: DinnerTimeFlow()
        case .supermarket: SupermarketFlow()
        case .shop(let id): ShopFlow(shopID: id)
        case .householdStart: HouseholdStartFlow()
        case .householdPair: HouseholdStartFlow(again: true)
        case .householdJoin: HouseholdJoinFlow()
        case .householdLeave: HouseholdLeaveFlow()
        case .childEdit(let id, let at): ChildEditFlow(childID: id, step: at)
        case .ladderStep(let childID): LadderStepFlow(childID: childID)
        case .export: ExportFlow()
        case .deleteAccount: DeleteAccountFlow()
        case .changeEmail: ChangeEmailFlow()
        case .debugBundle: DebugBundleFlow()
        case .week(let week, let at): WeekFlow(week: week, step: at)
        case .markDate(let habitID): MarkDateFlow(habitID: habitID)
        case .letterWrite(let span): LetterFlow(span: span)
        case .connectCalendar: ConnectCalendarFlow()
        case .photo(let doc, let among): PhotoFlow(doc: doc, among: among)
        }
    }
}

extension Need {
    /// One Need's page inside the walk-through. `done` moves to the next page; "Not now" and the page count are
    /// the walk-through's. Each kind's page belongs to the owner of what it asks.
    @MainActor @ViewBuilder func page(done: @escaping () -> Void) -> some View {
        switch kind {
        case .checkIn: CheckInFlow(promptID: id.subject ?? "", done: done)
        case .stillThere: StillThereFlow(urgeID: id.subject ?? "", done: done)
        case .yesterdaysGaps: YesterdaysGapsPage(need: self, done: done)
        case .refusedChanges: RefusedChangesPage(need: self, done: done)
        case .logFirstOne: LogFirstOnePage(need: self, done: done)
        case .verifyEmail: VerifyEmailPage(need: self, done: done)
        case .saveRecoveryKey: SaveRecoveryKeyPage(need: self, done: done)
        case .saveBackup: SaveBackupPage(need: self, done: done)
        case .todaysSession: TodaysSessionPage(need: self, done: done)
        case .sessionFeedback: SessionFeedbackFlow(logID: id.subject ?? "", done: done)
        case .nextMorningCheck: MorningCheckFlow(logID: id.subject ?? "", done: done)
        case .tonight: TonightPage(done: done)
        case .weighIn: WeighInPage(done: done)
        case .ladderConfirm: LadderConfirmPage(childID: id.subject, done: done)
        case .guessThisWeek: GuessThisWeekPage(need: self, done: done)
        }
    }
}

/// A screen not built yet: its name, and a way out where it covers the window.
struct Stub: View {
    let name: String
    var close: (() -> Void)?

    var body: some View {
        FlowPage(name, centered: true, leave: close.map { FlowAction("Close", action: $0) })
    }
}
