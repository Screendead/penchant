import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_wheel_layout.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

/// Words the wheel shows and says.
abstract final class MoodWheelCopy {
  static const String label =
      'Feelings wheel. Touch a family; further from the centre is stronger.';
  static const String hint = 'Picks this family, with no strength';
  static const String outIsStronger1 = 'Out is';
  static const String outIsStronger2 = 'stronger';
  static const String letGo1 = 'Let go';
  static const String letGo2 = 'to cancel';
  static const String second1 = 'Second';
  static const String second2 = 'feeling';
  static const String noStrength = 'no strength';
}

/// How far the wheel may grow, in points.
const double moodWheelMaxSide = 330;

/// Seven fixed wedges, one a family, that never move. One touch names a
/// family by its angle and a strength by its distance from the centre (five
/// bands), and lifting picks it; lifting in the hub or off the rim cancels.
/// With a keyboard or a screen reader each wedge is a button that picks its
/// family with no strength. The wheel holds no log: [onPick] and [onCancel]
/// say what happened, and [feelings] is what to show.
class MoodWheel extends StatefulWidget {
  const MoodWheel({
    super.key,
    required this.feelings,
    required this.active,
    required this.onPick,
    this.onCancel,
    this.armed = false,
    this.cantSay = false,
  });

  final List<MoodFeeling> feelings;
  final int active;
  final bool armed;
  final bool cantSay;
  final void Function(String family, int? strength, MoodTouch? touch) onPick;
  final ValueChanged<MoodWheelZone>? onCancel;

  /// Keys each wedge by its family, for tests and the keyboard path.
  static Key wedgeKey(String family) => ValueKey<String>('mood-wedge-$family');

  @override
  State<MoodWheel> createState() => _MoodWheelState();
}

class _MoodWheelState extends State<MoodWheel> {
  MoodWheelHit? _live;
  int? _focused;

  List<MoodFamilyDef> get _families =>
      <MoodFamilyDef>[...moodFamilies]
        ..sort((MoodFamilyDef a, MoodFamilyDef b) => a.order - b.order);

  void _move(MoodWheelShape shape, Offset local) {
    final MoodWheelHit hit = shape.hit(local);
    final MoodWheelHit? was = _live;
    if (hit.zone == MoodWheelZone.wheel &&
        (was == null ||
            was.zone != MoodWheelZone.wheel ||
            was.index != hit.index ||
            was.strength != hit.strength)) {
      HapticFeedback.selectionClick();
    }
    setState(() => _live = hit);
  }

