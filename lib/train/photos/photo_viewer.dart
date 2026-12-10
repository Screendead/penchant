import 'dart:typed_data';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/coach/chat_words.dart';
import 'package:tracker/train/photos/album_provider.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/photos/photo_source.dart';
import 'package:tracker/train/photos/photo_view.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Photos over the whole screen, always in the dark palette: pinch, scroll
/// or double tap to zoom, swipe or the arrow keys to turn. A kept photo says
/// its day and what the coach noted, and can be shared or deleted.
class PhotoViewer extends ConsumerStatefulWidget {
  const PhotoViewer({super.key, required this.photos, this.first = 0});

  final List<ShownPhoto> photos;
  final int first;

  static const String deleteTitle = 'Delete this photo?';
  static const String deleteBody =
      'It goes from this chat and from what your coach can look back at. '
      'What your coach wrote about it stays. This can’t be undone.';
  static const String notDeleted =
      'Not deleted. Check your connection and try again.';
  static const String notShared = 'The share sheet didn’t open. Try again.';

  static Future<void> open(
    BuildContext context,
    List<ShownPhoto> photos, {
    int first = 0,
  }) {
    final bool still = trainStill(context);
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: still
            ? DialMotion.reducedFade
            : TrainMotion.chipSelect,
        reverseTransitionDuration: DialMotion.reducedFade,
        pageBuilder: (_, _, _) => PhotoViewer(photos: photos, first: first),
        transitionsBuilder: (_, Animation<double> t, _, Widget child) =>
            FadeTransition(opacity: t, child: child),
      ),
    );
  }

  @override
  ConsumerState<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<PhotoViewer> {
  late final PageController _pages = PageController(initialPage: widget.first);
  late int _at = widget.first;
  bool _zoomed = false;
  bool _working = false;
  String? _trouble;
  final GlobalKey _shareKey = GlobalKey();

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _turn(int by) {
    final int to = _at + by;
    if (to < 0 || to >= widget.photos.length) return;
    if (trainStill(context)) {
      _pages.jumpToPage(to);
    } else {
      _pages.animateToPage(
        to,
        duration: TrainMotion.stepperSnap,
        curve: DialMotion.enter,
      );
    }
  }

  Future<void> _share(PhotoSource source, Uint8List bytes) async {
    final RenderBox? box =
        _shareKey.currentContext?.findRenderObject() as RenderBox?;
    final Rect from = box == null
        ? Rect.zero
        : box.localToGlobal(Offset.zero) & box.size;
    final bool opened = await source.share(bytes, from);
    if (mounted) {
      setState(() => _trouble = opened ? null : PhotoViewer.notShared);
    }
  }

  Future<void> _delete(String doc) async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(PhotoViewer.deleteTitle),
        content: const Text(PhotoViewer.deleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _working = true;
      _trouble = null;
    });
    final bool gone = await deleteCoachPhoto(ref, doc);
    if (!mounted) return;
    if (gone) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _working = false;
      _trouble = PhotoViewer.notDeleted;
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: appTheme(Brightness.dark),
    child: Builder(builder: _page),
  );

  Widget _page(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final List<ShownPhoto> photos = widget.photos;
    final ShownPhoto photo = photos[_at];
    final String? doc = photo.doc;
    final AsyncValue<Uint8List?>? read = doc == null
        ? null
        : ref.watch(coachPhotoProvider(doc));
    final Uint8List? bytes = read?.value;
    final bool there = bytes != null || read?.error is UnreadablePhoto;
    final String? note = doc == null
        ? null
        : ref.watch(albumEntryProvider(doc))?.note;
    final PhotoSource? source = ref.watch(photoSourceProvider);
    final DateTime today = ref.watch(todayProvider);
    final bool wide = trainIsWide(context);
    final String count = '${_at + 1} of ${photos.length}';

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(1),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: <Widget>[
                      TrainRoundButton(
                        icon: const StrokeIcon(DialGlyph.close),
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              switch (photo.at) {
                                final DateTime at => chatDayWords(
                                  startOfDay(at),
                                  today,
                                ),
                                null => 'Not sent yet',
                              },
                              style: DialTypeScale.label.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            if (photo.at != null || photos.length > 1)
                              Text(
                                <String>[
                                  if (photo.at case final DateTime at)
                                    chatClock(at),
                                  if (photos.length > 1) count,
                                ].join(' · '),
                                style: DialTypeScale.bodyS.copyWith(
                                  color: dial.muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      PageView.builder(
                        controller: _pages,
                        physics: _zoomed
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        itemCount: photos.length,
                        onPageChanged: (int i) => setState(() {
                          _at = i;
                          _zoomed = false;
                          _trouble = null;
                        }),
                        itemBuilder: (BuildContext context, int i) =>
                            _ZoomablePhoto(
                              photo: photos[i],
                              label: photos.length == 1
                                  ? 'Photo'
                                  : 'Photo ${i + 1} of ${photos.length}',
                              onZoomed: (bool z) {
                                if (z != _zoomed) setState(() => _zoomed = z);
                              },
                            ),
                      ),
                      if (wide && photos.length > 1) ...<Widget>[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: TrainRoundButton(
                              icon: const StrokeIcon(DialGlyph.left),
                              tooltip: 'Previous photo',
                              onPressed: _at == 0 ? null : () => _turn(-1),
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: TrainRoundButton(
                              icon: const StrokeIcon(DialGlyph.right),
                              tooltip: 'Next photo',
                              onPressed: _at == photos.length - 1
                                  ? null
                                  : () => _turn(1),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (note != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                note,
                                style: DialTypeScale.body.copyWith(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          if (_trouble case final String words)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  words,
                                  style: DialTypeScale.body.copyWith(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ),
                          if (doc != null)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                if (source != null)
                                  TrainButton(
                                    key: _shareKey,
                                    label: 'Share',
                                    kind: TrainButtonKind.outline,
                                    expand: false,
                                    icon: const StrokeIcon(DialGlyph.share),
                                    onPressed: bytes == null
                                        ? null
                                        : () => _share(source, bytes),
                                  ),
                                TrainButton(
                                  label: 'Delete',
                                  kind: TrainButtonKind.quiet,
                                  expand: false,
                                  danger: true,
                                  onPressed: !there || _working
                                      ? null
                                      : () => _delete(doc),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.photo,
    required this.label,
    required this.onZoomed,
  });

  final ShownPhoto photo;
  final String label;
  final ValueChanged<bool> onZoomed;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final TransformationController _view = TransformationController();
  Offset _tap = Offset.zero;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _view.addListener(_changed);
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _changed() {
    final bool zoomed = _view.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomed(zoomed);
  }

  void _toggle() {
    const double by = 2.5;
    _view.value = _zoomed
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(-_tap.dx * (by - 1), -_tap.dy * (by - 1), 0, 1)
            ..scaleByDouble(by, by, 1, 1));
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.label,
    child: GestureDetector(
      onDoubleTapDown: (TapDownDetails d) => _tap = d.localPosition,
      onDoubleTap: _toggle,
      child: InteractiveViewer(
        transformationController: _view,
        maxScale: 5,
        // At rest a drag turns the page instead.
        panEnabled: _zoomed,
        child: SizedBox.expand(
          child: CoachPhoto(widget.photo, fit: BoxFit.contain, full: true),
        ),
      ),
    ),
  );
}
