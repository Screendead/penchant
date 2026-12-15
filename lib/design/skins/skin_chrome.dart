import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Dresses one of the app's own components in the theme's skin: the skin's
/// paint under and over it (free to overhang, since this sits outside the
/// component's own clip), and its answer to a press. Where the skin does not
/// dress [part] this is [child] itself, so Paper's tree is untouched.
class SkinChrome extends StatelessWidget {
  const SkinChrome({
    super.key,
    required this.part,
    required this.child,
    this.radius,
    this.interactive = true,
    this.onTap = false,
    this.onDown = false,
    this.shaped = false,
    this.states = const <WidgetState>{},
    this.inset = EdgeInsets.zero,
    this.fill,
    this.index,
    this.count,
    this.label,
    this.shape,
  });

  final SkinPart part;
  final Widget child;
  // What the component fills itself with, for the skin to know (a card's
  // tint); and which of a set it is.
  final Color? fill;
  final int? index;
  final int? count;
  final String? label;
  // The component's outline in its own box, where that is not its box.
  final Path? shape;
  // Where the component's drawn shape sits inside its box (a tap target
  // larger than the disc it shows).
  final EdgeInsets inset;
  // The component's corner radius; null is a pill or a circle.
  final double? radius;
  // False for a surface that is not pressed (the bar, a sheet).
  final bool interactive;
  // For a surface people also scroll by (a card): it answers a tap, when the
  // finger lifts where it landed, and not a touch that turns into a drag or
  // that a dressed control inside it has already answered.
  final bool onTap;
  // For a control that acts as the finger lands (the Log button opens its
  // fan): its press begins then too. Any other begins once the touch has
  // stayed put a moment or lifted, so a scroll starting on it says nothing.
  final bool onDown;
  // For a component hit only inside a shape of its own that is not its box
  // (a wedge of the fan): a touch counts only where the component takes it.
  final bool shaped;
  final Set<WidgetState> states;

  @override
  Widget build(BuildContext context) {
    final SkinTheme? theme = SkinTheme.maybeOf(context);
    if (theme == null || !theme.skin.skins(part)) return child;
    final Widget inner = theme.skin.keepsInk(part)
        ? child
        : Theme(data: _quiet(Theme.of(context)), child: child);
    return _Dressed(
      skin: theme.skin,
      palette: theme.palette,
      part: part,
      // A pill or circle (null) is square too under a skin with no curves.
      radius: radius == null
          ? (theme.skin.square ? 0 : null)
          : theme.skin.corner(radius!),
      interactive: interactive && !states.contains(WidgetState.disabled),
      onTap: onTap,
      onDown: onDown,
      shaped: shaped,
      states: states,
      room: inset,
      look: null,
      clipped: false,
      fill: fill,
      index: index,
      count: count,
      label: label,
      shape: shape,
      child: inner,
    );
  }
}

// The theme with Material's ink taken out, for what a dressed part holds:
// one for each theme, so nothing under it rebuilds for a new copy.
final Expando<ThemeData> _quietThemes = Expando<ThemeData>();

