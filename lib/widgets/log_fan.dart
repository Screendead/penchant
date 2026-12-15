import 'dart:math';
import 'dart:ui' show ImageFilter;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/writes/log_one.dart';
import 'package:tracker/design/skins/skin_shape.dart';

typedef FanHabit = ({Vice vice, HabitMark mark});

/// A disc, for the bar and the narrow rail, or a pill with its word.
enum LogButtonLook { disc, pill }

// The fan's wedges that log something other than a habit, drawn in ink.
enum _Extra { workout, weight, mood, food }

// The app's one Log button: a tap opens a fan of the habits, then Workout and
// Food. A tap on a habit's wedge logs one now, a hold opens the record dialog
// with that habit, and a press on the button dragged onto a wedge logs it on
// release.
class LogButton extends StatefulWidget {
  const LogButton({
    super.key,
    required this.habits,
    required this.onLog,
    required this.onRecord,
    required this.onFood,
    this.onWorkout,
    this.onSay,
    this.onWeight,
    this.onMood,
    this.look = LogButtonLook.disc,
  });

  final LogButtonLook look;
  final List<FanHabit> habits;
  final VoidCallback onFood;
  // Opens what can be logged of training; null hides its wedge.
  final VoidCallback? onWorkout;
  // Opens Say it to log from the fan's hub; null hides it.
  final VoidCallback? onSay;
  // Opens the weigh-in sheet from a wedge before Food; null leaves it out.
  final VoidCallback? onWeight;
  // Opens the mood wheel from a wedge before Food; null leaves it out.
  final VoidCallback? onMood;
  // [from] is where the bead leaves from, in global coordinates.
  final void Function(Vice vice, Offset from) onLog;
  // Opens the record dialog, with [vice] chosen when there is one.
  final void Function(Vice? vice) onRecord;

  static const String label = 'Log an entry';
  static const String hint = 'Tap to log now · hold for amount and time';
  static const String sayIt = 'Say it';
  static const String sayItLabel = 'Say it to log';
  static const String food = 'Food';

  /// Keys the fan's Food wedge label; the bar's Food place has the same text.
  static const Key foodWedge = Key('log-fan-food-wedge');
  static const String foodLabel = 'Log food';
  static const String workout = 'Workout';
  static const String workoutLabel = 'Log a workout';
  static const String weight = 'Weight';
  static const String weightLabel = 'Log a weigh-in';
  static const String mood = 'Mood';
  static const String moodLabel = 'Log how you feel';
  static const String word = 'Log';

  @override
  State<LogButton> createState() => _LogButtonState();
}

class _LogButtonState extends State<LogButton> {
  static const double _dragSlop = 14;

  _FanRoute? _fan;
  Offset? _down;
  bool _moved = false;

  // With nothing to choose between, food is all there is to log.
  bool get _foodOnly =>
      widget.habits.isEmpty &&
      widget.onWorkout == null &&
      widget.onWeight == null &&
      widget.onMood == null;

