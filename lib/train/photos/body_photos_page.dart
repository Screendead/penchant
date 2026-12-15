import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/photos/album_provider.dart';
import 'package:tracker/train/photos/photo_view.dart';
import 'package:tracker/train/photos/photo_viewer.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The day in short, with the year when it is not [today]'s.
String _dayWords(DateTime at, DateTime today) =>
    at.year == today.year ? formatShortDay(at) : formatDate(at);

/// How long lies between two photos: "12 weeks apart".
String apartWords(DateTime a, DateTime b) {
  final int days = daysBetween(startOfDay(a), startOfDay(b)).abs();
  if (days == 0) return 'The same day';
  if (days < 14) return '$days ${days == 1 ? 'day' : 'days'} apart';
  return '${days ~/ 7} weeks apart';
}

/// The photos of the person's body from their chats with the coach, oldest
/// first, two at a time side by side. It shows; it never scores.
class BodyPhotosPage extends ConsumerStatefulWidget {
  const BodyPhotosPage({super.key, required this.today});

  static const String route = '/train/photos';
  static const String title = 'Progress photos';

  final DateTime today;

  @override
  ConsumerState<BodyPhotosPage> createState() => _BodyPhotosPageState();
}

class _BodyPhotosPageState extends ConsumerState<BodyPhotosPage> {
  /// The document in each pane; null for the first and the latest.
  final List<String?> _chosen = <String?>[null, null];

  /// The pane the next tap below fills.
  int _filling = 0;

  @override
  Widget build(BuildContext context) {
    final List<AlbumPhoto> photos = ref.watch(bodyPhotosProvider);
    if (photos.isEmpty) {
      return TrainRoute(
        title: BodyPhotosPage.title,
        children: <Widget>[
          TrainEmpty(
            art: InkArt.photo,
            hue: TrainColors.of(context).tide,
            title: 'No progress photos',
            body:
                'Send your coach a photo of yourself and it shows here, to '
                'set beside the next one.',
          ),
        ],
      );
    }
    if (photos.length == 1) {
      return TrainRoute(
        title: BodyPhotosPage.title,
        children: <Widget>[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: _Pane(
                photo: photos.single,
                words: _dayWords(photos.single.at, widget.today),
                onOpen: () => _open(photos, photos.single),
              ),
            ),
          ),
          const SizedBox(height: DialSpace.m),
          const TrainNotice(
            icon: TrainIcon(TrainGlyph.photo),
            title: 'One so far',
            body:
                'Send your coach another in a few weeks, in the same light '
                'and pose, and the two show side by side.',
          ),
        ],
      );
    }

    AlbumPhoto pick(int pane) {
      for (final AlbumPhoto p in photos) {
        if (p.doc == _chosen[pane]) return p;
      }
      return pane == 0 ? photos.first : photos.last;
    }

    final List<AlbumPhoto> pair = <AlbumPhoto>[pick(0), pick(1)];
    final TextStyle small = DialTypeScale.bodyS.copyWith(
      color: DialColors.of(context).muted,
    );
    return TrainRoute(
      title: BodyPhotosPage.title,
      maxWidth: trainIsWide(context) ? 1040 : 640,
      children: <Widget>[
        TrainColumns(
          main: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final int i in const <int>[0, 1]) ...<Widget>[
                  if (i == 1) const SizedBox(width: DialSpace.xs),
                  Expanded(
                    child: _Pane(
                      photo: pair[i],
                      words: _dayWords(pair[i].at, widget.today),
                      onOpen: () => _open(photos, pair[i]),
                      filling: _filling == i,
                      onFill: () => setState(() => _filling = i),
                      side: i == 0 ? 'left' : 'right',
                    ),
                  ),
                ],
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: DialSpace.xs),
              child: Text(
                apartWords(pair[0].at, pair[1].at),
                textAlign: TextAlign.center,
                style: small,
              ),
            ),
            const SizedBox(height: DialSpace.l),
          ],
          side: <Widget>[
            TrainSectionLabel(
              _filling == 0
                  ? 'Choose the photo on the left'
                  : 'Choose the photo on the right',
            ),
            _Shelf(
              photos: photos,
              today: widget.today,
              shown: pair[_filling].doc,
              onTap: (AlbumPhoto p) =>
                  setState(() => _chosen[_filling] = p.doc),
            ),
          ],
        ),
      ],
    );
  }

  void _open(List<AlbumPhoto> photos, AlbumPhoto photo) =>
      PhotoViewer.open(context, <ShownPhoto>[
        for (final AlbumPhoto p in photos) ShownPhoto.kept(p.doc, at: p.at),
      ], first: photos.indexOf(photo));
}

