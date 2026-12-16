import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/ask/ask_journal.dart';
import 'package:tracker/ask/ask_page.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/say_it/entry_words_page.dart';
import 'package:tracker/ask/ask_answer.dart';
import 'package:tracker/account/password_prompt.dart';
import 'package:tracker/account_settings.dart';
import 'package:tracker/authenticate.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/backup/backup_service.dart';
import 'package:tracker/crypto/e2ee_enabled.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/ui/join_page.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/insights/photos_source.dart';
import 'package:tracker/insights/places.dart';
import 'package:tracker/insights/places_source.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/main.dart' show generateRoute;
import 'package:tracker/notes/day_note_route.dart';
import 'package:tracker/notes/follow_up.dart';
import 'package:tracker/notes/note_reader.dart';
import 'package:tracker/journal_key/recovery_key_state.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/photos_provider.dart';
import 'package:tracker/providers/places_provider.dart';
import 'package:tracker/providers/sync_status_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/label/label_source.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/food/spend/shop_sheet.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/widgets/strength_field.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/vice_form.dart';
import 'package:tracker/widgets/amount_fields.dart';
import 'package:tracker/widgets/auth_parts.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/day_note_sheet.dart';
import 'package:tracker/widgets/note_panels.dart';
import 'package:tracker/widgets/place_sheet.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/player/player_coach_sheet.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/children_pages.dart';
import 'package:tracker/train/settings/food_pages.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/ui/counts_sheet.dart';
import 'package:tracker/train/food/ui/day_meals.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/food_figures_page.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/train/settings/loads_editor_page.dart';
import 'package:tracker/train/settings/more_pages.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/train_setup.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/widgets/trigger_picker.dart';
import 'package:tracker/widgets/what_was_going_on_sheet.dart';
import 'package:tracker/widgets/urge_note_fields.dart';

import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/mood/mood_note_field.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/diagnostics/console/console_card.dart';
import 'package:tracker/diagnostics/diagnostics_page.dart';

import 'backup_fakes.dart';
import 'fake_account.dart';
import 'fake_intake_store.dart';
import 'fake_sealer.dart';
import 'fake_places.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'train_food_ui_fixtures.dart';
import 'trends_harness.dart';

// Audits every text field against the iOS keyboard: the focused field and
// the surface's primary action must clear it, with no overflow.

class _Screen {
  const _Screen(
    this.name,
    this.size, {
    this.top = 0,
    this.bottom = 0,
    this.side = 0,
    required this.keyboard,
    this.landscape = false,
  });

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final double side;
  final double keyboard;
  final bool landscape;

  double get keyboardTop => size.height - keyboard;
}

const List<_Screen> _screens = <_Screen>[
  _Screen('402x874', Size(402, 874), top: 62, bottom: 34, keyboard: 336),
  _Screen('375x667', Size(375, 667), top: 20, keyboard: 260),
  _Screen(
    'landscape 874x402',
    Size(874, 402),
    side: 62,
    bottom: 21,
    keyboard: 210,
    landscape: true,
  ),
];

const double _dpr = 3;

void _setView(WidgetTester tester, _Screen s) {
  final FakeViewPadding padding = FakeViewPadding(
    top: s.top * _dpr,
    bottom: s.bottom * _dpr,
    left: s.side * _dpr,
    right: s.side * _dpr,
  );
  tester.view
    ..devicePixelRatio = _dpr
    ..physicalSize = s.size * _dpr
    ..padding = padding
    ..viewPadding = padding
    ..viewInsets = FakeViewPadding.zero;
}

void _raiseKeyboard(WidgetTester tester, _Screen s) {
  tester.view
    ..padding = FakeViewPadding(
      top: s.top * _dpr,
      left: s.side * _dpr,
      right: s.side * _dpr,
    )
    ..viewInsets = FakeViewPadding(bottom: s.keyboard * _dpr);
}

Future<void> _settle(WidgetTester tester) async {
  try {
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
  } on FlutterError {
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
}

// As a tap does: focus with a caret, which EditableText needs before it
// scrolls itself clear of a rising keyboard.
Future<void> _focus(WidgetTester tester, Finder editable) async {
  await tester.showKeyboard(editable);
  final EditableTextState state = tester.state<EditableTextState>(editable);
  state.userUpdateTextEditingValue(
    state.textEditingValue.copyWith(
      selection: TextSelection.collapsed(
        offset: state.textEditingValue.text.length,
      ),
    ),
    SelectionChangedCause.tap,
  );
  await tester.pump();
}

// Builds a lazily built child by scrolling each vertical list to it.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  for (final Element e in find.byType(Scrollable).evaluate().toList()) {
    if (target.evaluate().isNotEmpty) return;
    final Scrollable sc = e.widget as Scrollable;
    if (axisDirectionToAxis(sc.axisDirection) != Axis.vertical) continue;
    try {
      await tester.scrollUntilVisible(
        target,
        100,
        scrollable: find.byWidget(sc),
        maxScrolls: 40,
      );
    } on Object {
      // Not in this scrollable.
    }
  }
}

String _fmt(double v) => v.toStringAsFixed(1);

class _Field {
  const _Field(this.name, this.reach);

  final String name;
  // Reveals the field on a freshly opened surface and returns a finder for it.
  final Future<Finder> Function(WidgetTester tester) reach;
}