  Rect _anchor() {
    final RenderBox box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _open() {
    if (_fan != null) {
      return;
    }
    if (_foodOnly) {
      widget.onFood();
      return;
    }
    final _FanRoute fan = _FanRoute(
      anchor: _anchor(),
      habits: widget.habits,
      onLog: widget.onLog,
      onRecord: widget.onRecord,
      onFood: widget.onFood,
      onWorkout: widget.onWorkout,
      onSay: widget.onSay,
      onWeight: widget.onWeight,
      onMood: widget.onMood,
    );
    _fan = fan;
    Navigator.of(context).push(fan).whenComplete(() {
      if (identical(_fan, fan)) {
        _fan = null;
      }
    });
  }

  void _onDown(PointerDownEvent event) {
    _down = event.position;
    _moved = false;
    // A sheet takes its place under the finger at once; the fan is meant to
    // be dragged onto.
    if (!_foodOnly) {
      _open();
    }
  }

  void _onMove(PointerMoveEvent event) {
    final _FanRoute? fan = _fan;
    if (_down == null || fan == null) {
      return;
    }
    if ((event.position - _down!).distance > _dragSlop) {
      _moved = true;
    }
    if (_moved) {
      fan.hot.value = fan.slotAt(event.position);
    }
  }

  void _onUp(PointerUpEvent event) {
    final _FanRoute? fan = _fan;
    _down = null;
    if (fan == null || !_moved) {
      if (_foodOnly && _anchor().inflate(8).contains(event.position)) {
        _open();
      }
      return;
    }
    final int? slot = fan.slotAt(event.position);
    fan.hot.value = null;
    if (slot != null) {
      fan.choose(slot, hold: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      label: LogButton.label,
      onTap: _open,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        for (final FanHabit h in widget.habits)
          CustomSemanticsAction(label: logOneLabel(h.vice)): () =>
              widget.onLog(h.vice, _anchor().center),
        if (widget.onWorkout case final VoidCallback onWorkout)
          const CustomSemanticsAction(label: LogButton.workoutLabel): onWorkout,
        if (widget.onWeight case final VoidCallback weigh)
          const CustomSemanticsAction(label: LogButton.weightLabel): weigh,
        if (widget.onMood case final VoidCallback mood)
          const CustomSemanticsAction(label: LogButton.moodLabel): mood,
        const CustomSemanticsAction(label: LogButton.foodLabel): widget.onFood,
      },
      child: FocusableActionDetector(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _open();
              return null;
            },
          ),
        },
        child: Listener(
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: (_) => _down = null,
          child: ExcludeSemantics(
            child: SkinAnchor(
              kind: SkinAnchorKind.logButton,
              child: SkinChrome(
                part: SkinPart.logButton,
                onDown: true,
                child: widget.look == LogButtonLook.pill
                    ? _pill(scheme)
                    : SizedBox.square(
                        dimension: DialSize.logButton,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: Skin.of(context).disc,
                          ),
                          child: Center(
                            child: StrokeIcon(
                              DialGlyph.plus,
                              size: 25,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(ColorScheme scheme) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      decoration: ShapeDecoration(
        color: scheme.primary,
        shape: Skin.of(context).pill(),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          StrokeIcon(DialGlyph.plus, size: 18, color: scheme.onPrimary),
          const SizedBox(width: 8),
          Text(
            LogButton.word,
            style: DialTypeScale.label.copyWith(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _FanRoute extends PopupRoute<void> {
  _FanRoute({
    required this.anchor,
    required this.habits,
    required this.onLog,
    required this.onRecord,
    required this.onFood,
    this.onWorkout,
    this.onSay,
    this.onWeight,
    this.onMood,
  }) : extras = <_Extra>[
         if (onWorkout != null) _Extra.workout,
         if (onWeight != null) _Extra.weight,
         if (onMood != null) _Extra.mood,
         _Extra.food,
       ],
       slots = fanSlots(
         habits,
         others:
             1 +
             (onWorkout == null ? 0 : 1) +
             (onWeight == null ? 0 : 1) +
             (onMood == null ? 0 : 1),
       );

  final Rect anchor;
  final List<FanHabit> habits;
  final ({List<FanHabit> shown, bool more}) slots;
  final void Function(Vice vice, Offset from) onLog;
  final void Function(Vice? vice) onRecord;
  final VoidCallback onFood;
  final VoidCallback? onWorkout;
  final VoidCallback? onSay;
  final VoidCallback? onWeight;
  final VoidCallback? onMood;
  final ValueNotifier<int?> hot = ValueNotifier<int?>(null);

  // The wedges after the habits and More, in order: Workout, Weight, Mood,
  // then Food.
  final List<_Extra> extras;

  int get count => slots.shown.length + (slots.more ? 1 : 0) + extras.length;

  _Extra? extraAt(int slot) {
    final int k = slot - (count - extras.length);
    return k >= 0 && k < extras.length ? extras[k] : null;
  }

  bool isFood(int slot) => extraAt(slot) == _Extra.food;
  bool isWeight(int slot) => extraAt(slot) == _Extra.weight;
  bool isWorkout(int slot) => extraAt(slot) == _Extra.workout;
  bool isMood(int slot) => extraAt(slot) == _Extra.mood;

  // Set by the page once laid out: the fan's centre and scale, globally.
  Offset centre = Offset.zero;
  double scale = 1;

  int? slotAt(Offset global) => wedgeAt(global - centre, count, scale: scale);

  void choose(int slot, {required bool hold}) {
    final Vice? vice = slot < slots.shown.length
        ? slots.shown[slot].vice
        : null;
    final Offset from = centre + wedgeLabelPoint(slot, count, scale);
    if (navigator?.canPop() ?? false) {
      navigator!.pop();
    }
    if (isFood(slot)) {
      onFood();
    } else if (isMood(slot)) {
      onMood!();
    } else if (isWeight(slot)) {
      onWeight!();
    } else if (isWorkout(slot)) {
      onWorkout!();
    } else if (vice != null && !hold) {
      onLog(vice, from);
    } else {
      onRecord(vice);
    }
  }

  @override
  void dispose() {
    hot.dispose();
    super.dispose();
  }

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 200);

  @override
  Duration get reverseTransitionDuration => DialMotion.fanClose;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Material(
    type: MaterialType.transparency,
    child: _FanPage(route: this),
  );
}

class _FanPage extends StatefulWidget {
  const _FanPage({required this.route});

  final _FanRoute route;

  @override
  State<_FanPage> createState() => _FanPageState();
}

class _FanPageState extends State<_FanPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration:
        DialMotion.fanStagger * widget.route.count +
        const Duration(milliseconds: 700),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = 1;
    } else if (!_open.isAnimating && _open.value == 0) {
      _open.forward();
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  // How far wedge [i] has sprung out, from 0 to about 1.
  double _wedge(int i) {
    final Duration total = _open.duration!;
    final double seconds =
        _open.value * total.inMicroseconds / 1e6 -
        i * DialMotion.fanStagger.inMicroseconds / 1e6;
    if (_open.value >= 1) {
      return 1;
    }
    if (seconds <= 0) {
      return 0;
    }
    return SpringSimulation(DialMotion.landing, 0, 1, 0).x(seconds);
  }

  @override
  Widget build(BuildContext context) {
    final _FanRoute route = widget.route;
    final MediaQueryData media = MediaQuery.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final (:Offset centre, :double scale) = fanPlace(
      route.anchor,
      media.size,
      inset: media.padding.top,
    );
    final double reach = FanGeometry.outer * scale;
    route
      ..centre = centre
      ..scale = scale;
    final int n = route.count;
    final TextScaler labels = media.textScaler.clamp(maxScaleFactor: 1.3);
    // Under a skin with no curves the hub fills the wedges' inner edge, so
    // its line is theirs: the fan's polygon, its corners the wedges' inner
    // corners, or round in a fan of fewer than four, which is all arcs.
    final bool square = skinSquare(context);
    final int? hubSides = square && n >= 4 ? n : null;
    final ShapeBorder hub = _hubShape(context, hubSides);
    // The share of the hub's box its words may take: there, the square
    // inside the polygon's or circle's inscribed circle.
    final double face = square
        ? (hubSides == null ? 1 : cos(pi / hubSides)) / sqrt2
        : 1;

    void close() => Navigator.of(context).maybePop();

    // The route below keeps no focus: Escape closes the fan, and Tab walks
    // the wedges clockwise, then Close.
    return Actions(
      actions: <Type, Action<Intent>>{
        DismissIntent: CallbackAction<DismissIntent>(
          onInvoke: (_) {
            close();
            return null;
          },
        ),
      },
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: 'Close',
                  onTap: () => Navigator.of(context).pop(),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                      child: ColoredBox(color: colors.scrim),
                    ),
                  ),
                ),
              ),
              Positioned(
                // Centred over the fan, in as much width as both sides have.
                left: max(
                  DialSpace.m,
                  2 * centre.dx - media.size.width + DialSpace.m,
                ),
                right: max(
                  DialSpace.m,
                  media.size.width - 2 * centre.dx + DialSpace.m,
                ),
                // Clear of the spokes' tips, growing up with the text size.
                bottom: media.size.height - (centre.dy - reach - 32),
                child: Center(child: _Hint(scheme: scheme)),
              ),
              AnimatedBuilder(
                animation: Listenable.merge(<Listenable>[_open, route.hot]),
                builder: (BuildContext context, _) => Stack(
                  children: <Widget>[
                    for (int k = 0; k < n; k++)
                      FocusTraversalOrder(
                        order: NumericFocusOrder(k.toDouble()),
                        child: _placedWedge(
                          context,
                          k,
                          n,
                          centre,
                          scale,
                          labels,
                        ),
                      ),
                    Positioned.fromRect(
                      rect: Rect.fromCircle(center: centre, radius: reach + 18),
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: (_open.value * 3).clamp(0, 1),
                          child: CustomPaint(
                            painter: _SpokesPainter(
                              count: n,
                              scale: scale,
                              color: scheme.onSurface.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned.fromRect(
                rect: Rect.fromCircle(
                  center: centre,
                  radius: (FanGeometry.inner - (square ? 0 : 6)) * scale,
                ),
                child: route.onSay == null
                    ? IgnorePointer(
                        child: _FanHub(
                          scheme: scheme,
                          colors: colors,
                          shape: hub,
                          face: face,
                        ),
                      )
                    : FocusTraversalOrder(
                        order: NumericFocusOrder(n - 0.5),
                        child: _SayHub(
                          scheme: scheme,
                          colors: colors,
                          shape: hub,
                          face: face,
                          onTap: () {
                            Navigator.of(context).pop();
                            route.onSay!();
                          },
                        ),
                      ),
              ),
              Positioned.fromRect(
                rect: route.anchor,
                child: FocusTraversalOrder(
                  order: NumericFocusOrder(n.toDouble()),
                  child: Semantics(
                    button: true,
                    label: 'Close',
                    excludeSemantics: true,
                    // The Log button turned to paper, in its own shape.
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: Skin.of(context).pill(),
                        shadows: DialShadows.logButton(
                          Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      child: Material(
                        color: scheme.surfaceContainerLow,
                        shape: Skin.of(
                          context,
                        ).pill(BorderSide(color: colors.line)),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: close,
                          customBorder: Skin.of(context).pill(),
                          child: Center(
                            child: StrokeIcon(
                              DialGlyph.close,
                              size: 25,
                              color: scheme.onSurface,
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
        ),
      ),
    );
  }

  Widget _placedWedge(
    BuildContext context,
    int k,
    int n,
    Offset centre,
    double scale,
    TextScaler labels,
  ) {
    final _FanRoute route = widget.route;
    final double v = _wedge(k);
    final double box = (FanGeometry.outer + 8) * scale;
    final Offset rise = (route.anchor.center - centre) * (1 - v);
    final FanHabit? habit = k < route.slots.shown.length
        ? route.slots.shown[k]
        : null;
    final bool hot = route.hot.value == k;
    // The wedge's own outline and bounds inside the fan's box, for a skin.
    final Path outline = wedgePath(
      k,
      n,
      scale,
      straight: skinSquare(context),
    ).shift(Offset(box, box));
    final Rect bounds = outline.getBounds();

    return Positioned.fromRect(
      rect: Rect.fromCircle(center: centre, radius: box),
      child: Opacity(
        opacity: (v * 1.6).clamp(0, 1),
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(rise.dx, rise.dy, 0, 1)
            ..rotateZ(-14 * pi / 180 * (1 - v))
            ..scaleByDouble(
              (0.2 + 0.8 * v) * (hot ? 1.04 : 1),
              (0.2 + 0.8 * v) * (hot ? 1.04 : 1),
              1,
              1,
            ),
          child: SkinChrome(
            part: SkinPart.fanTile,
            shaped: true,
            radius: 0,
            inset: EdgeInsets.fromLTRB(
              bounds.left,
              bounds.top,
              box * 2 - bounds.right,
              box * 2 - bounds.bottom,
            ),
            shape: outline,
            index: k,
            count: n,
            label: route.isFood(k)
                ? 'food'
                : route.isMood(k)
                ? 'mood'
                : route.isWeight(k)
                ? 'weight'
                : route.isWorkout(k)
                ? 'workout'
                : habit?.vice.name ?? 'more',
            child: _Wedge(
              key: ValueKey<String>(
                'fan-wedge-${route.isFood(k)
                    ? 'food'
                    : route.isMood(k)
                    ? 'mood'
                    : route.isWeight(k)
                    ? 'weight'
                    : route.isWorkout(k)
                    ? 'workout'
                    : habit?.vice.id ?? 'more'}',
              ),
              food: route.isFood(k),
              mood: route.isMood(k),
              weight: route.isWeight(k),
              workout: route.isWorkout(k),
              index: k,
              count: n,
              scale: scale,
              habit: habit,
              labels: labels,
              onTap: () => route.choose(k, hold: false),
              onHold: () {
                HapticFeedback.mediumImpact();
                route.choose(k, hold: true);
              },
            ),
          ),
        ),
      ),
    );
  }
}

// One wedge of the fan. It is hit only inside its own shape. With a keyboard,
// Enter or Space on a focused wedge does what a tap does.
class _Wedge extends StatefulWidget {
  const _Wedge({
    super.key,
    required this.index,
    required this.count,
    required this.scale,
    required this.habit,
    required this.labels,
    required this.onTap,
    required this.onHold,
    this.food = false,
    this.mood = false,
    this.weight = false,
    this.workout = false,
  });

  final bool food;
  final bool mood;
  final bool weight;
  final bool workout;
  final int index;
  final int count;
  final double scale;
  final FanHabit? habit;
  final TextScaler labels;
  final VoidCallback onTap;
  final VoidCallback onHold;

  static String amount(UnitWords unit) =>
      '+${unit.label(defaultQuantity)}'.replaceAll(RegExp(r'minutes?'), 'min');

  @override
  State<_Wedge> createState() => _WedgeState();
}

class _WedgeState extends State<_Wedge> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final int index = widget.index;
    final int count = widget.count;
    final double scale = widget.scale;
    final FanHabit? habit = widget.habit;
    final TextScaler labels = widget.labels;
    final VoidCallback onTap = widget.onTap;
    final VoidCallback onHold = widget.onHold;
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Vice? vice = habit?.vice;
    final bool food = widget.food;
    final bool mood = widget.mood;
    final bool weight = widget.weight;
    final bool workout = widget.workout;
    // Food, Mood, Weight and Workout are drawn alike, in ink: colour means
    // habits.
    final bool ink = food || mood || weight || workout;
    // A skin with no curves draws each wedge's one line itself, and the
    // inner edge as a chord to meet the hub's sides.
    final bool square = skinSquare(context);
    final String name = food
        ? LogButton.food
        : mood
        ? LogButton.mood
        : weight
        ? LogButton.weight
        : workout
        ? LogButton.workout
        : vice?.name ?? 'More';
    final String detail = vice == null
        ? 'all habits'
        : _Wedge.amount(vice.units);
    final double chord =
        2 *
        FanGeometry.labelRadius(count) *
        scale *
        sin(pi / max(count, 2)) *
        0.9;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Offset middle = constraints.biggest.center(Offset.zero);
        final Offset label = middle + wedgeLabelPoint(index, count, scale);
        final double width = min(chord, 104 * scale);

        return Semantics(
          button: true,
          label: weight
              ? LogButton.weightLabel
              : food
              ? LogButton.foodLabel
              : mood
              ? LogButton.moodLabel
              : workout
              ? LogButton.workoutLabel
              : vice == null
              ? 'More habits'
              : logOneLabel(vice),
          hint: vice == null ? null : 'Hold to set amount and time',
          onTap: onTap,
          onLongPress: onHold,
          excludeSemantics: true,
          // The mock-up outlines each wedge with a 3 pt stroke of the ground
          // centred on its edge; this paints the half outside the wedge.
          child: CustomPaint(
            painter: _HaloPainter(
              index: index,
              count: count,
              scale: scale,
              straight: square,
              color: scheme.surface,
            ),
            // Inside the clip, so the detector's mouse region takes no hits
            // outside the wedge.
            child: ClipPath(
              clipper: _WedgeClipper(index, count, scale, straight: square),
              child: FocusableActionDetector(
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      onTap();
                      return null;
                    },
                  ),
                },
                onShowFocusHighlight: (bool on) =>
                    setState(() => _focused = on),
                child: RawGestureDetector(
                  behavior: HitTestBehavior.opaque,
                  gestures: <Type, GestureRecognizerFactory>{
                    TapGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          TapGestureRecognizer
                        >(
                          TapGestureRecognizer.new,
                          (TapGestureRecognizer t) => t.onTap = onTap,
                        ),
                    LongPressGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          LongPressGestureRecognizer
                        >(
                          () => LongPressGestureRecognizer(
                            duration: DialMotion.holdForAmount,
                          ),
                          (LongPressGestureRecognizer l) =>
                              l.onLongPress = onHold,
                        ),
                  },
                  child: CustomPaint(
                    painter: _WedgePainter(
                      index: index,
                      count: count,
                      scale: scale,
                      straight: square,
                      fill: habit == null
                          ? scheme.surfaceContainerLow
                          : colors.habit(habit.mark),
                      rim: ink
                          ? scheme.onSurface
                          : habit == null
                          ? colors.line
                          : colors
                                .habitInk(habit.mark)
                                .withValues(alpha: colors.bead.rimAlpha),
                      rimWidth: square
                          ? 0
                          : ink
                          ? 1.5
                          : habit == null
                          ? 1
                          : colors.bead.rimWidth,
                      gap: scheme.surface,
                      focus: _focused ? scheme.primary : null,
                    ),
                    child: Stack(
                      children: <Widget>[
                        Positioned(
                          left: label.dx - width / 2,
                          // The mock-up sets the two lines a little high.
                          top: label.dy - 3.5 - 60,
                          height: 120,
                          width: width,
                          child: MediaQuery(
                            data: MediaQuery.of(
                              context,
                            ).copyWith(textScaler: labels),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: <Widget>[
                                if (ink)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 2),
                                    child: TrainIcon(
                                      food
                                          ? TrainGlyph.food
                                          : mood
                                          ? TrainGlyph.mood
                                          : weight
                                          ? TrainGlyph.scale
                                          : TrainGlyph.dumbbell,
                                      size: 18,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                Text(
                                  name,
                                  key: food ? LogButton.foodWedge : null,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  // A long name steps down, as the mock-up's
                                  // does past 11 characters.
                                  style: DialTypeScale.label.copyWith(
                                    fontSize: name.length > 11 ? 11 : 12.5,
                                    height: 1.2,
                                    color: habit == null
                                        ? scheme.onSurface
                                        : colors.wedgeInk,
                                  ),
                                ),
                                if (!ink)
                                  Text(
                                    detail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: DialTypeScale.monoM.copyWith(
                                      fontSize: 11,
                                      height: 1.3,
                                      color: habit == null
                                          ? colors.muted
                                          : colors.wedgeInk,
                                    ),
                                  ),
                              ],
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
      },
    );
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter({
    required this.index,
    required this.count,
    required this.scale,
    required this.straight,
    required this.color,
  });

  final int index;
  final int count;
  final double scale;
  final bool straight;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    wedgePath(
      index,
      count,
      scale,
      straight: straight,
    ).shift(size.center(Offset.zero)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3
      ..color = color,
  );

  // Every wedge's box covers the whole fan, so the halo takes no hits; the
  // wedge under it would not get them.
  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_HaloPainter old) =>
      old.color != color ||
      old.straight != straight ||
      old.scale != scale ||
      old.index != index ||
      old.count != count;
}

class _WedgeClipper extends CustomClipper<Path> {
  _WedgeClipper(this.index, this.count, this.scale, {required this.straight});

  final int index;
  final int count;
  final double scale;
  final bool straight;

  @override
  Path getClip(Size size) => wedgePath(
    index,
    count,
    scale,
    straight: straight,
  ).shift(size.center(Offset.zero));

  @override
  bool shouldReclip(_WedgeClipper old) =>
      old.index != index ||
      old.count != count ||
      old.scale != scale ||
      old.straight != straight;
}

class _WedgePainter extends CustomPainter {
  _WedgePainter({
    required this.index,
    required this.count,
    required this.scale,
    required this.straight,
    required this.fill,
    required this.rim,
    required this.rimWidth,
    required this.gap,
    this.focus,
  });

  final int index;
  final int count;
  final double scale;
  final bool straight;
  final Color fill;
  final Color rim;
  final double rimWidth;
  final Color gap;
  // The keyboard focus ring's colour, while the wedge has focus.
  final Color? focus;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = wedgePath(
      index,
      count,
      scale,
      straight: straight,
    ).shift(size.center(Offset.zero));
    canvas.drawPath(path, Paint()..color = fill);
    canvas.save();
    canvas.clipPath(path);
    // The ground's gap between wedges, then the rim inside it; clipped to the
    // wedge, each stroke shows only its inner half.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3
        ..color = gap,
    );
    if (rimWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3 + 2 * rimWidth
          ..color = rim,
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3
          ..color = gap,
      );
    }
    if (focus case final Color ring) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3 + 2 * 3
          ..color = ring,
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3
          ..color = gap,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WedgePainter old) =>
      old.fill != fill ||
      old.rim != rim ||
      old.gap != gap ||
      old.focus != focus ||
      old.straight != straight ||
      old.scale != scale ||
      old.index != index ||
      old.count != count;
}

class _SpokesPainter extends CustomPainter {
  _SpokesPainter({
    required this.count,
    required this.scale,
    required this.color,
  });

  final int count;
  final double scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (count < 2) {
      return;
    }
    final Offset c = size.center(Offset.zero);
    final Paint paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (int k = 0; k < count; k++) {
      final double a = wedgeStart(k, count);
      canvas.drawLine(
        c + Offset(cos(a), sin(a)) * FanGeometry.inner * scale,
        c + Offset(cos(a), sin(a)) * (FanGeometry.outer + 16) * scale,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SpokesPainter old) =>
      old.count != count || old.scale != scale || old.color != color;
}

// The hub's shape: the theme's circle, or under a skin with no curves a
// polygon of [sides] (a circle where null) in one line of the wedges' ink.
ShapeBorder _hubShape(BuildContext context, int? sides) {
  if (!skinSquare(context)) {
    return Skin.of(context).circle();
  }
  final BorderSide line = BorderSide(
    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.75),
    width: 1.2,
    strokeAlign: BorderSide.strokeAlignCenter,
  );
  return sides == null ? CircleBorder(side: line) : _HubBorder(sides, line);
}

// A regular polygon filling its box's inscribed circle, a corner on each of
// the fan's spokes (wedgeStart), its side drawn on the edge, over the
// wedges' own line there.
class _HubBorder extends ShapeBorder {
  const _HubBorder(this.sides, this.side);

  final int sides;
  final BorderSide side;

  Path _polygon(Rect rect, double inset) {
    final double r = rect.shortestSide / 2 - inset / cos(pi / sides);
    final Path path = Path();
    for (int k = 0; k < sides; k++) {
      final double a = wedgeStart(k, sides);
      final Offset p = rect.center + Offset(cos(a), sin(a)) * r;
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _polygon(rect, 0);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _polygon(rect, side.width);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) {
      return;
    }
    canvas.drawPath(_polygon(rect, 0), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) => _HubBorder(sides, side.scale(t));

  @override
  bool operator ==(Object other) =>
      other is _HubBorder && other.sides == sides && other.side == side;

  @override
  int get hashCode => Object.hash(sides, side);
}

class _FanHub extends StatelessWidget {
  const _FanHub({
    required this.scheme,
    required this.colors,
    required this.shape,
    required this.face,
  });

  final ColorScheme scheme;
  final DialColors colors;
  final ShapeBorder shape;
  final double face;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: skinSquare(context)
        ? ShapeDecoration(color: scheme.surfaceContainerLow, shape: shape)
        : BoxDecoration(
            color: scheme.surfaceContainerLow,
            shape: Skin.of(context).disc,
          ),
    child: _hubFace(
      face,
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                formatClock(clock.now()),
                style: DialTypeScale.monoM.copyWith(color: scheme.onSurface),
              ),
              Text(
                'now',
                style: DialTypeScale.bodyS.copyWith(
                  fontSize: 10,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// The hub as a button: Say it to log, in place of the clock.
class _SayHub extends StatelessWidget {
  const _SayHub({
    required this.scheme,
    required this.colors,
    required this.shape,
    required this.face,
    required this.onTap,
  });

  final ColorScheme scheme;
  final DialColors colors;
  final ShapeBorder shape;
  final double face;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: LogButton.sayItLabel,
    excludeSemantics: true,
    onTap: onTap,
    child: _hitInside(
      context,
      shape,
      Material(
        color: scheme.surfaceContainerLow,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('fan-say-it'),
          onTap: onTap,
          customBorder: shape,
          child: _hubFace(
            face,
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    StrokeIcon(
                      DialGlyph.mic,
                      size: 22,
                      color: scheme.onSurface,
                    ),
                    Text(
                      LogButton.sayIt,
                      style: DialTypeScale.bodyS.copyWith(
                        fontSize: 10,
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// The hub's words in the middle [face] of its box, or the whole box at 1.
Widget _hubFace(double face, Widget child) => face < 1
    ? Center(
        child: FractionallySizedBox(
          widthFactor: face,
          heightFactor: face,
          child: child,
        ),
      )
    : child;

// Under a skin with no curves the hub takes touches only inside its own
// shape: its box's corners would reach over the wedges.
Widget _hitInside(BuildContext context, ShapeBorder shape, Widget child) =>
    skinSquare(context)
    ? ClipPath.shape(shape: shape, clipBehavior: Clip.none, child: child)
    : child;

class _Hint extends StatelessWidget {
  const _Hint({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    const TextStyle bold = TextStyle(fontWeight: FontWeight.w600);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.surfaceContainerLow,
        shape: Skin.of(context).pill(),
        shadows: DialShadows.pop(Theme.of(context).brightness),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        child: Text.rich(
          const TextSpan(
            children: <InlineSpan>[
              TextSpan(text: 'Tap', style: bold),
              TextSpan(text: ' to log now · '),
              TextSpan(text: 'hold', style: bold),
              TextSpan(text: ' for amount and time'),
            ],
          ),
          textAlign: TextAlign.center,
          style: DialTypeScale.bodyS.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
