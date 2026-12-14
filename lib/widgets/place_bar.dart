import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/train/ui/train_scaffold.dart';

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
    this.bare = false,
  });

  final TrainPlace place;
  final bool selected;
  final VoidCallback onTap;
  final int waiting;
  final bool row;
  // No room for the name under the glyph.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final Color ink = selected ? scheme.onSurface : dial.muted;

    final Widget pill = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? DialMotion.reducedFade
          : TrainMotion.chipSelect,
      width: row ? 48 : 52,
      height: 32,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: selected ? dial.surface2 : dial.surface2.withValues(alpha: 0),
      ),
      child: Center(child: TrainIcon(place.glyph, size: 22, color: ink)),
    );

    final Widget badge = DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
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
          borderRadius: BorderRadius.circular(DialRadius.tile),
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
        child: Row(
          children: <Widget>[
            for (final TrainPlace p in TrainPlace.values) ...<Widget>[
              if (p.index == TrainPlace.values.length ~/ 2)
                SizedBox(width: 76, child: Center(heightFactor: 1, child: log)),
              Expanded(
                child: _PlaceButton(
                  place: p,
                  selected: p == place,
                  onTap: () => onPlace(p),
                  waiting: waiting[p] ?? 0,
                  row: false,
                ),
              ),
            ],
          ],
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
    final Widget places = Column(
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
            bare: short && !full,
          ),
        SizedBox(height: full ? 18 : 8),
        full ? log : Center(child: log),
      ],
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
                borderRadius: BorderRadius.circular(DialRadius.tile),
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