Finder _editable(Finder field) => find
    .descendant(of: field, matching: find.byType(EditableText), matchRoot: true)
    .first;

Future<Finder> Function(WidgetTester) _plain(Finder field) =>
    (WidgetTester _) async => field;

Future<Finder> Function(WidgetTester) _after(Finder tapFirst, Finder field) =>
    (WidgetTester tester) async {
      await tester.ensureVisible(tapFirst.first);
      await _settle(tester);
      await tester.tap(tapFirst.first);
      await _settle(tester);
      return field;
    };

/// Opens [surface] afresh for each field at each screen size and checks it.
/// Returns one line per failure.
Future<List<String>> _audit(
  WidgetTester tester, {
  required String surface,
  required Future<void> Function(WidgetTester tester) open,
  required List<_Field> fields,
  required Finder action,
  List<_Screen> screens = _screens,
}) async {
  addTearDown(tester.view.reset);
  final List<String> failures = <String>[];
  for (final _Screen s in screens) {
    for (final _Field f in fields) {
      final String where = '$surface / ${f.name} / ${s.name}';
      _setView(tester, s);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await _settle(tester);
      Object? error = tester.takeException();
      if (error != null) {
        failures.add('$where: exception before the keyboard: $error');
      }

      final Finder field;
      try {
        field = await f.reach(tester);
      } on Object catch (e) {
        failures.add('$where: could not reach the field: $e');
        tester.takeException();
        continue;
      }
      await _scrollTo(tester, field);
      if (field.evaluate().isEmpty) {
        failures.add('$where: field not found');
        continue;
      }
      final Finder editable = _editable(field);
      await tester.ensureVisible(editable);
      await _settle(tester);
      await _focus(tester, editable);
      _raiseKeyboard(tester, s);
      await _settle(tester);

      final Rect rect = tester.getRect(editable);
      if (rect.bottom > s.keyboardTop + 0.01) {
        failures.add(
          '$where: field bottom ${_fmt(rect.bottom)} > keyboard top '
          '${_fmt(s.keyboardTop)}',
        );
      }
      if (rect.top < s.top - 0.01) {
        failures.add(
          '$where: field top ${_fmt(rect.top)} < top padding ${_fmt(s.top)}',
        );
      }

      error = tester.takeException();
      if (!s.landscape) {
        if (error != null) {
          failures.add('$where: exception with the keyboard up: $error');
        }
        await _scrollTo(tester, action);
        if (action.evaluate().isEmpty) {
          failures.add('$where: primary action not found');
        } else {
          await tester.ensureVisible(action.first);
          await _settle(tester);
          final Rect a = tester.getRect(action.first);
          if (a.bottom > s.keyboardTop + 0.01) {
            failures.add(
              '$where: action bottom ${_fmt(a.bottom)} > keyboard top '
              '${_fmt(s.keyboardTop)}',
            );
          }
          error = tester.takeException();
          if (error != null) {
            failures.add('$where: exception revealing the action: $error');
          }
        }
      }

      tester.testTextInput.hide();
      tester.view.resetViewInsets();
      await tester.pump();
      tester.takeException();
    }
  }
  return failures;
}

void _report(List<String> failures) {
  if (failures.isNotEmpty) {
    fail('${failures.length} keyboard failures:\n${failures.join('\n')}');
  }
}

final DateTime _now = DateTime(2026, 11, 5, 18, 30);

final Vice _coffee = Vice(
  id: 'coffee',
  name: 'Coffee',
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
  archived: false,
  strength: const HabitStrength.caffeine(caffeineMg: 95),
);

final ViceActivity _entry = fakeActivity('coffee', 3, _now);

Finder get _quantity =>
    find.widgetWithText(TextFormField, AmountFields.quantityLabel);

final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();

List<Override> _entryOverrides() => <Override>[
  ...habitOverrides(<Vice>[_coffee]),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  memoryJournal(),
  userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
  viceActivityProvider.overrideWith((ref, String id) => AsyncData(_entry)),
  viceActivityDayProvider.overrideWith(
    (ref, DateTime day) => const AsyncData(<ViceActivity>[]),
  ),
  viceActivityHistoryProvider.overrideWith(
    (ref, query) => const AsyncData(<ViceActivity>[]),
  ),
];

// A root with a navigator to open routes on, keeping the user loaded as the
// app's root does.
Widget _host(List<Override> overrides, {Widget? home}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    navigatorKey: _navigator,
    theme: appTheme(Brightness.light),
    onGenerateRoute: generateRoute,
    home:
        home ??
        Consumer(
          builder: (BuildContext context, WidgetRef ref, _) {
            ref.watch(userProvider);
            return const Scaffold();
          },
        ),
  ),
);

