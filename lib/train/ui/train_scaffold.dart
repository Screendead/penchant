import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/train/ui/train_buttons.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/train/ui/train_numbers.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// The app's four places, in the bar's order (Log sits between the second and
// the third), or the rail's in a wide window. Train's other pages are reached
// from one of them, or from the gear (settings).
enum TrainPlace {
  today('Today', TrainGlyph.today),
  training('Training', TrainGlyph.dumbbell),
  food('Food', TrainGlyph.food),
  coach('Coach', TrainGlyph.coach);

  const TrainPlace(this.label, this.glyph);

  final String label;
  final TrainGlyph glyph;

  /// A place of training: a visit opens the coach, shows a medal won and may
  /// ask for Health again. Today and Food stay calm, as Food was a page over
  /// Today before it was a place.
  bool get ofTraining => this == training || this == coach;
}

// From this width the app uses the window: the bar becomes a rail down the
// left and a page may set two columns (TrainColumns).
const double trainWideFrom = 840;

bool trainIsWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= trainWideFrom;

// The frame of Training, Food and Coach inside the app's shell, which draws
// the bar: the place's name and, below [trainWideFrom], the gear for
// Settings (wider, it is at the foot of the rail), then [tabs]
// where the place has views, over the content. Give [children] for a
// scrolling page, or [body] for one that lays itself out (the chat).
class TrainScaffold extends StatelessWidget {
  const TrainScaffold({
    super.key,
    required this.place,
    required this.onSettings,
    this.children,
    this.body,
    this.subtitle,
    this.tabs,
  }) : assert((children == null) != (body == null)),
       assert(tabs == null || body == null);

  final TrainPlace place;
  final VoidCallback onSettings;
  final List<Widget>? children;
  final Widget? body;
  // A line under the place's name: the date, the week.
  final String? subtitle;
  // The place's views, at the top of the scrolling content: fixed, at the
  // largest text they would take a third of a phone.
  final Widget? tabs;

  static const String settingsLabel = 'Settings';
  static const double _maxContent = 1040;

  @override
  Widget build(BuildContext context) {
    final Widget header = Padding(
      padding: EdgeInsets.fromLTRB(
        DialSpace.gutter,
        trainIsWide(context) ? 20 : 10,
        DialSpace.gutter,
        DialSpace.s,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TrainTitle(place.label),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle!,
                        style: DialTypeScale.bodyS.copyWith(
                          color: DialColors.of(context).muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!trainIsWide(context)) SettingsGear(onPressed: onSettings),
        ],
      ),
    );

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxContent),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              header,
              Expanded(
                child:
                    body ??
                    SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        DialSpace.gutter,
                        4,
                        DialSpace.gutter,
                        DialSpace.xxl + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (tabs != null) ...<Widget>[
                            tabs!,
                            const SizedBox(height: DialSpace.s),
                          ],
                          ...children!,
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
    this.maxWidth = 640,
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
  // Wider only for a page that sets two columns.
  final double maxWidth;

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
            constraints: BoxConstraints(maxWidth: maxWidth),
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
                            child: TrainTitle(title),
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
    return SkinChrome(
      part: SkinPart.sheet,
      radius: DialRadius.sheet,
      interactive: false,
      child: _sheet(context, theme),
    );
  }

  Widget _sheet(BuildContext context, ThemeData theme) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: Skin.of(context).top(DialRadius.sheet),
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
                      shape: Skin.of(context).pill(),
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

/// The gear at the right of each place's top bar below [trainWideFrom]: the
/// way into Settings. Wider, the rail's foot holds it instead.
class SettingsGear extends StatelessWidget {
  const SettingsGear({super.key = openKey, required this.onPressed});

  /// On the gear and on the rail's Settings: whichever is on screen.
  static const Key openKey = ValueKey<String>('open-settings');

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TrainRoundButton(
    icon: const StrokeIcon(DialGlyph.gear),
    tooltip: TrainScaffold.settingsLabel,
    onPressed: onPressed,
  );
}
