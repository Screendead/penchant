import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/train/home/home_sheets.dart' show showTrainSheet;
import 'package:tracker/train/photos/photo_source.dart';
import 'package:tracker/train/photos/photo_view.dart';
import 'package:tracker/train/photos/photo_viewer.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Whether this device has sent the coach a photo, after which the line on
/// where photos go is no longer shown. True until read, so it never flashes.
final photosToldProvider = NotifierProvider<PhotosTold, bool>(PhotosTold.new);

class PhotosTold extends Notifier<bool> {
  static const String key = 'coachPhotosTold';

  @override
  bool build() {
    _load();
    return true;
  }

  Future<void> _load() async {
    bool told = false;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      told = prefs.getBool(key) ?? false;
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the photos line');
    }
    if (ref.mounted) state = told;
  }

  Future<void> tell() async {
    if (state) return;
    state = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, true);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the photos line');
    }
  }
}

/// What to say when a pick brought less than was chosen, or null.
String? pickTrouble(PhotoPick pick) => switch (pick.status) {
  PhotoPickStatus.cancelled => null,
  PhotoPickStatus.noCamera => 'This device has no camera to use.',
  PhotoPickStatus.denied =>
    'Penchant can’t use the camera. Allow it for Penchant in the Settings '
        'app.',
  PhotoPickStatus.failed => 'That couldn’t be read as a photo.',
  PhotoPickStatus.picked when pick.unread == 1 =>
    'One of those couldn’t be read as a photo.',
  PhotoPickStatus.picked when pick.unread > 1 =>
    '${pick.unread} of those couldn’t be read as photos.',
  PhotoPickStatus.picked => null,
};

enum _From { camera, library }

/// Asks for up to [room] photos: where there is a camera, first which.
/// Null when the person backed out of the choice.
Future<PhotoPick?> askForPhotos(
  BuildContext context,
  PhotoSource source, {
  required int room,
  required VoidCallback onPicking,
}) async {
  _From? from = _From.library;
  if (source.hasCamera) {
    from = await showTrainSheet<_From>(context, const AttachSheet());
  }
  if (from == null) return null;
  onPicking();
  return from == _From.camera ? source.camera() : source.choose(limit: room);
}

class AttachSheet extends StatelessWidget {
  const AttachSheet({super.key});

  @override
  Widget build(BuildContext context) => TrainSheet(
    title: 'Add a photo',
    children: <Widget>[
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainRows(
          children: <Widget>[
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.camera),
              title: 'Take photo',
              onTap: () => Navigator.of(context).pop(_From.camera),
            ),
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.photo),
              title: 'Choose photos',
              onTap: () => Navigator.of(context).pop(_From.library),
            ),
          ],
        ),
      ),
    ],
  );
}

/// The photos waiting above the field, each with a cross, in a row that
/// scrolls; a blank one stands for those still being read.
class AttachedPhotos extends ConsumerWidget {
  const AttachedPhotos({
    super.key,
    required this.photos,
    required this.reading,
    required this.trouble,
    required this.onRemove,
  });

  final List<PickedPhoto> photos;
  final bool reading;
  final String? trouble;
  final ValueChanged<int> onRemove;

  static const String told =
      'Photos go to Claude with your message and are kept encrypted with '
      'this chat.';
  static const double _side = 76;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? line = photos.isNotEmpty && !ref.watch(photosToldProvider)
        ? told
        : null;
    if (photos.isEmpty && !reading && trouble == null) {
      return const SizedBox.shrink();
    }
    Widget words(String text, Color color) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text, style: DialTypeScale.bodyS.copyWith(color: color)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (photos.isNotEmpty || reading)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                spacing: 8,
                children: <Widget>[
                  for (final (int i, PickedPhoto p) in photos.indexed)
                    _Thumb(
                      photo: ShownPhoto.unsent(p.bytes),
                      side: _side,
                      label: 'Photo ${i + 1} of ${photos.length}',
                      onOpen: () => PhotoViewer.open(context, <ShownPhoto>[
                        for (final PickedPhoto p in photos)
                          ShownPhoto.unsent(p.bytes),
                      ], first: i),
                      onRemove: () => onRemove(i),
                    ),
                  if (reading)
                    Semantics(
                      liveRegion: true,
                      label: 'Adding photos',
                      child: ClipRRect(
                        borderRadius: skinRadius(context, DialRadius.tile),
                        child: ColoredBox(
                          color: dial.surface2,
                          child: SizedBox.square(
                            dimension: _side,
                            child: Center(
                              child: TrainIcon(
                                TrainGlyph.photo,
                                color: dial.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (trouble case final String t)
          Semantics(liveRegion: true, child: words(t, scheme.error)),
        if (line != null) words(line, dial.muted),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.photo,
    required this.side,
    required this.label,
    required this.onOpen,
    required this.onRemove,
  });

  final ShownPhoto photo;
  final double side;
  final String label;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: side,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: Semantics(
              button: true,
              image: true,
              label: label,
              excludeSemantics: true,
              onTap: onOpen,
              child: GestureDetector(
                onTap: onOpen,
                child: ClipRRect(
                  borderRadius: skinRadius(context, DialRadius.tile),
                  child: CoachPhoto(photo),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Remove ${label.toLowerCase()}',
              excludeSemantics: true,
              onTap: onRemove,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: SizedBox.square(
                  dimension: 44,
                  child: Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          shape: Skin.of(context).disc,
                          border: Border.all(
                            color: DialColors.of(context).line,
                          ),
                        ),
                        child: SizedBox.square(
                          dimension: 24,
                          child: Center(
                            child: StrokeIcon(
                              DialGlyph.close,
                              size: 14,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