  void _end(bool cancelled) {
    final MoodWheelHit? hit = _live;
    setState(() => _live = null);
    if (hit == null) return;
    if (!cancelled && hit.zone == MoodWheelZone.wheel) {
      HapticFeedback.lightImpact();
      widget.onPick(_families[hit.index].id, hit.strength, hit.touch);
    } else {
      widget.onCancel?.call(cancelled ? MoodWheelZone.off : hit.zone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final MoodColors colors = MoodColors.of(context);
    final DialColors dial = DialColors.of(context);
    final bool square = skinSquare(context);
    final List<MoodFamilyDef> families = _families;
    final TextScaler labels = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 1.3);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double side = math.min(
          moodWheelMaxSide,
          constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : moodWheelMaxSide,
        );
        final MoodWheelShape shape = MoodWheelShape(
          side,
          families.length,
          straight: square,
        );
        // The strongest band each family's saved feelings light.
        final Map<String, int> lit = <String, int>{};
        for (final MoodFeeling f in widget.feelings) {
          if (f.strength case final int s) {
            lit[f.family] = math.max(lit[f.family] ?? 0, s);
          }
        }
        final MoodWheelHit? live = _live;

        return Semantics(
          container: true,
          label: MoodWheelCopy.label,
          explicitChildNodes: true,
          child: Center(
            child: SizedBox.square(
              dimension: side,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: <Type, GestureRecognizerFactory>{
                  _WheelTouch:
                      GestureRecognizerFactoryWithHandlers<_WheelTouch>(
                        () => _WheelTouch(debugOwner: this),
                        (_WheelTouch t) => t
                          ..accepts = ((Offset p) =>
                              shape.hit(p).zone == MoodWheelZone.wheel)
                          ..onDown = ((Offset p) => _move(shape, p))
                          ..onMove = ((Offset p) => _move(shape, p))
                          ..onEnd = _end,
                      ),
                },
                child: Stack(
                  children: <Widget>[
                    for (int i = 0; i < families.length; i++)
                      _wedge(
                        context,
                        shape,
                        i,
                        families[i],
                        colors.family(families[i].id),
                        lit: lit[families[i].id] ?? 0,
                        live:
                            live != null &&
                                live.zone == MoodWheelZone.wheel &&
                                live.index == i
                            ? live.strength!
                            : 0,
                        gap: scheme.surface,
                        focus: scheme.primary,
                        ink: scheme.onSurface,
                        labels: labels,
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _OverlayPainter(
                            shape: shape,
                            feelings: widget.feelings,
                            live: live,
                            ink: scheme.onSurface,
                            ground: scheme.surface,
                            line: dial.line,
                          ),
                        ),
                      ),
                    ),
                    _hub(context, shape, families, labels),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _wedge(
    BuildContext context,
    MoodWheelShape shape,
    int i,
    MoodFamilyDef family,
    MoodHue hue, {
    required int lit,
    required int live,
    required Color gap,
    required Color focus,
    required Color ink,
    required TextScaler labels,
  }) {
    final Path outline = shape.wedge(i);
    final Rect bounds = outline.getBounds();
    final Offset label = shape.labelPoint(i);
    final double width =
        2 *
        (shape.inner + MoodWheelGeometry.labelBands * shape.band) *
        math.sin(math.pi / shape.count) *
        0.85;
    void pick() => widget.onPick(family.id, null, null);

    return Positioned.fill(
      child: SkinChrome(
        key: MoodWheel.wedgeKey(family.id),
        // A wedge of a wheel, dressed as each skin dresses the Log fan's.
        part: SkinPart.fanTile,
        shaped: true,
        radius: 0,
        inset: EdgeInsets.fromLTRB(
          bounds.left,
          bounds.top,
          shape.side - bounds.right,
          shape.side - bounds.bottom,
        ),
        shape: outline,
        index: i,
        count: shape.count,
        label: 'mood',
        child: Semantics(
          button: true,
          label: family.label,
          hint: MoodWheelCopy.hint,
          selected: widget.feelings.any(
            (MoodFeeling f) => f.family == family.id,
          ),
          onTap: pick,
          excludeSemantics: true,
          child: ClipPath(
            clipper: _PathClipper(outline),
            child: FocusableActionDetector(
              actions: <Type, Action<Intent>>{
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    pick();
                    return null;
                  },
                ),
              },
              onShowFocusHighlight: (bool on) =>
                  setState(() => _focused = on ? i : null),
              child: CustomPaint(
                painter: _WedgePainter(
                  shape: shape,
                  index: i,
                  wash: hue.wash,
                  fill: hue.fill,
                  lit: live > 0 ? 0 : lit,
                  live: live,
                  gap: gap,
                  focus: _focused == i ? focus : null,
                ),
                child: Stack(
                  children: <Widget>[
                    Positioned(
                      left: label.dx - width / 2,
                      top: label.dy - 30,
                      width: width,
                      height: 60,
                      // A wide face at large text shrinks to the wedge.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          family.label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          textAlign: TextAlign.center,
                          textScaler: labels,
                          style: DialTypeScale.label.copyWith(
                            fontSize: 13,
                            height: 1.1,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hub(
    BuildContext context,
    MoodWheelShape shape,
    List<MoodFamilyDef> families,
    TextScaler labels,
  ) {
    final DialColors dial = DialColors.of(context);
    final MoodWheelHit? live = _live;
    final MoodFeeling? active =
        widget.active >= 0 && widget.active < widget.feelings.length
        ? widget.feelings[widget.active]
        : null;
    final (String, String) words = live != null
        ? live.zone == MoodWheelZone.wheel
              ? (
                  families[live.index].label,
                  moodStrengthWord(live.strength) ?? '',
                )
              : (MoodWheelCopy.letGo1, MoodWheelCopy.letGo2)
        : widget.armed
        ? (MoodWheelCopy.second1, MoodWheelCopy.second2)
        : widget.cantSay
        ? (moodCantSayLabel, '')
        : active == null
        ? (MoodWheelCopy.outIsStronger1, MoodWheelCopy.outIsStronger2)
        : (
            moodFamilyLabel(active.family),
            moodStrengthWord(active.strength) ?? MoodWheelCopy.noStrength,
          );
    final double r = shape.hub - 3;
    // The hub repeats what the header and the feelings row say.
    return Positioned.fromRect(
      rect: Rect.fromCircle(center: shape.centre, radius: r),
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: r * 1.7,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    words.$1,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.noScaling,
                    style: DialTypeScale.label.copyWith(
                      fontSize: 12,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (words.$2.isNotEmpty)
                    Text(
                      words.$2,
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: DialTypeScale.bodyS.copyWith(
                        fontSize: 10,
                        height: 1.15,
                        color: dial.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Claims a touch that lands on the wedges at once, so the sheet's scroll and
// drag-to-close never take it; a touch on the hub or past the rim is left to
// them.
class _WheelTouch extends OneSequenceGestureRecognizer {
  _WheelTouch({super.debugOwner});

  bool Function(Offset local) accepts = _never;
  ValueChanged<Offset>? onDown;
  ValueChanged<Offset>? onMove;
  // True when the touch was taken away rather than lifted.
  ValueChanged<bool>? onEnd;
  int? _pointer;

  static bool _never(Offset _) => false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      _pointer == null &&
      super.isPointerAllowed(event) &&
      accepts(event.localPosition);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pointer = event.pointer;
    resolve(GestureDisposition.accepted);
    onDown?.call(event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _pointer) return;
    if (event is PointerMoveEvent) {
      onMove?.call(event.localPosition);
    } else if (event is PointerUpEvent) {
      onMove?.call(event.localPosition);
      _finish(cancelled: false);
    } else if (event is PointerCancelEvent) {
      _finish(cancelled: true);
    }
  }

  void _finish({required bool cancelled}) {
    final int? pointer = _pointer;
    _pointer = null;
    if (pointer != null) {
      onEnd?.call(cancelled);
      stopTrackingPointer(pointer);
    }
  }

  @override
  void rejectGesture(int pointer) => _finish(cancelled: true);

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'mood wheel touch';
}

class _PathClipper extends CustomClipper<Path> {
  _PathClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(_PathClipper old) => true;
}

class _WedgePainter extends CustomPainter {
  _WedgePainter({
    required this.shape,
    required this.index,
    required this.wash,
    required this.fill,
    required this.lit,
    required this.live,
    required this.gap,
    required this.focus,
  });

  final MoodWheelShape shape;
  final int index;
  final Color wash;
  final Color fill;
  final int lit;
  final int live;
  final Color gap;
  final Color? focus;

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = shape.wedge(index);
    canvas.drawPath(outline, Paint()..color = wash);
    final Paint band = Paint()..color = fill;
    final Paint touching = Paint()..color = fill.withValues(alpha: 0.75);
    for (int k = 1; k <= MoodWheelGeometry.bands; k++) {
      if (k <= live) {
        canvas.drawPath(shape.bandOf(index, k), touching);
      } else if (k <= lit) {
        canvas.drawPath(shape.bandOf(index, k), band);
      }
    }
    // The ground between wedges, as the prototype strokes it.
    canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = gap,
    );
    if (focus case final Color f) {
      canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = f,
      );
    }
  }

  @override
  bool shouldRepaint(_WedgePainter old) =>
      old.shape.side != shape.side ||
      old.shape.straight != shape.straight ||
      old.wash != wash ||
      old.fill != fill ||
      old.lit != lit ||
      old.live != live ||
      old.gap != gap ||
      old.focus != focus;
}

// The strength rings, the hub's disc and the marks where each feeling was
// placed, over the wedges.
class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.shape,
    required this.feelings,
    required this.live,
    required this.ink,
    required this.ground,
    required this.line,
  });

  final MoodWheelShape shape;
  final List<MoodFeeling> feelings;
  final MoodWheelHit? live;
  final Color ink;
  final Color ground;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.withValues(alpha: 0.18);
    for (int k = 1; k < MoodWheelGeometry.bands; k++) {
      for (final PathMetric m in shape.ring(k).computeMetrics()) {
        for (double d = 0; d < m.length; d += 6) {
          canvas.drawPath(m.extractPath(d, d + 2), ring);
        }
      }
    }
    final Path hub = shape.hubPath();
    canvas
      ..drawPath(hub, Paint()..color = ground)
      ..drawPath(
        hub,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = line,
      );
    final MoodWheelHit? now = live;
    if (now != null) {
      canvas.drawCircle(
        shape.pointOf(now.touch),
        6,
        Paint()..color = ink.withValues(alpha: 0.35),
      );
      canvas.drawCircle(
        shape.pointOf(now.touch),
        6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ink,
      );
      return;
    }
    for (int i = 0; i < feelings.length; i++) {
      final MoodTouch? touch = feelings[i].touch;
      if (touch == null) continue;
      final Offset at = shape.pointOf(touch);
      canvas.drawCircle(
        at,
        8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = ink,
      );
      if (feelings.length > 1) {
        final TextPainter number = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: DialTypeScale.label.copyWith(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        number.paint(canvas, at - Offset(number.width / 2, number.height / 2));
        number.dispose();
      }
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter old) =>
      old.shape.side != shape.side ||
      old.shape.straight != shape.straight ||
      old.feelings != feelings ||
      old.live != live ||
      old.ink != ink ||
      old.ground != ground ||
      old.line != line;
}
