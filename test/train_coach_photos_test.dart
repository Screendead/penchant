// Photos for the coach, where the eye cannot see: what the app takes from
// the platform, what a message with only photos sends and sends again, and
// that deleting one never leaves the coach an entry for a photo that is gone.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/photos/photo_view.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/photos/album_provider.dart';
import 'package:tracker/train/photos/photo_source.dart';
import 'package:tracker/train/photos/photo_store.dart';

import 'fakes.dart';

Uint8List _jpeg([int length = 100]) =>
    Uint8List(length)..setAll(0, <int>[0xFF, 0xD8, 0xFF]);

class _Photos implements PhotoStore {
  final List<String> deleted = <String>[];
  final List<String> sealedElsewhere = <String>[];
  int _next = 0;

  @override
  String newId() => 'p${_next++}';

  @override
  Future<void> add(String uid, String id, Uint8List jpeg) async {}

  @override
  Future<Uint8List?> read(String id) async => sealedElsewhere.contains(id)
      ? throw const UnreadablePhoto()
      : deleted.contains(id)
      ? null
      : _jpeg();

  @override
  Future<void> delete(String id) async => deleted.add(id);
}

class _Coach implements CoachStore {
  _Coach(this.state, {this.refuses = false});

  CoachState state;
  final bool refuses;

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async {
    if (refuses) throw const CoachStateRefused('read_only');
    return state = change(state);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Talk extends CoachTalk {
  _Talk(super.ref, this.asks);

  final List<TurnAsk> asks;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    asks.add(ask);
    return const TalkResult.failed(TalkFailure.timeout);
  }
}

void main() {
  test('a photo outside the contract counts as unread', () {
    Map<String, Object?> photo(Uint8List bytes, {int width = 1500}) =>
        <String, Object?>{'bytes': bytes, 'width': width, 'height': 2000};
    final PhotoPick pick = ChannelPhotoSource.readPick(<String, Object?>{
      'status': 'picked',
      'unread': 1,
      'photos': <Object?>[
        photo(_jpeg(maxPhotoBytes)),
        photo(_jpeg(maxPhotoBytes + 1)),
        photo(_jpeg(), width: 2001),
        photo(Uint8List(100)),
        'not a photo',
      ],
    });
    expect(pick.photos, hasLength(1));
    expect(pick.unread, 5);
    for (final Object? odd in <Object?>[
      null,
      7,
      <String, Object?>{'status': 'new one'},
      <String, Object?>{'status': 'picked', 'photos': 3},
    ]) {
      expect(ChannelPhotoSource.readPick(odd).status, PhotoPickStatus.failed);
    }
  });

  test('photos go without words, and Try again holds the same ones', () async {
    final List<TurnAsk> asks = <TurnAsk>[];
    final ProviderContainer container = ProviderContainer(
      overrides: [
        userProvider.overrideWith((Ref ref) => Stream.value(null)),
        coachTalkProvider.overrideWith((Ref ref) => _Talk(ref, asks)),
        photoStoreProvider.overrideWithValue(_Photos()),
      ],
    );
    addTearDown(container.dispose);
    TestWidgetsFlutterBinding.ensureInitialized();
    container.listen(coachTurnProvider, (_, _) {});
    await container.read(userProvider.future);
    final CoachTurns turns = container.read(coachTurnProvider.notifier);
    expect(await turns.say(''), isNull);
    await turns.say(
      '',
      photos: <PickedPhoto>[
        PickedPhoto(bytes: _jpeg(), width: 10, height: 10),
        PickedPhoto(bytes: _jpeg(), width: 10, height: 10),
      ],
    );
    expect(asks.single.text, isNull);
    expect(asks.single.photos.map((SentPhoto p) => p.doc), <String>[
      'p0',
      'p1',
    ]);
    expect(container.read(coachTurnProvider).failedAsk, same(asks.single));
  });

  for (final bool refuses in <bool>[false, true]) {
    testWidgets(
      refuses
          ? 'a photo whose album entry will not go is kept'
          : 'deleting a photo takes its album entry and its document',
      (WidgetTester tester) async {
        final _Photos photos = _Photos();
        final _Coach coach = _Coach(
          const CoachState().withPhotos(<String>['a', 'b'], DateTime(2026)),
          refuses: refuses,
        );
        late WidgetRef ref;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userProvider.overrideWith(
                (Ref ref) => Stream.value(FakeUser(ownerID)),
              ),
              coachStoreProvider.overrideWithValue(coach),
              photoStoreProvider.overrideWithValue(photos),
            ],
            child: Consumer(
              builder: (_, WidgetRef r, _) {
                ref = r;
                r.watch(userProvider);
                return const SizedBox();
              },
            ),
          ),
        );
        await tester.pump();
        expect(await deleteCoachPhoto(ref, 'a'), !refuses);
        expect(photos.deleted, refuses ? isEmpty : <String>['a']);
        expect(
          coach.state.album.map((AlbumPhoto p) => p.doc),
          refuses ? <String>['a', 'b'] : <String>['b'],
        );
      },
    );
  }

  testWidgets('a photo that will not open is not called deleted, offers no '
      'retry, and opens where it can be deleted', (WidgetTester tester) async {
    final List<int> opened = <int>[];
    final _Photos photos = _Photos()
      ..sealedElsewhere.add('a')
      ..deleted.add('b');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProvider.overrideWith((Ref ref) => Stream.value(null)),
          photoStoreProvider.overrideWithValue(photos),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Material(
            child: PhotoGrid(
              photos: <ShownPhoto>[
                ShownPhoto.kept('a', at: DateTime(2026)),
                ShownPhoto.kept('b', at: DateTime(2026)),
              ],
              onOpen: opened.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(photoUnreadableWords), findsOneWidget);
    expect(find.text(photoDeletedWords), findsOneWidget);
    expect(find.text('Tap to try again'), findsNothing);
    await tester.tap(find.text(photoUnreadableWords));
    await tester.tap(find.text(photoDeletedWords), warnIfMissed: false);
    expect(opened, <int>[0]);
  });
}
