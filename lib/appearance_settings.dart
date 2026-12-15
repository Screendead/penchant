import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/widgets/dial_segments.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Settings › Appearance: the theme, each shown as a small dial in its own
/// colours, and light or dark in the design system's segmented control.
class AppearanceSettings extends ConsumerWidget {
  const AppearanceSettings({super.key});

  static const String route = '/settings/appearance';
  static const String themeLabel = 'Theme';
  static const String modeLabel = 'Light or dark';

  /// What stands in for the light or dark choice under a theme made for one.
  static String oneBrightness(PenchantTheme theme) =>
      theme.brightnesses.single == Brightness.dark
      ? '${theme.name} is a dark theme: it stays dark whatever your phone is '
            'set to. Your light or dark choice comes back with another theme.'
      : '${theme.name} is a light theme: it stays light whatever your phone '
            'is set to. Your light or dark choice comes back with another '
            'theme.';
  static const List<ThemeMode> choices = <ThemeMode>[
    ThemeMode.system,
    ThemeMode.light,
    ThemeMode.dark,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode mode = ref.watch(appearanceProvider);
    final PenchantTheme chosen = ref.watch(themeChoiceProvider);
    // The brightness asked for, by the choice below or the phone: a theme
    // made for one brightness forces its own on the page, and a tile or a
    // switch-over drawn in that would be wrong for the theme it is for.
    final Brightness brightness = switch (mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final List<PenchantTheme> themes = PenchantTheme.all;
    // A theme with a switch-over changes under it, once it has covered the
    // window.
    void pick(PenchantTheme theme, BuildContext tile) {
      final ThemeChoice choice = ref.read(themeChoiceProvider.notifier);
      final SkinHostState? host = SkinHost.maybeOf(context);
      if (host == null || theme.id == chosen.id) {
        choice.choose(theme);
      } else {
        host.switchTheme(
          theme.skin,
          theme.palette(brightness),
          () => choice.choose(theme),
          where: SkinOccasionContext(source: SkinHost.rectOf(tile)),
        );
      }
    }

    Widget tile(PenchantTheme theme, {required bool wide}) => Builder(
      builder: (BuildContext tile) => SkinChrome(
        part: SkinPart.themeTile,
        radius: DialRadius.tile,
        label: theme.id,
        fill: theme.palette(brightness).bg,
        states: <WidgetState>{if (theme.id == chosen.id) WidgetState.selected},
        child: ThemeTile(
          theme: theme,
          brightness: brightness,
          selected: theme.id == chosen.id,
          wide: wide,
          onTap: () => pick(theme, tile),
        ),
      ),
    );

    final Widget picker = LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        // Three across while every name fits its tile whole, then two;
        // past that each theme takes a row of its own, with its blurb
        // beside the dial.
        final double widest = themes
            .map((PenchantTheme t) => ThemeTile.nameWidth(context, t.name))
            .reduce(math.max);
        int across = 3;
        // A name a little too wide is set a little smaller (ThemeTile).
        while (across > 1 &&
            ((box.maxWidth - DialSpace.s * (across - 1)) / across -
                        ThemeTile.compactPadding * 2) *
                    ThemeTile.nameSqueeze <
                widest) {
          across--;
        }
        if (across == 1) {
          return Column(
            children: <Widget>[
              for (final (int i, PenchantTheme t) in themes.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : DialSpace.s),
                  child: tile(t, wide: true),
                ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int row = 0; row * across < themes.length; row++)
              Padding(
                padding: EdgeInsets.only(top: row == 0 ? 0 : DialSpace.s),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (int i = row * across; i < (row + 1) * across; i++) ...[
                      if (i > row * across) const SizedBox(width: DialSpace.s),
                      Expanded(
                        child: i < themes.length
                            ? tile(themes[i], wide: false)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            CardFoot(chosen.blurb),
          ],
        );
      },
    );
    return CardPage(
      title: 'Appearance',
      children: <Widget>[
        const CardSectionLabel(modeLabel),
        if (chosen.brightnesses.length > 1) ...<Widget>[
          DialSegments<ThemeMode>(
            choices: choices,
            selected: mode,
            label: appearanceLabel,
            onChanged: ref.read(appearanceProvider.notifier).choose,
          ),
          const CardFoot(
            'Match system follows your phone’s light or dark setting. '
            'Both are saved on this device only.',
          ),
        ] else
          CardFoot(oneBrightness(chosen)),
        const CardSectionLabel(themeLabel),
        picker,
      ],
    );
  }
}

/// One theme in the picker: its ground, a small Day Dial and its name, all in
/// that theme's own colours at the brightness it would show in.
class ThemeTile extends StatefulWidget {
  const ThemeTile({
    super.key,
    required this.theme,
    required this.brightness,
    required this.selected,
    required this.onTap,
    this.wide = false,
  });

  final PenchantTheme theme;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;
  // A row with the dial beside the name and blurb, for large text.
  final bool wide;

  static const double compactPadding = 10;
  // How far past its tile's width a name may run before it is shrunk to fit.
  static const double nameSqueeze = 1.2;

  static TextStyle nameStyle(BuildContext context) =>
      Theme.of(context).textTheme.labelLarge!;

  // The name's width on one line at the text size in use.
  static double nameWidth(BuildContext context, String name) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: name, style: nameStyle(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  State<ThemeTile> createState() => _ThemeTileState();
}

class _ThemeTileState extends State<ThemeTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme page = Theme.of(context).colorScheme;
    final ThemeData own = appTheme(widget.brightness, widget.theme);
    final DialPalette p = widget.theme.palette(widget.brightness);
    final BorderRadius radius = skinRadius(context, DialRadius.tile);
    final bool ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

    final Widget dial = ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 1,
        child: CustomPaint(
          painter: MiniDialPainter(
            colors: own.extension<DialColors>()!,
            surface: p.surface,
            accent: p.accent,
          ),
        ),
      ),
    );
    final TextStyle name = ThemeTile.nameStyle(context).copyWith(color: p.text);
    final Widget body = widget.wide
        ? Row(
            children: <Widget>[
              SizedBox(width: 64, child: dial),
              const SizedBox(width: DialSpace.m),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(widget.theme.name, style: name),
                    const SizedBox(height: 2),
                    Text(
                      widget.theme.blurb,
                      style: own.textTheme.bodySmall!.copyWith(color: p.muted),
                    ),
                  ],
                ),
              ),
              if (widget.selected) ...<Widget>[
                const SizedBox(width: DialSpace.xs),
                StrokeIcon(DialGlyph.check, size: 22, color: p.text),
              ],
            ],
          )
        : Column(
            children: <Widget>[
              dial,
              const SizedBox(height: DialSpace.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.theme.name,
                  style: name,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          );

    return Semantics(
      button: true,
      selected: widget.selected,
      inMutuallyExclusiveGroup: true,
      label: '${widget.theme.name}. ${widget.theme.blurb}',
      excludeSemantics: true,
      onTap: widget.onTap,
      child: Stack(
        children: <Widget>[
          AnimatedContainer(
            duration: DialMotion.fadeThrough,
            curve: DialMotion.enter,
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: radius,
              // The page's accent marks the choice, so it reads on every
              // tile's ground; an unchosen tile keeps a hairline.
              border: Border.all(
                color: widget.selected ? page.primary : page.outlineVariant,
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                onTap: widget.onTap,
                onFocusChange: (bool f) => setState(() => _focused = f),
                child: Padding(
                  padding: widget.wide
                      ? const EdgeInsets.fromLTRB(14, 12, 16, 12)
                      : const EdgeInsets.fromLTRB(
                          ThemeTile.compactPadding,
                          12,
                          ThemeTile.compactPadding,
                          12,
                        ),
                  child: body,
                ),
              ),
            ),
          ),
          if (ring)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: skinRadius(context, DialRadius.tile + 4),
                    border: Border.all(
                      color: page.primary,
                      width: 2,
                      strokeAlign: 3,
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

/// The Day Dial in miniature for the theme picker: the disc, the hour
/// spokes, a day's beads in the five habit colours and the now hand.
class MiniDialPainter extends CustomPainter {
  MiniDialPainter({
    required this.colors,
    required this.surface,
    required this.accent,
  });

  final DialColors colors;
  final Color surface;
  final Color accent;

  // A sample day: habit slot and the hour of its entry.
  static const List<(int, double)> beads = <(int, double)>[
    (3, 0.7),
    (0, 7.2),
    (4, 7.6),
    (0, 9.8),
    (1, 12.8),
    (4, 13.4),
    (2, 18.7),
    (1, 19.4),
    (2, 20.8),
  ];

  // The hand at half past three in the afternoon.
  static const double nowHour = 15.5;

  Offset _at(double hour, double r) {
    // Midnight at the top, the day running clockwise.
    final double a = hour / 24 * 2 * math.pi - math.pi / 2;
    return Offset(math.cos(a) * r, math.sin(a) * r);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);

    final double disc = s * 0.47;
    canvas.drawCircle(Offset.zero, disc, Paint()..color = surface);
    canvas.drawCircle(
      Offset.zero,
      disc,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.line,
    );

    final Paint spoke = Paint()
      ..strokeCap = StrokeCap.round
      ..color = colors.spoke.withValues(alpha: colors.spoke.a * 0.5);
    for (int h = 0; h < 24; h++) {
      final bool major = h % 6 == 0;
      spoke.strokeWidth = major ? 1.4 : 0.8;
      canvas.drawLine(
        _at(h.toDouble(), s * (major ? 0.17 : 0.22)),
        _at(h.toDouble(), s * 0.40),
        spoke,
      );
    }

    final double bead = s * 0.045;
    for (final (int slot, double hour) in beads) {
      final Offset c = _at(hour, s * 0.33);
      final Color fill = colors.data[slot];
      if (colors.bead.glowAlpha > 0) {
        canvas.drawCircle(
          c,
          bead,
          Paint()
            ..color = fill.withValues(alpha: colors.bead.glowAlpha)
            ..maskFilter = MaskFilter.blur(BlurStyle.outer, bead * 0.9),
        );
      }
      canvas.drawCircle(c, bead, Paint()..color = fill);
      if (colors.bead.rimAlpha > 0) {
        canvas.drawCircle(
          c,
          bead - 0.4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.8
            ..color = colors.dataInk[slot].withValues(
              alpha: colors.bead.rimAlpha,
            ),
        );
      }
    }

    final Paint hand = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.max(1.5, s * 0.016)
      ..color = accent;
    canvas.drawLine(Offset.zero, _at(nowHour, s * 0.42), hand);
    canvas.drawCircle(Offset.zero, s * 0.035, Paint()..color = accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(MiniDialPainter old) =>
      old.colors != colors || old.surface != surface || old.accent != accent;
}
