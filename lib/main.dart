import 'dart:async';

import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/diagnostics/diag_keeper.dart';
import 'package:tracker/ask/ask_from_siri.dart';
import 'package:tracker/train/coach/siri.dart';
import 'package:tracker/train/rewards/standing_widget.dart';
import 'package:tracker/notes/note_search_page.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/ask/ask_page.dart';
import 'package:tracker/chapters/chapters_page.dart';
import 'package:tracker/claude/claude_working_gallery.dart';
import 'package:tracker/letter/letter_page.dart';
import 'package:tracker/say_it/entry_words_page.dart';
import 'package:tracker/notes/older_notes_page.dart';
import 'package:tracker/notes/tag_tidy_page.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/account_settings.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/reduce_motion_settings.dart';
import 'package:tracker/widgets/reduce_motion_scope.dart';
import 'package:tracker/authenticate.dart';
import 'package:tracker/bootstrap.dart';
import 'package:tracker/crypto/plaintext_migration.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/errors/not_found.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/health_write/health_write_sync.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/mood/state_of_mind_sync.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/household/household_food_providers.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_move.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/household/household_ticks.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/insights_page.dart';
import 'package:tracker/weekly_review_page.dart';
import 'package:tracker/year/year_page.dart';
import 'package:tracker/deleted_habit_page.dart';
import 'package:tracker/manage_data.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/places_provider.dart';
import 'package:tracker/providers/power_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart';
import 'package:tracker/report/report_page.dart';
import 'package:tracker/claude/claude_settings_page.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/font_licence.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/vice_activity_history_page.dart';
import 'package:tracker/vice_form.dart';
import 'package:tracker/widget_bridge/background_flush.dart';
import 'package:tracker/widget_bridge/entry_prompt.dart';
import 'package:tracker/widget_bridge/log_queue.dart';
import 'package:tracker/night_out/night_out.dart';
import 'package:tracker/widget_bridge/widget_bridge.dart';
import 'package:tracker/widgets/keyboard_inset_clamp.dart';
import 'package:tracker/design/motion_binding.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/widgets/app_menu_bar.dart';
import 'package:tracker/widgets/day_note_sheet.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/train_nudges.dart';
import 'package:tracker/train/player/player_follow.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/ui/train_scaffold.dart' show TrainPlace;
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/app_lock/app_lock.dart';
import 'package:tracker/design/private_fonts.dart';
import 'package:tracker/app_lock/app_lock_gate.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/crypto/key_wiring.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/widgets/rejected_writes_banner.dart';
import 'package:tracker/writes/category_migration.dart';
import 'package:tracker/writes/queued_write_journal.dart';
import 'package:tracker/writes/quit_when_synced.dart';
import 'package:tracker/mood/mood_history_page.dart';

void main() {
  PenchantBinding.ensureInitialized();
  installErrorHandlers();
  registerFontLicence();
  startApp();
}

/// The headless engine's entrypoint for an iOS background refresh
/// (ios/Runner/WidgetBridge.swift) with the queue non-empty. It flushes once
/// and tells native, which ends the task.
@pragma('vm:entry-point')
Future<void> backgroundFlushMain() => _flushInBackground(diskCache: true);

/// [backgroundFlushMain] for the Mac's PenchantSync (macos/PenchantSync),
/// whose sandbox container sign-out in Penchant cannot clear: it keeps
/// Firestore's cache and the write journal in memory, so nothing of the user's
/// outlives the run. A log leaves the App Group queue only once the server has
/// acknowledged it (flushQueuedLogs), so a run that ends offline loses nothing.
@pragma('vm:entry-point')
Future<void> macSyncFlushMain() => _flushInBackground(diskCache: false);

Future<void> _flushInBackground({required bool diskCache}) async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  const WidgetBridge bridge = WidgetBridge();
  final BackgroundFlushOutcome outcome = await runBackgroundFlush(
    initialize: () => initializeFirebase(diskCache: diskCache),
    overrides: <Override>[
      ...keyServiceOverrides,
      if (!diskCache) memoryJournal(),
    ],
    now: DateTime.now,
  );
  // PenchantSync quits on backgroundDone, and this line is the only sign of
  // whether App Check would accept it. The logs are written by now.
  if (!diskCache) {
    await appCheckLogged?.timeout(const Duration(seconds: 5), onTimeout: () {});
  }
  await bridge.backgroundDone(outcome);
}