Future<void> _openRoute(
  WidgetTester tester,
  List<Override> overrides,
  void Function(BuildContext context) show,
) async {
  await tester.pumpWidget(_host(overrides));
  await tester.pump();
  show(_navigator.currentContext!);
  await _settle(tester);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A blinking caret never settles, so each settle would run to its timeout.
    EditableText.debugDeterministicCursor = true;
  });
  tearDown(() => EditableText.debugDeterministicCursor = false);

  testWidgets('amount sheet', (WidgetTester tester) async {
    await withClock(Clock.fixed(_now), () async {
      _report(
        await _audit(
          tester,
          surface: 'amount sheet',
          open: (WidgetTester t) => _openRoute(
            t,
            _entryOverrides(),
            (BuildContext c) =>
                RecordNewActivityDialog.show(c, initialViceID: _coffee.id),
          ),
          fields: <_Field>[
            _Field('quantity', _plain(_quantity)),
            _Field('strength', _plain(find.byKey(StrengthField.fieldKey))),
            _Field('note', _plain(find.byKey(NoteField.fieldKey))),
          ],
          action: find.byKey(RecordNewActivityDialog.submitKey),
        ),
      );
    });
  });

  testWidgets('entry editor', (WidgetTester tester) async {
    await withClock(Clock.fixed(_now), () async {
      _report(
        await _audit(
          tester,
          surface: 'entry editor',
          open: (WidgetTester t) => _openRoute(
            t,
            _entryOverrides(),
            (BuildContext c) => Navigator.of(c).push(
              ViceActivityEditorPage.route(
                const RouteSettings(),
                ViceActivityEditorPage(
                  viceID: _coffee.id,
                  activityID: _entry.id,
                ),
              ),
            ),
          ),
          fields: <_Field>[
            _Field('quantity', _plain(_quantity)),
            _Field('strength', _plain(find.byKey(StrengthField.fieldKey))),
            _Field('note', _plain(find.byKey(NoteField.fieldKey))),
          ],
          action: find.byKey(ViceActivityEditorPage.saveKey),
        ),
      );
    });
  });

  testWidgets('trigger picker', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'trigger picker',
        open: (WidgetTester t) => _openRoute(
          t,
          _entryOverrides(),
          (BuildContext c) => showTriggerPicker(
            c,
            viceID: _coffee.id,
            viceName: _coffee.name,
            initial: const <String>[],
          ),
        ),
        fields: <_Field>[
          _Field(
            'tag search',
            _plain(find.widgetWithText(TextField, TriggerChoices.searchHint)),
          ),
          _Field(
            'tag search in an area',
            _after(
              find.text(triggerTree.first.label),
              find.widgetWithText(TextField, TriggerChoices.searchHint),
            ),
          ),
        ],
        action: find.text('Done'),
      ),
    );
  });

  testWidgets('what was going on panels', (WidgetTester tester) async {
    Future<Finder> Function(WidgetTester) onTags(Finder tap, Finder field) =>
        (WidgetTester t) async {
          await (_after(find.byKey(WhatWasGoingOnSheet.nextKey), field))(t);
          return (_after(tap, field))(t);
        };
    _report(
      await _audit(
        tester,
        surface: 'what was going on panels',
        open: (WidgetTester t) => _openRoute(
          t,
          _entryOverrides(),
          (BuildContext c) => showWhatWasGoingOn(
            c,
            viceID: _coffee.id,
            viceName: _coffee.name,
            onUndoLog: () {},
          ),
        ),
        fields: <_Field>[
          _Field('note', _plain(find.byKey(NoteField.fieldKey))),
          _Field(
            'tag search',
            _after(
              find.byKey(WhatWasGoingOnSheet.nextKey),
              find.widgetWithText(TextField, TriggerChoices.searchHint),
            ),
          ),
          _Field(
            'tag search in an area',
            onTags(
              find.text(triggerTree.first.label),
              find.widgetWithText(TextField, TriggerChoices.searchHint),
            ),
          ),
        ],
        action: find.byKey(WhatWasGoingOnSheet.nextKey),
      ),
    );
  });

  testWidgets('follow-up question panel', (WidgetTester tester) async {
    const String text = 'Went straight to the pub with Sam';
    _report(
      await _audit(
        tester,
        surface: 'follow-up question panel',
        open: (WidgetTester t) => _openRoute(
          t,
          <Override>[
            ..._entryOverrides(),
            noteReaderProvider.overrideWithValue(
              _QuestionReader((
                question: 'Was that already the plan this morning?',
                quote: 'straight to the pub',
              )),
            ),
          ],
          (BuildContext c) => showWhatWasGoingOn(
            c,
            viceID: _coffee.id,
            viceName: _coffee.name,
            onUndoLog: () {},
          ),
        ),
        fields: <_Field>[
          _Field('answer', (WidgetTester t) async {
            await t.enterText(find.byKey(NoteField.fieldKey), text);
            await (_after(
              find.byKey(NotePanels.nextKey),
              find.byKey(NotePanels.answerKey),
            ))(t);
            return (_after(
              find.byKey(NotePanels.nextKey),
              find.byKey(NotePanels.answerKey),
            ))(t);
          }),
        ],
        action: find.byKey(NotePanels.nextKey),
      ),
    );
  });

  testWidgets('day note sheet', (WidgetTester tester) async {
    Future<Finder> Function(WidgetTester) onTags(Finder tap, Finder field) =>
        (WidgetTester t) async {
          await t.enterText(find.byKey(DayNoteSheet.fieldKey), 'A long day');
          await (_after(find.byKey(NotePanels.nextKey), field))(t);
          return (_after(tap, field))(t);
        };
    _report(
      await _audit(
        tester,
        surface: 'day note sheet',
        open: (WidgetTester t) => _openRoute(
          t,
          _entryOverrides(),
          (BuildContext c) => Navigator.of(c).pushNamed(dayNoteRoute(_now)),
        ),
        fields: <_Field>[
          _Field('text', _plain(find.byKey(DayNoteSheet.fieldKey))),
          _Field(
            'tag search in an area',
            onTags(
              find.text(triggerTree.first.label),
              find.widgetWithText(TextField, TriggerChoices.searchHint),
            ),
          ),
        ],
        action: find.byKey(NotePanels.doneKey),
      ),
    );
  });

  testWidgets('a mood log\'s note, and the journal\'s search', (
    WidgetTester tester,
  ) async {
    final Mood noted = Mood(
      id: 'm1',
      ownerID: ownerID,
      createdAt: Timestamp.fromDate(_now.subtract(const Duration(hours: 2))),
      content: const MoodLog(
        feelings: <MoodFeeling>[
          MoodFeeling(family: 'fear', strength: 3, word: 'anxious'),
        ],
        about: <String>['work'],
        note: 'The deadline moved again.',
      ),
    );
    List<Override> overrides() => <Override>[
      ..._entryOverrides(),
      moodRecordsProvider.overrideWith(
        (Ref ref, MoodWindow w) => AsyncData<List<Mood>>(<Mood>[noted]),
      ),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      MoodPreview.enabledKey: true,
    });
    await withClock(Clock.fixed(_now), () async {
      _report(<String>[
        ...await _audit(
          tester,
          surface: 'the mood wheel',
          open: (WidgetTester t) =>
              _openRoute(t, overrides(), (BuildContext c) => showMoodSheet(c)),
          fields: <_Field>[
            _Field('note', _plain(find.byKey(MoodNoteField.fieldKey))),
          ],
          action: find.byKey(MoodSheet.doneKey),
        ),
        ...await _audit(
          tester,
          surface: 'a mood log',
          open: (WidgetTester t) => _openRoute(
            t,
            overrides(),
            (BuildContext c) => MoodLogSheet.show(c, noted),
          ),
          fields: <_Field>[
            _Field('note', _plain(find.byKey(MoodNoteField.fieldKey))),
          ],
          action: find.byKey(MoodLogSheet.saveKey),
        ),
        ...await _audit(
          tester,
          surface: 'the mood journal',
          open: (WidgetTester t) => _openRoute(
            t,
            overrides(),
            (BuildContext c) => MoodJournalPage.open(c),
          ),
          fields: <_Field>[
            _Field('search', _plain(find.byKey(MoodJournalPage.searchKey))),
          ],
          action: find.text('The deadline moved again.'),
        ),
      ]);
    });
  });

  testWidgets('place sheet', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'place sheet',
        open: (WidgetTester t) => _openRoute(
          t,
          <Override>[
            placesSourceProvider.overrideWithValue(
              FakePlaces(PlacesAccess.always),
            ),
            photosSourceProvider.overrideWithValue(
              FakePhotos(PhotosAccess.notDetermined),
            ),
          ],
          (BuildContext c) => showPlaceSheet(
            c,
            place: const Place(
              id: 3,
              latitude: 51.5,
              longitude: -0.1,
              visits: 4,
            ),
            stays: <PlaceStay>[
              PlaceStay(3, DateTime(2026, 3, 2, 9), DateTime(2026, 3, 2, 17)),
            ],
          ),
        ),
        fields: <_Field>[_Field('name', _plain(find.byType(TextField)))],
        action: find.widgetWithText(FilledButton, 'Save'),
      ),
    );
  });

  testWidgets('habit form', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'habit form',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
            ], home: const ViceForm()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field(
            'name',
            _plain(find.widgetWithText(TextFormField, 'Habit Name')),
          ),
          _Field('unit label', _plain(find.byKey(ViceForm.unitLabelKey))),
          _Field('singular', (WidgetTester t) async {
            await t.ensureVisible(find.byKey(ViceForm.unitLabelKey));
            await t.enterText(find.byKey(ViceForm.unitLabelKey), 'glasses');
            await _settle(t);
            return find.byKey(ViceForm.unitSingularKey);
          }),
          _Field('price', _plain(find.byKey(ViceForm.costKey))),
          _Field(
            'line amount',
            _after(find.text('A day'), find.byKey(ViceForm.lineAmountKey)),
          ),
          _Field(
            'serving size',
            _after(
              find.text(ViceForm.alcoholLabel),
              find.byKey(ViceForm.servingKey),
            ),
          ),
          _Field(
            'strength',
            _after(
              find.text(ViceForm.alcoholLabel),
              find.byKey(ViceForm.abvKey),
            ),
          ),
          _Field(
            'caffeine',
            _after(
              find.text(ViceForm.caffeineLabel),
              find.byKey(ViceForm.caffeineKey),
            ),
          ),
        ],
        action: find.widgetWithText(TextButton, 'Save'),
      ),
    );
  });

  testWidgets('ask your journal', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'ask your journal',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              ...habitOverrides(<Vice>[_coffee]),
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              offlineProvider.overrideWith((ref) => Stream.value(false)),
              askJournalProvider.overrideWithValue(_NeverAsk()),
            ], home: const AskPage()),
          );
          await t.pump();
        },
        fields: <_Field>[_Field('question', _plain(find.byType(TextField)))],
        action: find.widgetWithText(FilledButton, AskPage.ask),
      ),
    );
  });

  testWidgets('diagnostics console', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'diagnostics console',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
            ], home: const DiagnosticsPage()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('probe', _plain(find.byKey(ConsoleCard.fieldKey))),
        ],
        action: find.text(ConsoleCard.run),
      ),
    );
  });

  testWidgets('train plan settings', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'train plan settings',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              offlineProvider.overrideWith((ref) => Stream.value(false)),
              trainingProfileProvider.overrideWithValue(
                AsyncData<TrainingProfile?>(
                  TrainingProfile(
                    weekSetAt: DateTime(2026, 12),
                    startWeek: 1,
                    startedOn: DateTime(2026, 12),
                    birthYear: 1996,
                  ),
                ),
              ),
              sessionLogsProvider.overrideWithValue(
                const AsyncData<List<SessionLog>>(<SessionLog>[]),
              ),
              claudeAllowedProvider.overrideWithValue(true),
              coachStateProvider.overrideWithValue(
                const AsyncData<CoachState?>(null),
              ),
            ], home: const TrainAboutPage()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('year of birth', _plain(find.byType(TextField).first)),
          _Field('weight', _plain(find.byType(TextField).last)),
        ],
        action: find.widgetWithText(TrainButton, TrainAboutPage.save),
      ),
    );
  });

  testWidgets('the weekly food budget', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'the weekly food budget',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              trainingProfileProvider.overrideWithValue(
                AsyncData<TrainingProfile?>(
                  TrainingProfile(
                    weekSetAt: DateTime(2026, 12),
                    startedOn: DateTime(2026, 12),
                    birthYear: 1996,
                  ),
                ),
              ),
            ], home: const FoodBudgetPage()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field(
            'amount',
            _plain(find.byKey(const ValueKey<String>('food-budget-amount'))),
          ),
        ],
        action: find.widgetWithText(TrainButton, FoodSettingsWords.save),
      ),
    );
  });

  testWidgets('a child you cook for', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'a child you cook for',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
            ], home: const ChildEditPage()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('name', _plain(find.byKey(ChildEditPage.nameField))),
        ],
        action: find.byKey(ChildEditPage.saveButton),
      ),
    );
  });

  testWidgets('a weigh-in', (WidgetTester tester) async {
    final Finder tape = find.byType(Switch);
    _report(
      await _audit(
        tester,
        surface: 'a weigh-in',
        open: (WidgetTester t) => _openRoute(t, <Override>[
          userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
          weighInsProvider.overrideWithValue(
            const AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[]),
          ),
          coachStateProvider.overrideWithValue(
            AsyncData<CoachState?>(
              CoachState(
                intake: IntakeState(
                  answers: <String, IntakeAnswer>{
                    sexId: IntakeAnswer(
                      at: DateTime(2026, 12),
                      choices: const <String>[sexFemale],
                    ),
                  },
                ),
              ),
            ),
          ),
        ], (BuildContext c) => showWeighInSheet(c)),
        fields: <_Field>[
          _Field(
            'weight',
            _plain(find.byKey(const ValueKey<String>('weigh-in-kg'))),
          ),
          for (final String t in <String>['waist', 'hips', 'neck'])
            _Field(
              t,
              _after(tape, find.byKey(ValueKey<String>('weigh-in-$t'))),
            ),
        ],
        action: find.widgetWithText(TrainButton, WeighInWords.save),
      ),
    );
  });

  testWidgets('a food shop', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'a food shop',
        open: (WidgetTester t) => _openRoute(t, <Override>[
          userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
          foodSpendProvider.overrideWithValue(
            const AsyncData<List<LoggedFoodSpend>>(<LoggedFoodSpend>[]),
          ),
          labelSourceProvider.overrideWithValue(null),
        ], (BuildContext c) => showShopSheet(c)),
        fields: <_Field>[
          for (final String f in <String>['total', 'name', 'note'])
            _Field(f, _plain(find.byKey(ValueKey<String>('shop-$f')))),
        ],
        action: find.widgetWithText(TrainButton, ShopWords.save),
      ),
    );
  });

  testWidgets('train first run', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'train first run',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              offlineProvider.overrideWith((ref) => Stream.value(false)),
              claudeAllowedProvider.overrideWithValue(true),
              coachStateProvider.overrideWithValue(
                const AsyncData<CoachState?>(null),
              ),
            ], home: const TrainFirstRun()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('year of birth', _plain(find.byType(TextField))),
        ],
        action: find.widgetWithText(TrainButton, TrainFirstRun.next),
      ),
    );
  });

  testWidgets('a weight the loads editor does not list', (
    WidgetTester tester,
  ) async {
    _report(
      await _audit(
        tester,
        surface: 'a weight the loads editor does not list',
        open: (WidgetTester t) => _openRoute(
          t,
          <Override>[],
          (BuildContext c) => askForWeight(
            c,
            title: LoadsEditorPage.otherPlate,
            label: LoadsEditorPage.plateLabel,
            pounds: false,
            refuse: (double _) => null,
          ),
        ),
        fields: <_Field>[_Field('weight', _plain(find.byType(TextField)))],
        action: find.widgetWithText(TrainButton, 'Add'),
      ),
    );
  });

  testWidgets('what was eaten', (WidgetTester tester) async {
    Future<void> food(WidgetTester t, Widget home) async {
      await t.pumpWidget(
        _host(<Override>[
          ...foodOverrides(
            log: <LoggedMeal>[breakfast],
            state: CoachState(foods: foods),
          ),
          ...habitOverrides(<Vice>[_coffee]),
        ], home: home),
      );
      await t.pump();
    }

    final List<String> failures = <String>[
      ...await withClock(
        Clock.fixed(foodNow),
        () => _audit(
          tester,
          surface: 'the amount of a food eaten',
          open: (WidgetTester t) async {
            await food(t, const FoodPage());
            await _settle(t);
            for (final String words in <String>[
              'Porridge with skyr',
              '150 g Skyr, plain',
            ]) {
              await t.ensureVisible(find.text(words));
              await _settle(t);
              await t.tap(find.text(words));
              await _settle(t);
            }
          },
          fields: <_Field>[_Field('amount', _plain(find.byType(TextField)))],
          action: find.widgetWithText(TrainButton, AmountSheet.save),
        ),
      ),
      ...await _audit(
        tester,
        surface: 'a saved food’s figures',
        open: (WidgetTester t) => food(t, FoodFiguresPage(food: skyr)),
        fields: <_Field>[
          _Field('energy', _plain(find.byType(TextField).first)),
          _Field('pack', _plain(find.byType(TextField).last)),
        ],
        action: find.widgetWithText(TrainButton, FoodFiguresPage.save),
      ),
      ...await _audit(
        tester,
        surface: 'saved foods search',
        open: (WidgetTester t) => food(t, const FoodPage(tab: FoodTab.foods)),
        fields: <_Field>[_Field('search', _plain(find.byType(TextField)))],
        action: find.text(skyr.name),
      ),
      ...await _audit(
        tester,
        surface: 'a food to log, searched for',
        open: (WidgetTester t) => food(
          t,
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FoodSheetView(
                foods: <FoodChoice>[
                  for (int i = 0; i <= FoodList.searchFrom; i++)
                    FoodChoice(
                      name: 'Food $i',
                      amount: '100 g',
                      figures: '',
                      onTap: () {},
                    ),
                ],
              ),
            ),
          ),
        ),
        fields: <_Field>[_Field('search', _plain(find.byType(TextField)))],
        action: find.text('Food 0'),
      ),
      ...await _audit(
        tester,
        surface: 'how much of a food is one',
        open: (WidgetTester t) async {
          await food(t, const Scaffold());
          askCounts(
            _navigator.currentContext!,
            skyr,
            tapped: _coffee.id,
          ).ignore();
          await _settle(t);
        },
        fields: <_Field>[
          _Field('size', _plain(find.byKey(CountsSheet.sizeKey))),
        ],
        action: find.text(CountsSheet.save),
      ),
    ];
    _report(failures);
  });

  testWidgets('brief your coach', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'brief your coach',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              ...FakeIntakeStore().overrides,
              trainingProfileProvider.overrideWithValue(
                const AsyncData<TrainingProfile?>(null),
              ),
            ], home: const IntakePage()),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('long answer', _plain(find.byType(TextField).first)),
          _Field('short answer', _plain(find.byType(TextField).last)),
        ],
        action: find.widgetWithText(FilledButton, IntakePage.next),
      ),
    );
  });

  testWidgets('your coach, inside a session', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'your coach, inside a session',
        open: (WidgetTester t) => _openRoute(
          t,
          <Override>[
            coachSpeechProvider.overrideWithValue(null),
            coachMessagesProvider.overrideWithValue(
              const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
            ),
          ],
          (BuildContext c) =>
              PlayerCoachSheet.show(c, live: _NoLive(), since: DateTime(2026)),
        ),
        fields: <_Field>[_Field('message', _plain(find.byType(TextField)))],
        action: find.byTooltip(CoachChatPage.send),
      ),
    );
  });

  testWidgets('restore a backup (recovery key)', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'restore a backup (recovery key)',
        open: (WidgetTester t) async {
          final Uint8List bytes = (await t.runAsync(sampleBackup))!;
          await t.pumpWidget(
            _host(<Override>[
              accountProvider.overrideWithValue(FakeAccount()),
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              e2eeEnabledProvider.overrideWithValue(true),
              sealerProvider.overrideWithValue(FakeSealer()),
              backupFilesProvider.overrideWithValue(_OneBackup(bytes)),
            ], home: const RestorePage()),
          );
          await t.pump();
          await t.tap(find.widgetWithText(FilledButton, BackupCopy.choose));
          await t.pump();
          await t.pump();
        },
        fields: <_Field>[
          _Field('recovery key', _plain(find.byKey(RestorePage.keyField))),
        ],
        action: find.widgetWithText(FilledButton, BackupCopy.openBackup),
      ),
    );
  });

  for (final EntryMode mode in EntryMode.values) {
    testWidgets('read entries from words (${mode.name})', (
      WidgetTester tester,
    ) async {
      _report(
        await _audit(
          tester,
          surface: 'read entries from words (${mode.name})',
          open: (WidgetTester t) async {
            await t.pumpWidget(
              _host(<Override>[
                ...habitOverrides(<Vice>[_coffee]),
                userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
                entryReaderProvider.overrideWith(
                  (Ref ref, EntryMode m) => _NeverRead(),
                ),
              ], home: EntryWordsPage(mode: mode)),
            );
            await t.pump();
          },
          fields: <_Field>[
            _Field(
              'words',
              _plain(find.byKey(const ValueKey<String>('entry-words-field'))),
            ),
          ],
          action: find.widgetWithText(FilledButton, EntryWordsPage.read),
        ),
      );
    });
  }

  Future<void> openAuth(WidgetTester t) async {
    await t.pumpWidget(
      _host(<Override>[
        accountProvider.overrideWithValue(FakeAccount()),
      ], home: const Authenticate()),
    );
  }

  Finder authField(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('sign in', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'sign in',
        open: openAuth,
        fields: <_Field>[
          _Field('email', _plain(authField('Email'))),
          _Field('password', _plain(authField('Password'))),
        ],
        action: find.byType(AuthPrimaryButton),
      ),
    );
  });

  testWidgets('register', (WidgetTester tester) async {
    Future<Finder> Function(WidgetTester) inRegister(String label) =>
        _after(find.byKey(Authenticate.registerTab), authField(label));
    _report(
      await _audit(
        tester,
        surface: 'register',
        open: openAuth,
        fields: <_Field>[
          _Field('email', inRegister('Email')),
          _Field('password', inRegister('Password')),
          _Field('confirm password', inRegister('Confirm password')),
        ],
        action: find.byType(AuthPrimaryButton),
      ),
    );
  });

  testWidgets('reset password dialog', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'reset password dialog',
        open: openAuth,
        fields: <_Field>[
          _Field(
            'email',
            _after(
              find.text(AccountCopy.forgotPassword),
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(TextFormField),
              ),
            ),
          ),
        ],
        action: find.text(AccountCopy.resetSend),
      ),
    );
  });

  Future<void> openAccount(WidgetTester t, {bool guest = false}) async {
    final User user = FakeUser(
      ownerID,
      email: guest ? null : 'sam@example.com',
      isAnonymous: guest,
    );
    await t.pumpWidget(
      _host(<Override>[
        accountProvider.overrideWithValue(FakeAccount()..isGuest = guest),
        exportShareProvider.overrideWithValue(FakeExportShare()),
        userProvider.overrideWith((ref) => Stream.value(user)),
        userProfileProvider.overrideWith((ref) => Stream.value(user)),
      ], home: const AccountSettings()),
    );
    await t.pump();
  }

  testWidgets('account settings', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'account settings',
        open: openAccount,
        fields: <_Field>[
          for (final String label in <String>[
            'Display Name',
            'Email',
            'Photo URL',
          ])
            _Field(label, _plain(authField(label))),
        ],
        action: find.text('Update Profile'),
      ),
    );
  });

  testWidgets('account settings, guest', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'account settings (guest)',
        open: (WidgetTester t) => openAccount(t, guest: true),
        fields: <_Field>[
          for (final String label in <String>[
            'Email',
            'Password',
            'Confirm password',
          ])
            _Field(label, _plain(authField(label))),
        ],
        action: find.text(AccountCopy.linkAction),
      ),
    );
  });

  testWidgets('password prompt', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'password prompt',
        open: (WidgetTester t) => _openRoute(
          t,
          <Override>[],
          (BuildContext c) =>
              promptForPassword(c, message: 'Confirm it is you', action: 'Go'),
        ),
        fields: <_Field>[
          _Field(
            'password',
            _plain(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(TextField),
              ),
            ),
          ),
        ],
        action: find.widgetWithText(TextButton, 'Go'),
      ),
    );
  });

  final String formatted = RecoveryKey.format(RecoveryKey.generate(Random(11)));

  Widget recoveryApp(List<Override> overrides, Widget home) => ProviderScope(
    overrides: <Override>[
      e2eeEnabledProvider.overrideWithValue(true),
      userProvider.overrideWith((ref) => Stream<User?>.value(FakeUser('u'))),
      ...overrides,
    ],
    child: MaterialApp(
      theme: appTheme(Brightness.light),
      routes: <String, WidgetBuilder>{
        RecoveryKeyPage.route: (_) => const RecoveryKeyPage(),
      },
      builder: (BuildContext context, Widget? child) =>
          RecoveryKeyGate(child: child!),
      home: home,
    ),
  );

  testWidgets('recovery key confirm step', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'recovery key confirm',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            recoveryApp(
              <Override>[
                recoveryKeyStatusProvider.overrideWithValue(
                  RecoveryKeyStatus(
                    formatted: formatted,
                    keyCreatedAt: DateTime(2026, 11, 1),
                  ),
                ),
                recoveryKeyActionsProvider.overrideWithValue(_NoActions()),
              ],
              Builder(
                builder: (BuildContext context) => Scaffold(
                  body: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(RecoveryKeyPage.route),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          );
          await t.tap(find.text('open'));
          await _settle(t);
        },
        fields: <_Field>[
          _Field(
            'confirm',
            _after(
              find.text(RecoveryKeyCopy.savedIt),
              find.byKey(RecoveryKeyPage.confirmField),
            ),
          ),
        ],
        action: find.text(RecoveryKeyCopy.confirm),
      ),
    );
  });

  testWidgets('recovery key entry', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'recovery key entry',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            recoveryApp(<Override>[
              journalNeedsRecoveryKeyProvider.overrideWithValue(true),
              recoveryKeyActionsProvider.overrideWithValue(_NoActions()),
              accountProvider.overrideWithValue(FakeAccount()),
            ], const Text('journal')),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('key', _plain(find.byKey(RecoveryKeyEntryPage.field))),
        ],
        action: find.text(RecoveryKeyCopy.unlock),
      ),
    );
  });

  testWidgets('household code entry', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'household code entry',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                userProvider.overrideWith(
                  (ref) => Stream<User?>.value(FakeUser('u')),
                ),
              ],
              child: MaterialApp(
                theme: appTheme(Brightness.light),
                home: const JoinPage(),
              ),
            ),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('code', _plain(find.byKey(JoinPage.codeField))),
        ],
        action: find.text(HouseholdCopy.continueLabel),
      ),
    );
  });

  testWidgets('household name', (WidgetTester tester) async {
    _report(
      await _audit(
        tester,
        surface: 'household name',
        open: (WidgetTester t) async {
          await t.pumpWidget(
            _host(<Override>[
              userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
              trainingProfileProvider.overrideWithValue(
                AsyncData<TrainingProfile?>(
                  TrainingProfile(
                    weekSetAt: DateTime(2026, 12),
                    startedOn: DateTime(2026, 12),
                    birthYear: 1996,
                  ),
                ),
              ),
            ], home: const SharePage(pairing: true)),
          );
          await t.pump();
        },
        fields: <_Field>[
          _Field('name', _plain(find.byKey(SharePage.nameField))),
        ],
        action: find.byKey(SharePage.doneButton),
      ),
    );
  });

  testWidgets("Today's dial stays put under the amount sheet's keyboard", (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      final List<String> moved = <String>[];
      addTearDown(tester.view.reset);
      for (final _Screen s in _screens) {
        _setView(tester, s);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              ..._entryOverrides()
                  .skip(habitOverrides(const <Vice>[]).length)
                  .take(4),
              viceActivityHistoryProvider.overrideWith(
                (ref, query) => const AsyncData(<ViceActivity>[]),
              ),
              offlineProvider.overrideWith((ref) => Stream.value(false)),
              pendingWritesWaiterProvider.overrideWithValue(() async {}),
              ...trendsOverrides(<Vice>[
                _coffee,
              ], (_) => const AsyncData<List<ViceActivity>>(<ViceActivity>[])),
            ],
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: const Homepage(),
            ),
          ),
        );
        await _settle(tester);
        RecordNewActivityDialog.show(
          tester.element(find.byType(DayDial)),
          initialViceID: _coffee.id,
        );
        await _settle(tester);
        final Rect before = tester.getRect(
          find.byType(DayDial, skipOffstage: false),
        );
        await _focus(tester, _editable(_quantity));
        _raiseKeyboard(tester, s);
        await _settle(tester);
        final Rect after = tester.getRect(
          find.byType(DayDial, skipOffstage: false),
        );
        tester.takeException();
        if (before != after) {
          moved.add('${s.name}: dial $before -> $after');
        }
        tester.testTextInput.hide();
        tester.view.resetViewInsets();
        await tester.pump();
      }
      _report(moved);
    });
  });
}

