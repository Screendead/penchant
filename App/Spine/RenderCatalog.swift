import Kit
import SwiftUI

/// One screen as the render run draws it: a seeded journal, a held session phase and the view.
struct RenderCase {
    let name: String
    let seed: PreviewJournal.Seed
    let phase: AppModel.Phase
    /// Runs on the seeded journal before the view is drawn: log something, move the day.
    let prepare: (@MainActor (JournalModel) async -> Void)?
    let view: @MainActor (JournalModel) -> AnyView
    /// Nil: Paper. A theme with one brightness is drawn in that one only.
    let theme: Theme?
    /// Nil: the iPhone window with its safe areas. A size draws the view alone at it: a widget, a Watch screen; but
    /// `proMax` is an iPhone 13 Pro Max's window with that phone's safe areas.
    let size: CGSize?
    static let proMax = CGSize(width: 428, height: 926)
    /// The time every moving layer is drawn at.
    let time: TimeInterval

    init<V: View>(
        _ name: String, seed: PreviewJournal.Seed = .threeHabits, phase: AppModel.Phase = .ready,
        theme: Theme? = nil, size: CGSize? = nil, time: TimeInterval = 0,
        prepare: (@MainActor (JournalModel) async -> Void)? = nil,
        @ViewBuilder view: @escaping @MainActor (JournalModel) -> V
    ) {
        self.name = name
        self.seed = seed
        self.phase = phase
        self.theme = theme
        self.size = size
        self.time = time
        self.prepare = prepare
        self.view = { AnyView(view($0)) }
    }

    /// The same case in `theme`.
    func dressed(_ theme: Theme) -> RenderCase {
        RenderCase("look-\(name)-\(theme.id)", seed: seed, phase: phase, theme: theme, size: size, time: 2.3, prepare: prepare, view: view)
    }
}

/// Every screen the render run draws. Each piece lists its own in its own `*Renders.swift`.
enum RenderCatalog {
    @MainActor static var all: [RenderCase] {
        let m1 =
            SpineRenders.cases + SignInRenders.cases + FirstRunRenders.cases + DialRenders.cases + TodayRenders.cases
            + LogRenders.cases + HabitRenders.cases
        let m2 =
            NeedsRenders.cases + CoachRenders.cases + PhoneTierRenders.cases + SayRenders.cases + MoodRenders.cases
            + UrgeRenders.cases + CheckInRenders.cases + ByHandRenders.cases + LabelRenders.cases + SettingsRenders.cases
        let m4 =
            WidgetRenders.cases + IntentRenders.cases + WatchRenders.cases + AnswerRenders.cases + HealthRenders.cases
            + BenchRenders.cases + TerminalRenders.cases + NeonRenders.cases + ControlRenders.cases + BackupRenders.cases
        let m3 =
            ClaudeRenders.cases + ConsentRenders.cases + AllowanceRenders.cases + WorkingRenders.cases + GeneralRenders.cases
            + WordsRenders.cases + QuestionsRenders.cases + NoteTagsRenders.cases + ChartRenders.cases
        let switchBuild =
            SwitchRenders.cases + MealRenders.cases + FoodsRenders.cases + NutritionRenders.cases
            + TrainingSetupRenders.cases + ProgrammeRenders.cases + PlanRenders.cases + ProgressRenders.cases
            + PlayerRenders.cases + ScreenTimeRenders.cases + TalkRenders.cases + BookRenders.cases + PhotoRenders.cases
        let m5 =
            HistoryRenders.cases + CoverageRenders.cases + TrendsRenders.cases + JournalRenders.cases
            + MoodHistoryRenders.cases + StillInYouRenders.cases + ReportRenders.cases
        let m7b =
            MealPlanRenders.cases + KitchenRenders.cases + MealWeekRenders.cases + DinnersRenders.cases + ShoppingRenders.cases
            + HouseholdRenders.cases + ChildrenRenders.cases + BodyRenders.cases
        let m9 = AccountRenders.cases + EraseRenders.cases + ExportRenders.cases + AppLockRenders.cases + AboutRenders.cases
        let m6 =
            PatternsRenders.cases + ChaptersRenders.cases + LookBackRenders.cases + WeekRenders.cases + CallItRenders.cases
            + LetterRenders.cases + CalendarRenders.cases
        let all = m1 + m2 + m4 + m3 + switchBuild + m5 + m7b + m9 + m6
        return all + BenchRenders.pages(of: all)
    }

    /// Whether Paper's three families are registered; without them every render is in the system face.
    static var facesRegistered: Bool { [Faces.display, Faces.text, Faces.mono].allSatisfy { FontProbe.isAvailable($0) } }

    /// A case's view with everything a screen reads in its environment, at `text` size.
    @MainActor static func host(_ item: RenderCase, journal: JournalModel, text: DynamicTypeSize) -> AnyView {
        let app = AppModel(preview: item.phase, journal: journal)
        if let theme = item.theme { app.settings?.set(.theme, .name(theme.id)) }
        return AnyView(
            item.view(journal)
                .session(app, journal)
                .themed(following: app.settings)
                .environment(\.ambientTime, item.time)
                .environment(\.dynamicTypeSize, text))
    }
}