ThemeData _quiet(ThemeData theme) {
  const ButtonStyle still = ButtonStyle(
    overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
  );
  return _quietThemes[theme] ??= theme.copyWith(
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    hoverColor: Colors.transparent,
    textButtonTheme: TextButtonThemeData(
      style: theme.textButtonTheme.style
          ?.merge(still)
          .copyWith(
            overlayColor: still.overlayColor,
            splashFactory: still.splashFactory,
          ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: theme.iconButtonTheme.style?.copyWith(
        overlayColor: still.overlayColor,
        splashFactory: still.splashFactory,
      ),
    ),
  );
}

/// The shape a skinned Material button's Material takes: its whole box, with
/// no edge of its own, so the skin's pill and what overhangs it are drawn
/// inside the box's clip.
class SkinButtonBox extends OutlinedBorder {
  const SkinButtonBox();

  @override
  OutlinedBorder copyWith({BorderSide? side}) => this;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
}

/// What a skinned Material button's `backgroundBuilder` returns: the pill
/// (inset by the skin's buttonRoom), the skin's paint over it and the press.
/// A call site that sets its own shape keeps its Material, and the skin
/// paints inside that clip.
class SkinButtonChrome extends StatelessWidget {
  const SkinButtonChrome({
    super.key,
    required this.part,
    required this.states,
    required this.child,
    this.fill,
  });

  final SkinPart part;
  final Set<WidgetState> states;
  final Widget child;
  // A filled button in a colour of its own (see filledIn).
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final SkinTheme? theme = SkinTheme.maybeOf(context);
    if (theme == null) return child;
    final DialPalette p = theme.palette;
    // The button whose backgroundBuilder returned this.
    ButtonStyleButton? button;
    context.visitAncestorElements((Element e) {
      if (e.widget case final ButtonStyleButton b) button = b;
      return button == null && e.widget is! SkinButtonChrome;
    });
    ButtonStyle? own, themed;
    if (button != null) {
      own = button!.style;
      themed = switch (button!) {
        FilledButton() => FilledButtonTheme.of(context).style,
        OutlinedButton() => OutlinedButtonTheme.of(context).style,
        ElevatedButton() => ElevatedButtonTheme.of(context).style,
        TextButton() => TextButtonTheme.of(context).style,
        _ => null,
      };
    }
    // A text or icon button is never boxed: its Material stays whatever the
    // call site made it, and the skin paints within.
    final bool ownShape =
        own?.shape != null ||
        part == SkinPart.textButton ||
        part == SkinPart.iconButton;
    final EdgeInsets room = theme.skin.buttonRoom;
    final BorderSide? side = (own?.side ?? themed?.side)?.resolve(states);
    final bool disabled = states.contains(WidgetState.disabled);
    final bool filled = part == SkinPart.filledButton;
    // The pressed and hovered looks are the skin's (SkinSurface.states):
    // the fill handed over is the button's resting one.
    final Color? fill = filled
        ? (disabled ? p.surface2 : this.fill ?? p.accent)
        : null;
    return _Dressed(
      skin: theme.skin,
      palette: p,
      part: part,
      radius: null,
      interactive: !disabled,
      states: states,
      room: ownShape ? EdgeInsets.zero : room,
      look: ownShape
          ? null
          : (
              fill: fill,
              edge: side == null || side.style == BorderStyle.none
                  ? null
                  : side.color,
              edgeWidth: side?.width ?? 1,
            ),
      clipped: ownShape,
      // The label sits in the middle of the pill, not of the box.
      child: ownShape
          ? child
          : Padding(
              padding: EdgeInsets.only(
                top: math.max(0, room.top - room.bottom),
                bottom: math.max(0, room.bottom - room.top),
              ),
              child: child,
            ),
    );
  }
}

typedef _Look = ({Color? fill, Color? edge, double edgeWidth});

class _Dressed extends StatefulWidget {
  const _Dressed({
    required this.skin,
    required this.palette,
    required this.part,
    required this.radius,
    required this.interactive,
    required this.states,
    required this.room,
    required this.look,
    required this.clipped,
    required this.child,
    this.onTap = false,
    this.onDown = false,
    this.shaped = false,
    this.fill,
    this.index,
    this.count,
    this.label,
    this.shape,
  });

  final bool onTap;
  final bool onDown;
  final bool shaped;
  final Color? fill;
  final int? index;
  final int? count;
  final String? label;
  // The component's outline in its own box, where that is not its box.
  final Path? shape;
  final Skin skin;
  final DialPalette palette;
  final SkinPart part;
  final double? radius;
  final bool interactive;
  final Set<WidgetState> states;
  final EdgeInsets room;
  // Non-null where the engine draws the body.
  final _Look? look;
  final bool clipped;
  final Widget child;

  @override
  State<_Dressed> createState() => _DressedState();
}

