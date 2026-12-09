import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_buttons.dart';
import 'package:tracker/train/ui/train_glyphs.dart';

// Train's four places. Everything else is reached from one of them, or from
// the gear (settings).
enum TrainPlace {
  today('Today', TrainGlyph.today),
  plan('Plan', TrainGlyph.plan),
  progress('Progress', TrainGlyph.progress),
  coach('Coach', TrainGlyph.coach);

  const TrainPlace(this.label, this.glyph);

  final String label;
  final TrainGlyph glyph;
}

// From this width Train uses the window: the bar becomes a rail down the
// left and a page may set two columns (TrainColumns).
const double trainWideFrom = 840;

bool trainIsWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= trainWideFrom;

// The frame of Train's four places: the place's name and the gear above, the
// content, and the bar of places below (a rail on the left when wide). A
// place with something waiting carries a count ([waiting]). Give [children]
// for a scrolling page, or [body] for one that lays itself out (the chat).
class TrainScaffold extends StatelessWidget {
  const TrainScaffold({
    super.key,
    required this.place,
    required this.onPlace,
    required this.onSettings,
    this.children,
    this.body,
    this.subtitle,
    this.waiting = const <TrainPlace, int>{},
    this.onBack,
  }) : assert((children == null) != (body == null));

  final TrainPlace place;
  final ValueChanged<TrainPlace> onPlace;
  final VoidCallback onSettings;
  final List<Widget>? children;
  final Widget? body;
  // A line under the place's name: the date, the week.
  final String? subtitle;
  final Map<TrainPlace, int> waiting;
  // Leaves Train for the rest of Penchant; no back button when null.
  final VoidCallback? onBack;

  static const double _maxContent = 1040;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool wide = trainIsWide(context);

    final Widget title = Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            place.label,
            style: DialTypeScale.displayXL.copyWith(
              color: theme.colorScheme.onSurface,
              height: 1.05,
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: DialTypeScale.bodyS.copyWith(color: dial.muted),
              ),
            ),
        ],
      ),
    );

    final Widget gear = TrainRoundButton(
      icon: const StrokeIcon(DialGlyph.gear),
      tooltip: 'Train settings',
      onPressed: onSettings,
    );

    final Widget header = Padding(
      padding: EdgeInsets.fromLTRB(
        DialSpace.gutter,
        wide ? 28 : 10,
        DialSpace.gutter,
        DialSpace.s,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (onBack != null && !wide) ...<Widget>[
            TrainRoundButton(
              icon: const StrokeIcon(DialGlyph.left),
              tooltip: 'Back to Penchant',
              onPressed: onBack,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: title),
          if (!wide) gear,
        ],
      ),
    );

    final Widget content =
        body ??
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            DialSpace.gutter,
            4,
            DialSpace.gutter,
            DialSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children!,
          ),
        );

    final Widget page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        header,
        Expanded(child: content),
      ],
    );

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: <Widget>[
              _Rail(
                place: place,
                onPlace: onPlace,
                onSettings: onSettings,
                onBack: onBack,
                waiting: waiting,
              ),
              SizedBox(width: 1, child: ColoredBox(color: dial.line)),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxContent),
                    child: page,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(bottom: false, child: page),
      bottomNavigationBar: _Bar(
        place: place,
        onPlace: onPlace,
        waiting: waiting,
      ),
    );
  }
}

// One place in the bar or the rail: its glyph in a pill (flare when it is
// the place shown), its name, and a count when something waits there.
class _PlaceButton extends StatelessWidget {
  const _PlaceButton({
    required this.place,
    required this.selected,
    required this.onTap,
    required this.waiting,
    required this.row,
  });

  final TrainPlace place;
  final bool selected;
  final VoidCallback onTap;
  final int waiting;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final Color ink = selected ? theme.colorScheme.onSurface : dial.muted;