/// One side of the comparison: the photo, which opens, and its day, which
/// picks this side to change.
class _Pane extends StatelessWidget {
  const _Pane({
    required this.photo,
    required this.words,
    required this.onOpen,
    this.filling = false,
    this.onFill,
    this.side,
  });

  final AlbumPhoto photo;
  final String words;
  final VoidCallback onOpen;
  final bool filling;
  final VoidCallback? onFill;
  final String? side;

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onFill = this.onFill;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          image: true,
          label: 'Progress photo, $words',
          excludeSemantics: true,
          onTap: onOpen,
          child: GestureDetector(
            onTap: onOpen,
            child: ClipRRect(
              borderRadius: skinRadius(context, DialRadius.tile),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: CoachPhoto(ShownPhoto.kept(photo.doc, at: photo.at)),
              ),
            ),
          ),
        ),
        const SizedBox(height: DialSpace.xs),
        if (onFill == null)
          Text(
            words,
            textAlign: TextAlign.center,
            style: DialTypeScale.label.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          )
        else
          Semantics(
            hint: 'Change the photo on the $side',
            child: Center(
              child: TrainChoiceChips<int>(
                even: true,
                options: <(int, String)>[(0, words)],
                selected: <int>{if (filling) 0},
                onTap: (_) => onFill(),
              ),
            ),
          ),
      ],
    );
  }
}

/// Every photo by date, small, the one in the side being changed ringed.
class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.photos,
    required this.today,
    required this.shown,
    required this.onTap,
  });

  final List<AlbumPhoto> photos;
  final DateTime today;
  final String shown;
  final ValueChanged<AlbumPhoto> onTap;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainColors train = TrainColors.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        const double gap = DialSpace.xs;
        final double scale = MediaQuery.textScalerOf(context).scale(1);
        final int across = (box.maxWidth / (84 * scale.clamp(1, 1.8)))
            .floor()
            .clamp(2, 6);
        final double side = (box.maxWidth - gap * (across - 1)) / across;
        return Wrap(
          spacing: gap,
          runSpacing: DialSpace.s,
          children: <Widget>[
            for (final AlbumPhoto p in photos)
              Semantics(
                button: true,
                selected: p.doc == shown,
                label: 'Photo from ${_dayWords(p.at, today)}',
                excludeSemantics: true,
                onTap: () => onTap(p),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(p),
                  child: SizedBox(
                    width: side,
                    child: Column(
                      children: <Widget>[
                        SizedBox.square(
                          dimension: side,
                          child: DecoratedBox(
                            position: DecorationPosition.foreground,
                            decoration: BoxDecoration(
                              borderRadius: skinRadius(
                                context,
                                DialRadius.tile,
                              ),
                              border: p.doc == shown
                                  ? Border.all(
                                      color: train.accent.fill,
                                      width: 3,
                                    )
                                  : Border.all(color: dial.line),
                            ),
                            child: ClipRRect(
                              borderRadius: skinRadius(
                                context,
                                DialRadius.tile,
                              ),
                              child: CoachPhoto(
                                ShownPhoto.kept(p.doc, at: p.at),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _dayWords(p.at, today),
                          textAlign: TextAlign.center,
                          style: DialTypeScale.bodyS.copyWith(
                            color: p.doc == shown
                                ? scheme.onSurface
                                : dial.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Progress's way in, while there is a photo to see.
class BodyPhotosCard extends ConsumerWidget {
  const BodyPhotosCard({super.key, required this.today});

  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AlbumPhoto> photos = ref.watch(bodyPhotosProvider);
    if (photos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xl),
      child: TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainInboxRow(
          icon: const TrainIcon(TrainGlyph.photo),
          title: BodyPhotosPage.title,
          detail: photos.length == 1
              ? 'One, from ${_dayWords(photos.single.at, today)}'
              : '${photos.length}, '
                    '${apartWords(photos.first.at, photos.last.at)}',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: BodyPhotosPage.route),
              builder: (_) => BodyPhotosPage(today: today),
            ),
          ),
        ),
      ),
    );
  }
}