class _DressedState extends State<_Dressed> with TickerProviderStateMixin {
  // A press plays at the display's rate. A long one (a drift settling back
  // over seconds) does so only for its knock; what is left is stepped by a
  // timer at the part's ambient rate, so it does not draw a frame at every
  // refresh for seconds. At rest neither runs.
  static const Duration _knock = Duration(milliseconds: 400);
  static const Duration _long = Duration(milliseconds: 1500);
  late final AnimationController _press;
  Timer? _settling;
  // Seconds since the press began and how long it plays; infinity at rest.
  double _sincePress = double.infinity;
  double _pressSpan = 0;
  double _pressShown = 0;
  // Repaints the press, at most sixty times a second.
  final ValueNotifier<int> _pressFrame = ValueNotifier<int>(0);
  // Runs once, from when the control first appears, where the skin asks.
  AnimationController? _appear;
  Offset? _touch;
  Size _size = Size.zero;
  SkinHostState? _host;
  // Its decoration moves and it is on screen; and nothing is over its route.
  bool _animated = false;
  bool _running = false;
  // One drift is not the next: each control draws from its own seed, the
  // same on every run that builds the same screen.
  int? _seed;

  @override
  void initState() {
    super.initState();
    _press = AnimationController(vsync: this)..addListener(_knocked);
  }

  bool get _pressing => _sincePress.isFinite;

  void _knocked() {
    final double t = _press.value * _press.duration!.inMicroseconds / 1e6;
    if (!_press.isCompleted) {
      _sincePress = t;
      if (t - _pressShown < 1 / 60 - 0.002) return;
      _pressShown = t;
    } else if (t >= _pressSpan) {
      _endPress();
    } else {
      _sincePress = t;
      final int fps = widget.skin.ambientFps(widget.part).clamp(1, 60);
      _settling = Timer.periodic(Duration(microseconds: 1000000 ~/ fps), (
        Timer timer,
      ) {
        _sincePress = t + timer.tick / fps;
        if (_sincePress >= _pressSpan) _endPress();
        _pressFrame.value++;
      });
    }
    _pressFrame.value++;
  }

  void _endPress() {
    _settling?.cancel();
    _settling = null;
    _sincePress = double.infinity;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final SkinHostState? host = SkinHost.maybeOf(context);
    if (!identical(host, _host)) {
      _host?.setAmbient(this, false);
      _host = host;
    }
    _seed ??= host?.nextSeed();
    _syncAmbient();
    if (_appear == null && !MediaQuery.disableAnimationsOf(context)) {
      final Duration span = widget.skin.appearSpan(widget.part);
      if (span > Duration.zero) {
        _appear = AnimationController(vsync: this, duration: span)..forward();
      }
    }
  }

  @override
  void didUpdateWidget(_Dressed old) {
    super.didUpdateWidget(old);
    _syncAmbient();
  }

  // A part with moving decoration runs the ambient clock only while it is on
  // screen and motion is allowed.
  void _syncAmbient() {
    final bool shown = TickerMode.valuesOf(context).enabled;
    _animated =
        widget.skin.animates(widget.part) &&
        !MediaQuery.disableAnimationsOf(context) &&
        shown;
    // A sheet, a menu or the Log fan over this control's route.
    final bool under = _animated && !(ModalRoute.isCurrentOf(context) ?? true);
    _running = _animated && !under;
    _host?.setAmbient(
      this,
      _running,
      fps: widget.skin.ambientFps(widget.part),
      covered: under,
    );
    // A page has come over this control: what its press threw goes with it.
    if (!shown) {
      if (_thrown != null) {
        _host?.cancel(_thrown!);
        _thrown = null;
      }
      // Its press ends with it too: the knock's ticker, muted now, would
      // otherwise finish on the way back and start the settle then.
      if (_pressing) {
        _press.stop();
        _endPress();
        _pressFrame.value++;
      }
    }
  }

  @override
  void dispose() {
    _host?.setAmbient(this, false);
    _arm?.cancel();
    _settling?.cancel();
    if (_thrown case final int tag) _host?.cancel(tag);
    _press.dispose();
    _pressFrame.dispose();
    _appear?.dispose();
    super.dispose();
  }

