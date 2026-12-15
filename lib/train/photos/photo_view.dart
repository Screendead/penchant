import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/photos/album_provider.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// A photo to show: one kept with the chat, by its document id, or one only
/// in memory until its message is sent.
@immutable
class ShownPhoto {
  const ShownPhoto.kept(String this.doc, {required DateTime this.at})
    : bytes = null;

  const ShownPhoto.unsent(Uint8List this.bytes) : doc = null, at = null;

  final String? doc;
  final Uint8List? bytes;

  /// When it was sent.
  final DateTime? at;
}

const String photoDeletedWords = 'Photo deleted';
const String photoUnreadableWords = 'Can’t be opened';
const String photoFailedWords = 'Didn’t load';

/// A photo filling its box, decoded at about the size shown: a whole one is
/// some 12 MB decoded. Quiet while it loads; says so when it is gone.
class CoachPhoto extends ConsumerStatefulWidget {
  const CoachPhoto(
    this.photo, {
    super.key,
    this.fit = BoxFit.cover,
    this.full = false,
  });

  final ShownPhoto photo;
  final BoxFit fit;

  /// Decoded whole, to zoom into.
  final bool full;

  @override
  ConsumerState<CoachPhoto> createState() => _CoachPhotoState();
}

class _CoachPhotoState extends ConsumerState<CoachPhoto> {
  @override
  void initState() {
    super.initState();
    _keep();
  }

  @override
  void didUpdateWidget(CoachPhoto old) {
    super.didUpdateWidget(old);
    if (old.photo.doc != widget.photo.doc) _keep();
  }

  void _keep() {
    final String? doc = widget.photo.doc;
    if (doc != null) ref.read(photosKeptProvider.notifier).keep(doc);
  }

  @override
  Widget build(BuildContext context) {
    final String? doc = widget.photo.doc;
    if (doc == null) return _image(widget.photo.bytes!);
    return ref
        .watch(coachPhotoProvider(doc))
        .when(
          skipLoadingOnReload: true,
          data: (Uint8List? bytes) => bytes == null
              ? const _Blank(words: photoDeletedWords)
              : _image(bytes),
          loading: () => const _Blank(),
          error: (Object e, _) => e is UnreadablePhoto
              ? const _Blank(words: photoUnreadableWords)
              : _Blank(
                  words: photoFailedWords,
                  onRetry: () => ref.invalidate(coachPhotoProvider(doc)),
                ),
        );
  }

  Widget _image(Uint8List bytes) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final double side = box.biggest.longestSide;
      final Duration fade = trainDuration(context, DialMotion.reducedFade);
      return Image.memory(
        bytes,
        fit: widget.fit,
        width: box.maxWidth,
        height: box.maxHeight,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        // Half as wide again, since a landscape photo covers a square by its
        // height.
        cacheWidth: widget.full || !side.isFinite
            ? null
            : (side * 1.5 * MediaQuery.devicePixelRatioOf(context))
                  .clamp(1, 2000)
                  .round(),
        errorBuilder: (_, _, _) => const _Blank(words: photoFailedWords),
        frameBuilder:
            (BuildContext context, Widget child, int? frame, bool sync) => sync
            ? child
            : Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (frame == null) const _Blank(),
                  AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: fade,
                    child: child,
                  ),
                ],
              ),
      );
    },
  );
}

class _Blank extends StatelessWidget {
  const _Blank({this.words, this.onRetry});

  final String? words;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final String? words = this.words;
    final Widget face = ColoredBox(
      color: dial.surface2,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TrainIcon(
                  TrainGlyph.photo,
                  size: 26,
                  color: dial.muted.withValues(alpha: words == null ? 0.45 : 1),
                ),
                if (words != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    words,
                    textAlign: TextAlign.center,
                    style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                  ),
                  if (onRetry != null)
                    Text(
                      'Tap to try again',
                      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return onRetry == null
        ? face
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRetry,
            child: face,
          );
  }
}

/// One message's photos as a tidy block: one tall, two side by side, one
/// large beside two, then rows of two and three.
class PhotoGrid extends ConsumerWidget {
  const PhotoGrid({super.key, required this.photos, required this.onOpen});

  final List<ShownPhoto> photos;
  final ValueChanged<int> onOpen;

  static const double widest = 300;
  static const double _gap = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) {
      final double w = box.maxWidth.clamp(0, widest);
      double part(int n) => (w - _gap * (n - 1)) / n;
      Widget tile(int i, double width, double height) =>
          SizedBox(width: width, height: height, child: _tile(context, ref, i));
      Widget row(List<int> at) {
        final double side = part(at.length);
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: _gap,
          children: <Widget>[for (final int i in at) tile(i, side, side)],
        );
      }

      Widget rows(List<List<int>> all) => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: _gap,
        children: <Widget>[for (final List<int> r in all) row(r)],
      );
      final double third = part(3);
      final double large = third * 2 + _gap;
      return ClipRRect(
        borderRadius: skinRadius(context, DialRadius.tile),
        child: switch (photos.length) {
          1 => tile(0, w * 0.76, w * 0.95),
          2 => row(const <int>[0, 1]),
          3 => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: _gap,
            children: <Widget>[
              tile(0, large, large),
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: _gap,
                children: <Widget>[
                  tile(1, third, third),
                  tile(2, third, third),
                ],
              ),
            ],
          ),
          4 => rows(const <List<int>>[
            <int>[0, 1],
            <int>[2, 3],
          ]),
          5 => rows(const <List<int>>[
            <int>[0, 1],
            <int>[2, 3, 4],
          ]),
          _ => rows(const <List<int>>[
            <int>[0, 1, 2],
            <int>[3, 4, 5],
          ]),
        },
      );
    },
  );

  Widget _tile(BuildContext context, WidgetRef ref, int i) {
    final String? doc = photos[i].doc;
    final AsyncValue<Uint8List?>? read = doc == null
        ? null
        : ref.watch(coachPhotoProvider(doc));
    final bool gone = read != null && read.hasValue && read.value == null;
    // Opened all the same: the viewer is where it can be deleted.
    final bool unreadable = read?.error is UnreadablePhoto;
    final bool failed = read != null && read.hasError && !unreadable;
    final String label = photos.length == 1
        ? 'Photo'
        : 'Photo ${i + 1} of ${photos.length}';
    final VoidCallback? act = gone
        ? null
        : failed
        ? () => ref.invalidate(coachPhotoProvider(doc!))
        : () => onOpen(i);
    return Semantics(
      button: act != null,
      image: true,
      label: gone
          ? '$label, deleted'
          : unreadable
          ? '$label, can’t be opened'
          : failed
          ? '$label, didn’t load, try again'
          : label,
      excludeSemantics: true,
      onTap: act,
      child: GestureDetector(onTap: act, child: CoachPhoto(photos[i])),
    );
  }
}
