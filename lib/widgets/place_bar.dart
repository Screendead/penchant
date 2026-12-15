import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// One of the app's four places in the bar or the rail: its glyph in a pill,
// ink on the ground's second surface when it is the place shown, its name,
// and a count when something waits there.
class _PlaceButton extends StatelessWidget {
  const _PlaceButton({
    required this.place,
    required this.selected,
    required this.onTap,
    required this.waiting,
    required this.row,
    required this.track,
    this.bare = false,
  });

  final TrainPlace place;
  final bool selected;
  final VoidCallback onTap;
  final int waiting;
  final bool row;
  final _PillTrackState track;
  // No room for the name under the glyph.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    final Color target = selected ? scheme.onSurface : dial.muted;

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: reduced ? DialMotion.reducedFade : DialMotion.placeSwitch,
      curve: DialMotion.enter,
      builder: (BuildContext context, Color? ink, Widget? _) =>
          _build(context, scheme, dial, reduced, ink ?? target),
    );
  }

  Widget _build(
    BuildContext context,
    ColorScheme scheme,
    DialColors dial,
    bool reduced,
    Color ink,
  ) {
    // While the track's pill travels to this slot, the slot draws none of
    // its own; under reduce motion nothing travels and the pills fade.
    final Widget pill = AnimatedContainer(
      key: track.slot(place),
      duration: reduced ? DialMotion.reducedFade : Duration.zero,
      width: row ? 48 : 52,
      height: 32,
      decoration: ShapeDecoration(
        shape: Skin.of(context).pill(),
        color: selected && !track.travelling
            ? dial.surface2
            : dial.surface2.withValues(alpha: 0),
      ),
      child: Center(child: TrainIcon(place.glyph, size: 22, color: ink)),
    );

    final Widget badge = DecoratedBox(
      decoration: ShapeDecoration(
        shape: Skin.of(context).pill(),
        color: scheme.onSurface,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: MediaQuery.withNoTextScaling(
          child: Text(
            '$waiting',
            style: DialTypeScale.monoS.copyWith(
              color: scheme.surface,
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );

    final TextStyle label = DialTypeScale.label.copyWith(
      color: ink,
      fontSize: row ? 15 : 12,
      height: row ? 20 / 15 : 16 / 12,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: waiting > 0 ? '${place.label}, $waiting waiting' : place.label,
      excludeSemantics: true,
      onTap: onTap,
      child: SkinChrome(
        part: SkinPart.placeButton,
        radius: DialRadius.tile,
        index: place.index,
        label: place.label,
        states: <WidgetState>{if (selected) WidgetState.selected},
        child: InkWell(
          onTap: onTap,
          borderRadius: skinRadius(context, DialRadius.tile),
          child: row
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: <Widget>[
                      pill,
                      const SizedBox(width: 10),
                      Expanded(
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: PlaceRail.maxTextScale,
                          child: Text(
                            skinLabel(context, place.label),
                            style: label,
                            maxLines: 1,
                          ),
                        ),
                      ),
                      if (waiting > 0) badge,
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          pill,
                          if (waiting > 0)
                            Positioned(right: -2, top: -4, child: badge),
                        ],
                      ),
                      if (!bare) ...<Widget>[
                        const SizedBox(height: 3),
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              skinLabel(context, place.label),
                              style: label,
                              maxLines: 1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

// Holds the shown place's pill. When the place changes it measures the old
// and new slots, which have not moved, and slides one pill between them under
// the row, the slots drawing none until it lands; the new slot then draws its
// own where it stopped.
class _PillTrack extends StatefulWidget {
  const _PillTrack({required this.place, required this.builder});

  final TrainPlace place;
  final Widget Function(_PillTrackState track) builder;

  @override
  State<_PillTrack> createState() => _PillTrackState();
}

class _PillTrackState extends State<_PillTrack>
    with SingleTickerProviderStateMixin {
  final Map<TrainPlace, GlobalKey> _slots = <TrainPlace, GlobalKey>{
    for (final TrainPlace p in TrainPlace.values)
      p: GlobalKey(debugLabel: 'pill ${p.label}'),
  };

  // Its own clock, as the shell's switch has: Reduce motion never slides.
  late final AnimationController _travel =
      AnimationController(
        vsync: this,
        duration: DialMotion.placeSwitch,
        value: 1,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((AnimationStatus status) {
        if (status.isCompleted) setState(() => _from = _to = null);
      });
  Rect? _from;
  Rect? _to;

  GlobalKey slot(TrainPlace place) => _slots[place]!;

  bool get travelling => _from != null && _to != null;

  Rect? _rectOf(TrainPlace place) {
    final RenderObject? track = context.findRenderObject();
    final RenderObject? pill = _slots[place]!.currentContext
        ?.findRenderObject();
    if (track is! RenderBox || pill is! RenderBox) return null;
    if (!track.hasSize || !pill.hasSize || !pill.attached) return null;
    return pill.localToGlobal(Offset.zero, ancestor: track) & pill.size;
  }

  @override
  void didUpdateWidget(_PillTrack old) {
    super.didUpdateWidget(old);
    if (old.place == widget.place) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _travel.value = 1;
      _from = _to = null;
      return;
    }
    // From where the pill is now, if it is still on its way.
    final Rect? from = travelling
        ? Rect.lerp(_from, _to, DialMotion.enter.transform(_travel.value))
        : _rectOf(old.place);
    final Rect? to = _rectOf(widget.place);
    if (from == null || to == null) return;
    _from = from;
    _to = to;
    _travel.forward(from: 0);
  }

  @override
  void dispose() {
    _travel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color fill = DialColors.of(context).surface2;
    return Stack(
      children: <Widget>[
        if (travelling)
          AnimatedBuilder(
            animation: _travel,
            builder: (BuildContext context, Widget? pill) =>
                Positioned.fromRect(
                  rect: Rect.lerp(
                    _from,
                    _to,
                    DialMotion.enter.transform(_travel.value),
                  )!,
                  child: pill!,
                ),
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: Skin.of(context).pill(),
                color: fill,
              ),
            ),
          ),
        widget.builder(this),
      ],
    );
  }
}

/// The bar under the app's four places on a phone, with [log] in its middle.
class PlaceBar extends StatelessWidget {
  const PlaceBar({
    super.key,
    required this.place,
    required this.onPlace,
    required this.waiting,
    required this.log,
  });

  final TrainPlace place;
  final ValueChanged<TrainPlace> onPlace;
  final Map<TrainPlace, int> waiting;
  final Widget log;

  @override
  Widget build(BuildContext context) => SkinAnchor(
    kind: SkinAnchorKind.placeBar,
    child: SkinChrome(
      part: SkinPart.placeBar,
      radius: 0,
      interactive: false,
      child: _bar(context),
    ),
  );

  Widget _bar(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border(top: BorderSide(color: DialColors.of(context).line)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          6,
          4 + Skin.of(context).placeBarRoom.top,
          6,
          0,
        ),
        child: _PillTrack(
          place: place,
          builder: (_PillTrackState track) => Row(
            children: <Widget>[
              for (final TrainPlace p in TrainPlace.values) ...<Widget>[
                if (p.index == TrainPlace.values.length ~/ 2)
                  SizedBox(
                    width: 76,
                    child: Center(heightFactor: 1, child: log),
                  ),
                Expanded(
                  child: _PlaceButton(
                    place: p,
                    selected: p == place,
                    onTap: () => onPlace(p),
                    waiting: waiting[p] ?? 0,
                    row: false,
                    track: track,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// The places down the left of a wide window, with [menu] over them, [log]
/// under them and Settings at the foot. Below [fullFrom] it keeps to a
/// column of icons, so that Today still has room for Trends beside it.
class PlaceRail extends StatelessWidget {
  const PlaceRail({
    super.key,
    required this.place,
    required this.onPlace,
    required this.waiting,
    required this.menu,
    required this.log,
    required this.onSettings,
  });

  final TrainPlace place;
  final ValueChanged<TrainPlace> onPlace;
  final Map<TrainPlace, int> waiting;
  final Widget menu;
  final Widget log;
  final VoidCallback onSettings;

  static const double fullFrom = 1100;
  static const double width = 196;
  static const double narrowWidth = 80;

  /// The rail's width is fixed, so its words stop growing here.
  static const double maxTextScale = 1.3;

  static bool isFull(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= fullFrom;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final EdgeInsets inset = MediaQuery.paddingOf(context);
    final bool full = isFull(context);
    // A phone on its side.
    final bool short = MediaQuery.sizeOf(context).height < 520;
    final Widget places = _PillTrack(
      place: place,
      builder: (_PillTrackState track) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          menu,
          SizedBox(height: full ? 12 : 6),
          for (final TrainPlace p in TrainPlace.values)
            _PlaceButton(
              place: p,
              selected: p == place,
              onTap: () => onPlace(p),
              waiting: waiting[p] ?? 0,
              row: full,
              track: track,
              bare: short && !full,
            ),
          SizedBox(height: full ? 18 : 8),
          full ? log : Center(child: log),
        ],
      ),
    );
    final Widget gear = SizedBox(
      width: 48,
      height: 32,
      child: Center(
        child: StrokeIcon(DialGlyph.gear, size: 22, color: dial.muted),
      ),
    );
    return Container(
      width: (full ? width : narrowWidth) + inset.left,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(right: BorderSide(color: dial.line)),
      ),
      padding: EdgeInsets.fromLTRB(
        inset.left + (full ? 12 : 4),
        inset.top + (full ? 15 : 10),
        full ? 12 : 4,
        inset.bottom + (full ? 12 : 4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(child: SingleChildScrollView(child: places)),
          Semantics(
            button: true,
            label: 'Settings',
            excludeSemantics: true,
            onTap: onSettings,
            child: Tooltip(
              message: full ? '' : 'Settings',
              child: InkWell(
                key: SettingsGear.openKey,
                onTap: onSettings,
                borderRadius: skinRadius(context, DialRadius.tile),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: full ? 8 : 0,
                    vertical: 6,
                  ),
                  child: full
                      ? Row(
                          children: <Widget>[
                            gear,
                            const SizedBox(width: 10),
                            Flexible(
                              child: MediaQuery.withClampedTextScaling(
                                maxScaleFactor: maxTextScale,
                                child: Text(
                                  'Settings',
                                  maxLines: 1,
                                  style: DialTypeScale.label.copyWith(
                                    color: dial.muted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Center(child: gear),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