  // Room is given up where a call site's own size leaves too little box.
  EdgeInsets _room(Size size) =>
      widget.look == null ||
          (size.height - widget.room.vertical >= 36 &&
              size.width - widget.room.horizontal >= 44)
      ? widget.room
      : EdgeInsets.zero;

  SkinSurface _surface(Size size, bool still) {
    final Rect rect = _room(size).deflateRect(Offset.zero & size);
    return SkinSurface(
      part: widget.part,
      rect: rect,
      radius: widget.radius ?? rect.shortestSide / 2,
      palette: widget.palette,
      states: widget.states,
      fill: widget.look?.fill ?? widget.fill,
      index: widget.index,
      count: widget.count,
      label: widget.label,
      shape: widget.shape,
      edge: widget.look?.edge,
      edgeWidth: widget.look?.edgeWidth ?? 1,
      seed:
          Object.hash(
            widget.part,
            _seed ?? Object.hash(rect.width.round(), rect.height.round()),
          ) &
          0xFFFF,
      sincePress: _sincePress,
      sinceShown: _appear != null && _appear!.isAnimating && !still
          ? _appear!.value * _appear!.duration!.inMicroseconds / 1e6
          : double.infinity,
      touch: _touch,
      clipped: widget.clipped,
      still: still,
      time: _animated ? _host?.time ?? 0 : 0,
    );
  }

  // The pointer a dressed control has taken, so that the card it sits in
  // leaves it alone: the deepest control hears a touch first.
  static int? _taken;
  // A touch on this control until it lifts or turns into a drag.
  ({int pointer, Offset at, Duration time})? _held;
  bool _fired = false;
  Timer? _arm;
  // What the last press threw, to take back.
  int? _thrown;

  // A touch is a press once it has stayed put a moment or has lifted where
  // it landed; one that moves off first is a scroll, and says nothing. A
  // press already begun when the finger moves off is taken back.
  static const Duration _settle = Duration(milliseconds: 90);
  static const double _slop = 12;

  void _down(PointerDownEvent event) {
    if (_taken == event.pointer) return;
    _taken = event.pointer;
    _arm?.cancel();
    _held = (pointer: event.pointer, at: event.position, time: event.timeStamp);
    _fired = false;
    if (widget.onDown) {
      _fire(event.position);
    } else {
      // A card or a row, which people scroll by, waits longer than a button.
      final Offset at = event.position;
      _arm = Timer(widget.onTap ? _settle * 3 : _settle, () {
        if (mounted && _held != null && !_fired) _fire(at);
      });
    }
  }

  void _move(PointerMoveEvent event) {
    final ({int pointer, Offset at, Duration time})? held = _held;
    if (held == null ||
        held.pointer != event.pointer ||
        (event.position - held.at).distance <= _slop) {
      return;
    }
    _held = null;
    _arm?.cancel();
    if (_fired) _takeBack();
  }

  void _up(PointerUpEvent event) {
    final ({int pointer, Offset at, Duration time})? held = _held;
    _held = null;
    _arm?.cancel();
    if (held == null || held.pointer != event.pointer || _fired) return;
    _fire(event.position);
  }

  void _takeBack() {
    if (_thrown case final int tag) _host?.cancel(tag);
    _thrown = null;
    if (_pressing) {
      _press.stop();
      _endPress();
      _pressFrame.value++;
    }
  }

  void _fire(Offset position) {
    _fired = true;
    final RenderObject? box = (context as Element).renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    _size = box.size;
    _touch = box.globalToLocal(position);
    final bool still = MediaQuery.disableAnimationsOf(context);
    final Duration span = widget.skin.pressSpan;
    if (!still && span > Duration.zero) {
      _settling?.cancel();
      _settling = null;
      _pressSpan = span.inMicroseconds / 1e6;
      _sincePress = 0;
      _pressShown = 0;
      _press
        ..duration = span < _long ? span : _knock
        ..forward(from: 0);
    }
    final Rect local = _room(_size).deflateRect(Offset.zero & _size);
    _thrown = SkinHost.maybeOf(context)?.press(
      widget.skin,
      SkinPress(
        part: widget.part,
        rect: box.localToGlobal(local.topLeft) & local.size,
        touch: position,
        palette: widget.palette,
        seed: _surface(_size, still).seed,
      ),
    );
  }