// main() without the global error handlers, which flutter_test owns.
void startApp() {
  unawaited(DeviceFiles().deleteLegacy());
  unawaited(
    // A private face (Terminal's) is loaded before the first frame, so the
    // app opens in it; without one this finds nothing and returns at once.
    Future.wait(<Future<Object>>[
      readAppLockChoice(),
      readThemeChoice(),
      PrivateFonts.load(),
    ]).then((List<Object> saved) {
      final PenchantTheme theme = saved[1] as PenchantTheme;
      runApp(
        ProviderScope(
          observers: const [ReportProviderErrors()],
          overrides: [
            ...keyServiceOverrides,
            appLockSavedProvider.overrideWithValue(saved[0] as bool),
            savedThemeProvider.overrideWithValue(theme),
            moodWheelOpenerProvider.overrideWithValue(openPromptedMoodWheel),
          ],
          // Every provider reaches Firebase when first read, and nothing
          // reads one until MyApp builds, after Firebase has started.
          child: Bootstrap(
            initialize: initializeFirebase,
            theme: theme,
            child: const MyApp(),
          ),
        ),
      );
    }),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _resumed,
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // Household upkeep that failed, most likely offline, tries again.
  void _resumed() {
    if (ref.read(userProvider).value == null) return;
    ref.read(householdMoveProvider.notifier).retry();
    ref.read(householdBringInProvider.notifier).retry();
    ref.read(householdTicksProvider).retry();
  }

  // Brings note search to the top, or leaves it there if it already is.
  void _openNoteSearch() {
    final NavigatorState? navigator = navigatorKey.currentState;
    if (navigator == null) return;
    bool showing = false;
    navigator.popUntil((Route<dynamic> top) {
      showing = top.settings.name == NoteSearchPage.route;
      return true;
    });
    if (!showing) navigator.pushNamed(NoteSearchPage.route);
  }

  void _showPlace(TrainPlace place) {
    if (navigatorKey.currentState case final NavigatorState navigator) {
      showPlace(navigator, ref, place);
    }
  }

  // A Train notification's tap: Today, which has the session, once someone
  // is signed in. After the frame, so a sign-in's pop to the first route has
  // already run.
  void _openPendingTrain() {
    if (!ref.read(pendingTrainOpenProvider) ||
        ref.read(userProvider).value == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !ref.read(pendingTrainOpenProvider) ||
          ref.read(userProvider).value == null) {
        return;
      }
      ref.read(pendingTrainOpenProvider.notifier).clear();
      // A coach notice goes on to Coach by itself.
      if (ref.read(pendingCoachOpenProvider) == null) {
        _showPlace(TrainPlace.today);
      }
      if (ref.read(pendingReaskOpenProvider)) {
        ref.read(pendingReaskOpenProvider.notifier).clear();
        navigatorKey.currentState?.pushNamed(IntakePage.reaskRoute);
      }
    });
  }

  // Words for the coach from Siri: its chat, which sends them.
  void _openCoach() {
    if (ref.read(coachWordsReadyProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final NavigatorState? navigator = navigatorKey.currentState;
      final CoachWords? words = ref.read(coachWordsReadyProvider);
      if (!mounted || navigator == null || words == null) return;
      openCoachWords(navigator, messengerKey.currentState, ref, words);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<User?> userValue = ref.watch(userProvider);
    final User? user = userValue.value;
    ref.watch(categoryMigrationProvider);
    ref.listen(placesProvider, (_, _) {});
    ref.listen(logZoneProvider, (_, _) {});
    ref.listen(householdSummaryWriterProvider, (_, _) {});
    ref.listen(householdMoveProvider, (_, _) {});
    ref.listen(householdBringInProvider, (_, _) {});
    ref.listen(householdFoodSeederProvider, (_, _) {});
    ref.listen(householdTicksKeeperProvider, (_, _) {});

    // Swapping `home` leaves pushed routes on the stack, where the previous
    // session's pages would sit over the sign-in screen. The root messenger
    // outlives `home` too: a bar left up would offer the previous account's
    // Undo, and one lifted over Today's log button lands off screen above the
    // sign-in keyboard. It goes at once, not animated out.
    ref.listen<AsyncValue<User?>>(userProvider, (previous, next) {
      if (previous?.value?.uid != next.value?.uid) {
        _openPendingTrain();
        navigatorKey.currentState?.popUntil((Route<dynamic> r) => r.isFirst);
        messengerKey.currentState
          ?..clearSnackBars()
          ..removeCurrentSnackBar();
      }
    });

    // Kept alive here so sealing runs whichever screen is open.
    ref.listen(plaintextMigrationProvider, (_, _) {});
    ref.listen(widgetSyncProvider, (_, _) {});
    ref.listen(healthWriteSyncProvider, (_, _) {});
    ref.listen(stateOfMindSyncProvider, (_, _) {});
    ref.listen(nightOutSyncProvider, (_, _) {});
    ref.listen(widgetLogFlushProvider, (_, _) {});
    ref.listen(oneEventKeeperProvider, (_, _) {});
    ref.listen(diagKeeperProvider, (_, _) {});
    ref.listen(entryPromptListenerProvider, (_, _) {});
    ref.listen(askQuestionListenerProvider, (_, _) {});
    ref.listen(coachWordsListenerProvider, (_, _) {});
    ref.listen<CoachWords?>(coachWordsReadyProvider, (_, _) => _openCoach());
    ref.listen(standingWidgetSyncProvider, (_, _) {});
    ref.listen(dailyNudgeStartupProvider, (_, _) {});
    ref.listen(trainNudgesProvider, (_, _) {});
    ref.listen(trainWatchProvider, (_, _) {});
    ref.listen<WatchStarted?>(watchStartedProvider, (_, WatchStarted? next) {
      final NavigatorState? navigator = navigatorKey.currentState;
      if (navigator != null) openWatchStarted(navigator, next);
    });
    ref.listen(sessionHeartFillProvider, (_, _) {});
    ref.listen<bool>(pendingTrainOpenProvider, (_, _) => _openPendingTrain());
    ref.listen(quitWhenSyncedProvider, (_, _) {});

    final PenchantTheme theme = ref.watch(themeChoiceProvider);
    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      excludeFromSemantics: true,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        title: 'Penchant',
        theme: appTheme(Brightness.light, theme),
        darkTheme: appTheme(Brightness.dark, theme),
        themeMode: ref.watch(appearanceProvider),
        // A new theme cross-fades in, under its skin's switch-over if it
        // has one.
        themeAnimationDuration: DialMotion.fadeThrough,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: appLocales,
        localeListResolutionCallback: resolveAppLocale,
        // Until Auth reports the persisted session, a signed-in user would
        // otherwise see the sign-in screen; a signed-out one is AsyncData(null).
        home: user != null
            ? const Homepage()
            : userValue.hasError
            ? const AuthStateFailure()
            : !userValue.hasValue
            ? const AuthStateLoading()
            : const Authenticate(),
        onGenerateRoute: generateRoute,
        builder: (BuildContext context, Widget? child) => KeyboardInsetClamp(
          child: ReduceMotionScope(
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              // For every screen with no app bar to say it (the shell).
              value: statusBarStyle(Theme.of(context).brightness),
              child: AppLockGate(
                child: SkinHost(
                  launch: true,
                  budget:
                      ref.watch(skinBudgetProvider).value ?? SkinBudget.normal,
                  child: AppMenuBar(
                    onFind: user == null ? null : _openNoteSearch,
                    onPlace: user == null ? null : _showPlace,
                    child: rejectedWritesBuilder(
                      context,
                      RecoveryKeyGate(child: child ?? const SizedBox.shrink()),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthStateLoading extends StatelessWidget {
  const AuthStateLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class AuthStateFailure extends ConsumerWidget {
  const AuthStateFailure({super.key});

  static const String message =
      'Could not check whether you are signed in. Try again.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: ErrorView(
          message: message,
          onRetry: () => ref.invalidate(userProvider, asReload: true),
        ),
      ),
    );
  }
}

Route<void> generateRoute(RouteSettings settings) {
  final Widget page = routePage(settings.name);
  if (page is TrainPage) return TrainPage.handOver(settings, page);
  if (page is ViceActivityEditorPage || page is DayNoteSheet) {
    return ViceActivityEditorPage.route(settings, page);
  }
  // Forms that save or discard open as modals; pages to browse push.
  return DialPageRoute<void>(
    fullscreenDialog:
        page is ViceForm || page is EditVice || page is IntakePage,
    settings: settings,
    builder: (_) => page,
  );
}

/// [now] decides which days are in the future; tests pass one.
Widget routePage(String? name, {DateTime? now}) {
  final List<String> segments = Uri.parse(name ?? '').pathSegments;

  switch (segments) {
    case ['vices', 'add']:
      return const ViceForm();
    case ['vices', final String viceID, 'edit']:
      return EditVice(viceID: viceID);
    case ['vices', final String viceID, 'activities']:
      return ViceActivityHistoryPage(viceID: viceID);
    case ['vices', final String viceID, 'activities', final String activityID]:
      return ViceActivityEditorPage(viceID: viceID, activityID: activityID);
    case ['insights']:
      return const InsightsPage();
    case ['insights', 'week']:
      return const WeeklyReviewPage();
    case ['insights', 'year']:
      return const YearPage();
    case ['mood']:
      return const MoodHistoryPage();
    case ['search']:
      return const NoteSearchPage();
    case ['chapters']:
      return const ChaptersPage();
    case ['train']:
      return const TrainPage();
    case ['train', 'plan']:
      return const TrainPage(
        place: TrainPlace.training,
        view: TrainingView.plan,
      );
    case ['train', 'progress']:
      return const TrainPage(
        place: TrainPlace.training,
        view: TrainingView.progress,
      );
    case ['train', 'coach']:
      return const TrainPage(place: TrainPlace.coach);
    case ['train', 'settings']:
      return const Settings();
    case ['train', 'session', final String logId]:
      return SessionDetailPage(logId: logId);
    case ['train', 'debrief', final String logId]:
      return DebriefPage(logId: logId);
    case ['train', 'intake']:
      return const IntakePage();
    case ['train', 'intake', 'now']:
      return const IntakePage(mode: IntakeMode.reask);
    case ['train', 'answers']:
      return const IntakePage(mode: IntakeMode.review);
    case ['train', 'food']:
      return const TrainPage(place: TrainPlace.food);
    case ['train', 'meals']:
      return const MealsPage();
    case ['train', 'kitchen']:
      return const KitchenPage();
    case ['train', 'shopping']:
      return const ShoppingPage();
    case ['train', 'record']:
      return RewardsPage(today: startOfDay(now ?? DateTime.now()));
    case ['ask']:
      return const AskPage();
    case ['letter']:
      return const LetterPage();
    case ['say-it']:
      return const EntryWordsPage();
    case ['claude-working'] when useFirebaseEmulators:
      return const ClaudeWorkingGallery();
    case ['manage-data']:
      return const ManageData();
    case ['deleted-habit']:
      return const DeletedHabitPage();
    case ['day-notes', final String key]:
      final DateTime? day = parseDayKey(key);
      if (day == null || day.isAfter(startOfDay(now ?? DateTime.now()))) {
        return const NotFound();
      }
      return DayNoteSheet(day: day);
    case ['settings']:
      return const Settings();
    case ['settings', 'account']:
      return const AccountSettings();
    case ['settings', 'appearance']:
      return const AppearanceSettings();
    case ['settings', 'reduce-motion']:
      return const ReduceMotionSettings();
    case ['settings', 'household']:
      return const HouseholdPage();
    case ['settings', 'reminder']:
      return const ReminderSettings();
    case ['settings', 'report']:
      return const ReportOptionsPage();
    case ['settings', 'recovery-key']:
      return const RecoveryKeyPage();
    case ['settings', 'backup']:
      return const BackupPage();
    case ['settings', 'older-notes']:
      return const OlderNotesPage();
    case ['settings', 'claude']:
      return const ClaudeSettingsPage();
    case ['settings', 'tidy-tags']:
      return const TagTidyPage();
    default:
      return const NotFound();
  }
}