    final Widget pill = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? DialMotion.reducedFade
          : TrainMotion.chipSelect,
      width: 56,
      height: 32,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: selected
            ? train.accent.fill
            : train.accent.fill.withValues(alpha: 0),
      ),
      child: Center(
        child: TrainIcon(
          place.glyph,
          size: 22,
          color: selected ? train.onFill : dial.muted,
        ),
      ),
    );

    final Widget badge = DecoratedBox(
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: theme.colorScheme.onSurface,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: MediaQuery.withNoTextScaling(
          child: Text(
            '$waiting',
            style: DialTypeScale.monoS.copyWith(
              color: theme.colorScheme.surface,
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
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DialRadius.tile),
        child: row
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: <Widget>[
                    pill,
                    const SizedBox(width: 12),
                    Expanded(child: Text(place.label, style: label)),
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
                          Positioned(right: -4, top: -5, child: badge),
                      ],
                    ),
                    const SizedBox(height: 3),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text(place.label, style: label, maxLines: 1),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.place,
    required this.onPlace,
    required this.waiting,
  });

  final TrainPlace place;
  final ValueChanged<TrainPlace> onPlace;
  final Map<TrainPlace, int> waiting;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: DialColors.of(context).line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(
            children: <Widget>[
              for (final TrainPlace p in TrainPlace.values)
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
          ),
        ),
      ),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({
    required this.place,
    required this.onPlace,
    required this.onSettings,
    required this.onBack,
    required this.waiting,
  });

  final TrainPlace place;
  final ValueChanged<TrainPlace> onPlace;
  final VoidCallback onSettings;
  final VoidCallback? onBack;
  final Map<TrainPlace, int> waiting;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return SizedBox(
      width: 232,
      child: ColoredBox(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                child: Row(
                  children: <Widget>[
                    if (onBack != null) ...<Widget>[
                      TrainRoundButton(
                        icon: const StrokeIcon(DialGlyph.left),
                        tooltip: 'Back to Penchant',
                        onPressed: onBack,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Text(
                      'Train',
                      style: DialTypeScale.displayL.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              for (final TrainPlace p in TrainPlace.values)
                _PlaceButton(
                  place: p,
                  selected: p == place,
                  onTap: () => onPlace(p),
                  waiting: waiting[p] ?? 0,
                  row: true,
                ),
              const Spacer(),
              InkWell(
                onTap: onSettings,
                borderRadius: BorderRadius.circular(DialRadius.tile),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 56,
                        height: 32,
                        child: Center(
                          child: StrokeIcon(
                            DialGlyph.gear,
                            size: 22,
                            color: dial.muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Settings',
                        style: DialTypeScale.label.copyWith(color: dial.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A page's content in one column on a phone and two when wide: [main] takes
// three parts of the width and [side] two. On a phone [side] follows [main].
class TrainColumns extends StatelessWidget {
  const TrainColumns({super.key, required this.main, required this.side});

  final List<Widget> main;
  final List<Widget> side;

  @override
  Widget build(BuildContext context) {
    if (!trainIsWide(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[...main, ...side],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: main,
          ),
        ),
        const SizedBox(width: DialSpace.xl),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: side,
          ),
        ),
      ],
    );
  }
}

// The frame of a pushed Train route (a session's detail, settings, the loads
// editor, the debrief): a back or close button, the title, the content, and
// an optional action pinned below. Content stops at 640 pt on a wide window.
class TrainRoute extends StatelessWidget {
  const TrainRoute({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.close = false,
    this.onBack,
    this.trailing,
    this.pinned,
    this.ground,
  });

  final String title;
  final String? eyebrow;
  final List<Widget> children;
  // A cross, for a route that is a task to finish or leave (the debrief);
  // otherwise a back arrow.
  final bool close;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Widget? pinned;
  final Color? ground;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return Scaffold(
      backgroundColor: ground,
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Row(
                    children: <Widget>[
                      TrainRoundButton(
                        icon: StrokeIcon(
                          close ? DialGlyph.close : DialGlyph.left,
                        ),
                        tooltip: close ? 'Close' : 'Back',
                        onPressed:
                            onBack ?? () => Navigator.of(context).maybePop(),
                      ),
                      const Spacer(),
                      ?trailing,
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      DialSpace.gutter,
                      DialSpace.s,
                      DialSpace.gutter,
                      DialSpace.xxl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (eyebrow != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 2),
                            child: Text(
                              eyebrow!.toUpperCase(),
                              style: TrainTypeScale.eyebrow.copyWith(
                                color: dial.muted,
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: DialTypeScale.displayXL.copyWith(
                                color: theme.colorScheme.onSurface,
                                height: 1.05,
                              ),
                            ),
                          ),
                        ),
                        ...children,
                      ],
                    ),
                  ),
                ),
                if (pinned != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: ground ?? theme.colorScheme.surface,
                      border: Border(top: BorderSide(color: dial.line)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                        child: pinned,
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

// The frame of a Train sheet: a grab handle, a title with a close button,
// the content. A sheet is for one quick answer that returns you to where you
// were.
class TrainSheet extends StatelessWidget {
  const TrainSheet({
    super.key,
    required this.title,
    required this.children,
    this.onClose,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(DialRadius.sheet),
        ),
        boxShadow: DialShadows.sheet(theme.brightness),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: SizedBox(
                  width: 36,
                  height: 4,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: DialTypeScale.displayL.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  TrainRoundButton(
                    icon: const StrokeIcon(DialGlyph.close),
                    tooltip: 'Close',
                    size: 36,
                    onPressed:
                        onClose ?? () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}
