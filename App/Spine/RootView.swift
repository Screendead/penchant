import Engine
import Store
import Kit
import SwiftUI

/// The window: one screen per session phase. Needs `AppModel` and its `Navigator` in the environment.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var navigator = navigator
        Group {
            switch app.phase {
            case .starting: look.palette.bg.color.ignoresSafeArea()
            case .signedOut: SignInScreen()
            case .waitingForKey: KeyWaitScreen()
            case .needsRecoveryKey(let otherKeyHere): RecoveryKeyScreen(otherKeyHere: otherKeyHere)
            case .secondAccount: SecondAccountScreen()
            case .firstRun:
                if let journal = app.journal { FirstRunFlow().undoHost().session(app, journal) }
            case .erasing: ErasingScreen()
            case .ready:
                if let journal = app.journal {
                    Shell().keepsCheckInsScheduled().keepsFoodNeeds().keepsEveningSpans().session(app, journal)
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
        .fullScreenCover(item: $navigator.flow) { flow in
            if let journal = app.journal {
                flow.page.undoHost().session(app, journal).environment(\.weekWords, WeekRead.source(app))
                    .appLockCover(app.appLock).themed(following: app.settings)
            }
        }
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

/// The place shown, the pages pushed inside it and the bar under them; a flow covers all of it.
struct Shell: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.look) private var look

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.path) {
            ZStack {
                switch navigator.place {
                case .coach: ConversationScreen()
                case .today: TodayScreen()
                case .history: TrendsScreen()
                case .training: TrainingScreen()
                case .food: FoodScreen()
                }
            }
            // Here, not on Today: the app opens on Coach and the report and Needs still need it.
            .patternsUpkeep()
            .skinTransition(.placeSwitched, on: navigator.place)
            .barInset()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                route.page.barInset().toolbar(.hidden, for: .navigationBar)
            }
        }
        .task {
            for await tap in notifier.taps() { await open(tap) }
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
        }
        // However the switch goes off (Reminders, all off, by talk), every pending "Still there?" goes with it.
        .onChange(of: settings.isOn(.stillThereReminders)) { _, on in
            guard !on else { return }
            journal.urgeFollowUps = []
            Task { await notifier.cancelAll(of: .stillThere) }
        }
    }

    /// A tap on a widget.
    private func open(_ link: SurfaceLink) {
        switch link {
        case .today: navigator.show(.today)
        case .needs: journal.walkThrough.isEmpty ? navigator.show(.today) : navigator.start(.needs)
        case .checkIn(let promptID): navigator.start(.checkIn(promptID: promptID))
        case .entryNote(let entryID): if journal.entry(entryID) != nil { navigator.start(.entryEdit(id: entryID)) }
        }
    }

    private func open(_ tap: NotificationTap) async {
        switch tap.kind {
        case .checkIn: navigator.start(.checkIn(promptID: tap.id), from: tap)
        case .replyReady: navigator.show(.coach)
        case .sessionDue: navigator.start(.sessionPreview(ref: tap.id), from: tap)
        case .sessionStep: navigator.start(.player, from: tap)
        case .morningCheck: navigator.start(.morningCheck(logID: tap.id), from: tap)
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

extension View {
    /// The Undo slot and the bar under a place or a pushed page, so its foot sits above them.
    fileprivate func barInset() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Space.xs) {
                UndoSlot()
                AppBar()
            }
        }
    }
}