class _NoActions implements RecoveryKeyActions {
  @override
  Future<void> markSaved() async {}

  @override
  Future<void> dismissCard() async {}

  @override
  Future<UnlockOutcome> unlock(Uint8List recoveryKey) async =>
      const UnlockOpened();

  @override
  Future<void> startNewJournal() async {}
}

class _QuestionReader implements QuestioningNoteReader {
  _QuestionReader(this.asked);

  final NoteQuestion asked;

  @override
  Stream<ReadTag> read(String note) => const Stream<ReadTag>.empty();

  @override
  Future<NoteQuestion?> question(String note) async => asked;
}

class _NeverRead implements EntryReader {
  @override
  Future<ReadEntries> read(
    EntryMode mode,
    String text, {
    required DateTime now,
    required List<DateTime> days,
    required List<({int id, Vice vice})> habits,
  }) async => (entries: const <DraftEntry>[], dropped: 0);
}

class _NeverAsk implements AskJournal {
  @override
  Future<AskAnswer> ask(
    String question, {
    required List<({int id, Vice vice})> habits,
    required DateTime today,
    List<AskTurn> history = const <AskTurn>[],
  }) async =>
      const AskAnswer(kind: AskKind.cannotAnswer, reason: AskReason.unclear);
}

class _OneBackup implements BackupFiles {
  _OneBackup(this.bytes);

  final Uint8List bytes;

  @override
  Future<Uint8List?> pick() async => bytes;

  @override
  Future<bool> save(Uint8List bytes, String name) async => true;
}

class _NoLive implements LiveTurn {
  @override
  SessionPlan get plan => const SessionPlan(
    key: 'k',
    kind: SessionKind.strength,
    title: 'A',
    minutes: 5,
  );

  @override
  Map<String, Object?>? toJson(String ref) => null;

  @override
  ActionOutcome apply(CoachAction action, CoachMenu menu) =>
      ActionOutcome(type: action.type, applied: false, reason: 'ended');
}