  // The tree here has one shape whatever happens: a press must not remount
  // the control under the finger, or its own tap would be lost.
  @override
  Widget build(BuildContext context) {
    final bool still = MediaQuery.disableAnimationsOf(context);
    final Listenable press = _pressFrame;
    final Listenable? ambient = _running
        ? _host?.ambientAt(widget.skin.ambientFps(widget.part))
        : null;
    final Listenable moving = Listenable.merge(<Listenable?>[
      press,
      ambient,
      _appear,
    ]);
    final _SkinPainter under = _SkinPainter(
      this,
      still,
      over: false,
      repaint: moving,
    );
    final _SkinPainter over = _SkinPainter(
      this,
      still,
      over: true,
      repaint: moving,
    );
    // Decoration that moves at rest is on layers of its own, so its frames
    // record neither the component nor the page it is on. The choice rests
    // on the skin and the part alone, never on a press.
    Widget result = widget.skin.animates(widget.part)
        ? Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: RepaintBoundary(child: CustomPaint(painter: under)),
              ),
              RepaintBoundary(child: widget.child),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(child: CustomPaint(painter: over)),
                ),
              ),
            ],
          )
        : CustomPaint(
            painter: under,
            foregroundPainter: over,
            child: widget.child,
          );
    if (!widget.interactive) return result;
    result = AnimatedBuilder(
      animation: press,
      child: result,
      builder: (BuildContext context, Widget? child) => Transform(
        transform:
            (_pressing
                ? widget.skin.pressTransform(_surface(_size, still))
                : null) ??
            Matrix4.identity(),
        transformHitTests: false,
        child: child,
      ),
    );
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (_) {
        _held = null;
        _arm?.cancel();
      },
      behavior: widget.shaped
          ? HitTestBehavior.deferToChild
          : HitTestBehavior.translucent,
      child: result,
    );
  }
}

class _SkinPainter extends CustomPainter {
  _SkinPainter(this.state, this.still, {required this.over, super.repaint})
    : widget = state.widget;

  final _DressedState state;
  final _Dressed widget;
  final bool still;
  final bool over;

  @override
  void paint(Canvas canvas, Size size) {
    final SkinSurface s = state._surface(size, still);
    if (over) {
      widget.skin.paintOver(canvas, s);
    } else {
      widget.skin.paintUnder(canvas, s);
      if (widget.look != null) widget.skin.paintBody(canvas, s);
    }
  }

  // The skin's paint is never what a touch lands on. Left unsaid, a painter
  // under a child counts its whole box as hit, and a control hit only inside
  // a shape of its own (a wedge of the fan) would take its neighbours'
  // touches.
  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SkinPainter old) =>
      !identical(old.widget.skin, widget.skin) ||
      old.widget.palette != widget.palette ||
      old.widget.look != widget.look ||
      old.widget.fill != widget.fill ||
      old.widget.label != widget.label ||
      old.widget.index != widget.index ||
      old.widget.count != widget.count ||
      old.widget.part != widget.part ||
      old.widget.radius != widget.radius ||
      old.widget.room != widget.room ||
      old.still != still ||
      !_same(old.widget.states, widget.states);

  static bool _same(Set<WidgetState> a, Set<WidgetState> b) =>
      a.length == b.length && a.containsAll(b);
}

/// A sheet's shape that the skin paints over, for Material's modal sheets,
/// which are reached only through the theme. It paints past its rectangle,
/// since a sheet's Material does not clip. A sheet shown with a clear
/// background over a frame of its own (TrainSheet) gives a plain shape.
class SkinDecorShape extends RoundedRectangleBorder {
  const SkinDecorShape({
    required this.skin,
    required this.palette,
    required this.part,
    super.borderRadius,
    super.side,
  });

  final Skin skin;
  final DialPalette palette;
  final SkinPart part;