/// The bar: Coach, Today, History, Training and Food for people who chose them, and the Log button.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    /// The sizes the places' names step down through, together, until they fit beside the Log button.
    private static let fits: [CGFloat] = [1, 0.92, 0.85, 0.78, 0.71, 0.64, 0.57, 0.5]

    var body: some View {
        let crowded = journal.chosen.count > 0
        let spacing = journal.chosen.count > 1 ? Space.xs : crowded ? Space.s : Space.l
        return HStack(spacing: spacing) {
            // One size for every name: shrinking each alone left the longest words smaller than the rest.
            ViewThatFits(in: .horizontal) {
                ForEach(Self.fits, id: \.self) { factor in places(spacing: spacing, scale: factor) }
                places(spacing: spacing, scale: nil)
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            LogButton { navigator.start(.log(day: journal.day)) }
        }
        .padding(.horizontal, journal.chosen.count > 1 ? Space.gutter : Space.xl)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.xxs)
        .background(look.palette.bg.color.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { look.palette.line.color.frame(height: 1) }
        .skinned(.bar)
        // Three names fit to the first accessibility size, four to the largest ordinary one and five to the one
        // above the default; like the system's tab bar, the bar stops growing there.
        .dynamicTypeSize(
            ...(journal.chosen.count > 1 ? DynamicTypeSize.xLarge : crowded ? .xxLarge : .accessibility1))
    }

    /// `scale` nil lets each name shrink alone, for a bar too narrow for the smallest shared size.
    private func places(spacing: CGFloat, scale: CGFloat?) -> some View {
        HStack(spacing: spacing) {
            place("Coach", .coach, index: 0, scale: scale) { navigator.show(.coach) }
            place("Today", .today, index: 1, scale: scale) { app.home() }
            place("History", .history, index: 2, scale: scale) { navigator.show(.history) }
            if journal.chosen.contains(.training) {
                place("Training", .training, index: 3, scale: scale) { navigator.show(.training) }
            }
            if journal.chosen.contains(.food) {
                place("Food", .food, index: journal.chosen.contains(.training) ? 4 : 3, scale: scale) {
                    navigator.show(.food)
                }
            }
        }
    }

    private func place(
        _ name: String, _ place: Place, index: Int, scale: CGFloat?, action: @escaping () -> Void
    ) -> some View {
        let here = navigator.place == place
        let skinned = (look.skin as? PlaceLabelSkin)?.placeLabel(name, index: index, here: here, look: look)
        return Button(action: action) {
            Group {
                if let skinned {
                    skinned
                } else if let scale {
                    Text(name).type(TypeScale.label.scaled(scale), here ? .text : .muted)
                        .lineLimit(1)
                        .fixedSize()
                } else {
                    // One line at every text size: a narrower word rather than "Coac/h".
                    Text(name).type(TypeScale.label, here ? .text : .muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityLabel(name)
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityIdentifier("bar.\(place.rawValue)")
    }
}

/// The one Undo bar, wherever the journal has something to say.
struct UndoSlot: View {
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        ZStack {
            if let offer = journal.offer {
                UndoBar(offer.words, undo: offer.undoable ? { Task { await journal.takeBack() } } : nil)
                    .padding(.horizontal, Space.gutter)
                    .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                    .id(offer.id)
            }
        }
        .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
        .haptic(.log, trigger: journal.flash)
        .haptic(.undo, trigger: journal.undone)
        .haptic(.error, trigger: journal.refusals)
    }
}

extension View {
    /// Shows the Undo bar at the foot of a full-window screen. The shell and every flow already have it.
    func undoHost() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { UndoSlot().padding(.bottom, Space.xs) }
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
        case .trainingSettings: TrainingSettingsScreen()
        case .trainingAbout: AboutYouScreen()
        case .sessionLog(let id): SessionLogScreen(logID: id)
        case .foodDay(let day): FoodDayScreen(day: day)
        case .foods: FoodsScreen()
        case .nutritionGoals: NutritionGoalsScreen()
        case .trendsViews: TrendsViewsScreen()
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
        }
    }
}

extension FlowRoute {
    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .log(let day): LogChooser(day: day)
        case .logHabit(let id, let day): LogHabitFlow(habitID: id, day: day)
        case .entryEdit(let id): EntryEditFlow(entryID: id)
        case .habitNew: HabitEditFlow(habitID: nil)
        case .habitEdit(let id): HabitEditFlow(habitID: id)
        case .habitLine(let id): HabitLineFlow(habitID: id)
        case .needs: NeedsWalkThrough()
        case .recoveryKey: RecoveryKeyFlow()
        case .mood(let entryID): MoodFlow(entryID: entryID)
        case .moodEdit(let id): MoodFlow(editing: id)
        case .urge(let habitID): UrgeFlow(habitID: habitID)
        case .stillThere(let urgeID): StillThereFlow(urgeID: urgeID)
        case .checkIn(let promptID): CheckInFlow(promptID: promptID)
        case .dayNote(let day): DayNoteFlow(day: day)
        case .weight: WeightFlow()
        case .workout: WorkoutFlow()
        case .label(let target): LabelFlow(target: target)
        case .backup: BackupFlow()
        case .restore: RestoreFlow()
        case .consent: ConsentFlow()
        case .tagTidy: TagTidyFlow()
        case .meal(let day): MealFlow(day: day)
        case .mealEdit(let id): MealFlow(editing: id)
        case .foodEdit(let id): FoodEditFlow(foodID: id)
        case .foodAnswers: FoodAnswersFlow()
        case .trainingSetup: TrainingSetupFlow()
        case .startWeek: StartWeekFlow()
        case .sessionPreview(let ref): SessionPreviewFlow(ref: ref)
        case .player: PlayerScreen()
        case .sessionFeedback(let logID): SessionFeedbackFlow(logID: logID)
        case .morningCheck(let logID): MorningCheckFlow(logID: logID)
        case .screenTimeSetup: ScreenTimeSetupFlow()
        case .plannedSession(let ref): PlannedSessionFlow(ref: ref)
        case .addSession: AddSessionFlow()
        case .planProposal(let id): PlanProposalFlow(id: id)
        case .planDay(let id): PlanDayFlow(id: id)
        case .report(let habitID): ReportFlow(habitID: habitID)
        case .kitchenItem(let id): KitchenItemFlow(itemID: id)
        case .planSlot(let day, let slot): PlanSlotFlow(day: day, slot: slot)
        case .dinners(let week): DinnersFlow(week: week)
        case .dinnerTime: DinnerTimeFlow()
        case .shop(let id): ShopFlow(shopID: id)
        case .householdStart: HouseholdStartFlow()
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