  @override
  SkinDecorShape copyWith({
    BorderSide? side,
    BorderRadiusGeometry? borderRadius,
  }) => SkinDecorShape(
    skin: skin,
    palette: palette,
    part: part,
    side: side ?? this.side,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    skin.paintOver(
      canvas,
      SkinSurface(
        part: part,
        rect: rect,
        radius: borderRadius.resolve(textDirection).topLeft.x,
        palette: palette,
        seed: Object.hash(part, rect.width.round()) & 0xFFFF,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SkinDecorShape &&
      identical(other.skin, skin) &&
      other.palette == palette &&
      other.part == part &&
      other.side == side &&
      other.borderRadius == borderRadius;

  @override
  int get hashCode => Object.hash(skin, palette, part, side, borderRadius);
}

/// The theme's page transitions with the skin's backdrop under every page:
/// each route keeps an opaque ground of its own, the backdrop over it, and
/// the page's Scaffold clear over both.
class SkinPageTransitions extends PageTransitionsBuilder {
  const SkinPageTransitions(this.inner);

  final PageTransitionsBuilder inner;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => inner.buildTransitions<T>(
    route,
    context,
    animation,
    secondaryAnimation,
    SkinRouteGround(child: child),
  );
}

/// One route's ground: the theme's background, the skin's backdrop, then
/// [child] with its Scaffold and app bar made clear so the backdrop shows.
class SkinRouteGround extends StatefulWidget {
  const SkinRouteGround({super.key, required this.child});

  final Widget child;

  @override
  State<SkinRouteGround> createState() => _SkinRouteGroundState();
}

class _SkinRouteGroundState extends State<SkinRouteGround> {
  // The shell's places stand on a ground and backdrop of their own (the
  // picture a place reveal is given has to be whole), and the bar and the
  // rail beside them are opaque: this route's backdrop would then be
  // painted on every frame with none of it seen, so it stands down. It is
  // told after the frame, since the places build under this.
  int _covers = 0;
  bool _covered = false;

  void _cover() {
    _covers++;
    _settle();
  }

  void _uncover() {
    _covers--;
    _settle();
  }

  void _settle() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _covered != _covers > 0) {
      setState(() => _covered = _covers > 0);
    }
  });

  ThemeData? _from;
  ThemeData? _clear;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Kept between builds: a new ThemeData each frame of a transition would
    // rebuild everything under it that reads the theme.
    if (!identical(theme, _from)) {
      _from = theme;
      _clear = theme.copyWith(
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: theme.appBarTheme.copyWith(
          backgroundColor: Colors.transparent,
        ),
      );
    }
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(child: ColoredBox(color: theme.colorScheme.surface)),
        Positioned.fill(
          child: _covered ? const SizedBox.shrink() : const SkinBackdrop(),
        ),
        Theme(data: _clear!, child: widget.child),
      ],
    );
  }
}

/// Runs the skin's place-switch transition over the shell's places when
/// [place] changes. [child] keeps its state whatever the skin.
class SkinPlaceTransition extends StatefulWidget {
  const SkinPlaceTransition({
    super.key,
    required this.place,
    required this.child,
  });

  final Object place;
  final Widget child;

  @override
  State<SkinPlaceTransition> createState() => _SkinPlaceTransitionState();
}

class _SkinPlaceTransitionState extends State<SkinPlaceTransition>
    with SingleTickerProviderStateMixin {
  final GlobalKey _child = GlobalKey();
  final GlobalKey _boundary = GlobalKey();
  AnimationController? _run;
  ui.Image? _outgoing;

  @override
  void didUpdateWidget(SkinPlaceTransition old) {
    super.didUpdateWidget(old);
    if (old.place == widget.place) return;
    SkinHost.maybeOf(context)?.stir();
    final Skin skin = Skin.of(context);
    final bool reveal = skin.placeReveal != null;
    if ((!reveal && skin.placeSwitch == null) ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    if (reveal) {
      _outgoing?.dispose();
      _outgoing = _snapshot();
    }
    (_run ??= AnimationController(vsync: this, value: 1)
        ..addStatusListener(_done))
      ..duration = skin.placeSwitchDuration
      ..forward(from: 0);
  }

  // The place being left, as it was last painted. Under a skin that reveals,
  // the places stand on a ground of their own inside the boundary (build),
  // so this one picture is whole: nothing of the arriving place shows
  // through it, and it is one snapshot, usable in the frame it is taken.
  ui.Image? _snapshot() {
    final RenderObject? box = _boundary.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.hasSize) return null;
    // The layer still holds the last frame even where this frame has already
    // marked the place for repainting, as anything animating in it does;
    // RenderRepaintBoundary.toImageSync would refuse then.
    // ignore: invalid_use_of_protected_member
    final ContainerLayer? layer = box.layer;
    if (layer is! OffsetLayer) return null;
    return layer.toImageSync(
      Offset.zero & box.size,
      pixelRatio: MediaQuery.devicePixelRatioOf(context),
    );
  }

  // The route whose backdrop these places' own ground hides.
  _SkinRouteGroundState? _over;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Skin skin = Skin.of(context);
    final _SkinRouteGroundState? ground =
        skin.placeReveal != null && skin.backdrop != null
        ? context.findAncestorStateOfType<_SkinRouteGroundState>()
        : null;
    if (identical(ground, _over)) return;
    _over?._uncover();
    _over = ground?.._cover();
  }

  void _done(AnimationStatus status) {
    if (status != AnimationStatus.completed || _outgoing == null) return;
    final ui.Image image = _outgoing!;
    setState(() => _outgoing = null);
    image.dispose();
  }

  @override
  void dispose() {
    _over?._uncover();
    _run?.dispose();
    _outgoing?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Skin skin = Skin.of(context);
    final SkinPlaceReveal? reveal = skin.placeReveal;
    Widget child = KeyedSubtree(key: _child, child: widget.child);
    if (reveal != null) {
      child = RepaintBoundary(
        key: _boundary,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: Theme.of(context).colorScheme.surface),
            const SkinBackdrop(),
            child,
          ],
        ),
      );
    }
    final AnimationController? run = _run;
    if (run == null) return child;
    final ui.Image? outgoing = _outgoing;
    if (reveal != null && outgoing != null && run.isAnimating) {
      return reveal(context, run, child, outgoing);
    }
    // With no picture to reveal over, the plain switch if the skin has one.
    final SkinPlaceSwitch? builder = skin.placeSwitch;
    return builder == null || (reveal != null && !run.isAnimating)
        ? child
        : builder(context, run, child);
  }
}

/// The style of a filled button in a colour of its own (a destructive one).
/// A dressed button's Material is a clear box, so a `backgroundColor` set at
/// the call site would fill the box: this hands the colour to the skin's
/// pill instead, and is plain `FilledButton.styleFrom` under any other theme.
ButtonStyle filledIn(
  BuildContext context, {
  required Color fill,
  required Color ink,
}) {
  if (!Skin.of(context).skins(SkinPart.filledButton)) {
    return FilledButton.styleFrom(backgroundColor: fill, foregroundColor: ink);
  }
  return ButtonStyle(
    foregroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> s) => s.contains(WidgetState.disabled) ? null : ink,
    ),
    backgroundBuilder:
        (BuildContext context, Set<WidgetState> states, Widget? child) =>
            SkinButtonChrome(
              part: SkinPart.filledButton,
              states: states,
              fill: fill,
              child: child ?? const SizedBox.shrink(),
            ),
  );
}

/// The colour of a control's own press highlight: [plain] under a theme that
/// leaves [part] alone or keeps Material's ink, and clear where the skin
/// dresses it, since the press is then the skin's to show.
Color skinInk(BuildContext context, SkinPart part, Color plain) {
  final Skin skin = Skin.of(context);
  return skin.skins(part) && !skin.keepsInk(part)
      ? const Color(0x00000000)
      : plain;
}

/// A label in the skin's letter-case.
String skinLabel(BuildContext context, String text) =>
    Skin.of(context).type.upperCaseLabels ? text.toUpperCase() : text;
