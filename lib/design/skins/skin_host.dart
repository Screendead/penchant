import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

class _Particle {
  bool live = false;
  int kind = 0;
  int seed = 0;
  double x = 0, y = 0, vx = 0, vy = 0;
  double rotation = 0, spin = 0;
  double size = 0, age = 0, life = 1;
  double gravity = 1, drag = 0;
  Color color = const Color(0xFFFFFFFF);
  // The press that threw it, 0 for none, so that press can take it back.
  int tag = 0;
}

/// The one effect layer, in MaterialApp.builder above every route: the
/// skin's veil, its particles and its occasion overlay, all driven by a
/// single ticker that exists only while something moves. It stops when the
/// last particle dies, when no animated layer is on screen, under reduce
/// motion and while the app is not in front.
class SkinHost extends StatefulWidget {
  const SkinHost({super.key, required this.child, this.launch = false});

  final Widget child;
  // Marks SkinOccasion.launch on the first frame.
  final bool launch;

  /// Null where no host is mounted (most widget tests): callers do nothing.
  static SkinHostState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<SkinHostState>();

  /// Marks [occasion] if a host is mounted. [skin] and [palette] name a
  /// theme other than the one showing, as when one has just been picked.
  /// [at] is where it happened (a tap); the widget at [context] is taken as
  /// its source unless [source] names another rectangle.
  static void mark(
    BuildContext context,
    SkinOccasion occasion, {
    Rect? source,
    Offset? at,
  }) => maybeOf(context)?.occasion(
    occasion,
    where: SkinOccasionContext(source: source ?? rectOf(context), at: at),
  );

  /// The global rectangle of the widget at [context], if it is laid out.
  static Rect? rectOf(BuildContext context) {
    // Not findRenderObject: this is asked after a tap that may already have
    // pushed a page over the widget, and an element no longer active refuses.
    final RenderObject? box = context is Element ? context.renderObject : null;
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return Rect.fromPoints(
      box.localToGlobal(Offset.zero),
      box.localToGlobal(box.size.bottomRight(Offset.zero)),
    );
  }

  static const int capacity = 480;

  @override
  State<SkinHost> createState() => SkinHostState();
}

class SkinHostState extends State<SkinHost>
    with SingleTickerProviderStateMixin
    implements SkinFx {
  final List<_Particle> _pool = List<_Particle>.generate(
    SkinHost.capacity,
    (_) => _Particle(),
  );
  int _live = 0;
  int _next = 0;
  int _emitted = 0;

  final _Frame _frame = _Frame();
  final _Frame _ambientFrame = _Frame();

  /// Fires on every tick while particles or an overlay are alive.
  Listenable get frame => _frame;

  /// Fires at most thirty times a second while an animated layer shows.
  Listenable get ambientFrame => _ambientFrame;

  /// Seconds the ticker has run; animated layers paint from it.
  double time = 0;

  // What is animating at rest, each with the layer it paints where it is a
  // layer (which may say it is resting); null for chrome and the dial.
  final Map<Object, SkinLayer?> _ambient = <Object, SkinLayer?>{};
  // Set while every animated layer rests: it wakes the clock for the first
  // of them to move again.
  Timer? _wake;
  bool _hadEffects = false;
  Timer? _swap;
  Ticker? _ticker;
  Duration? _last;
  double _sinceAmbient = 0;
  late final AppLifecycleListener _lifecycle;
  bool _resumed = true;

  SkinOverlay? _overlay;
  // A launch overlay ends at the first touch, which still reaches the app.
  bool _skippable = false;
  DialPalette? _overlayPalette;
  double _overlayAge = 0;

  Skin _skin = Skin.none;
  // A theme just picked, until the theme's cross-fade reaches it.
  Skin? _arriving;
  DialPalette _palette = DialPalette.light;
  DialPalette _themePalette = DialPalette.light;

  // The skin whose particles and overlay are playing: the one arriving
  // while a theme is being switched, else the theme's.
  Skin get _effects => _arriving ?? _skin;
  bool _still = false;
  Size _screen = Size.zero;
  EdgeInsets _padding = EdgeInsets.zero;

  @override
  final math.Random random = math.Random(7);

  SkinOccasionContext _where = SkinOccasionContext.nowhere;
  @override
  SkinOccasionContext get where => _where;

  @override
  Size get screen => _screen;
  @override
  DialPalette get palette => _palette;
  @override
  bool get still => _still;

  final Map<SkinAnchorKind, _SkinAnchorState> _anchors =
      <SkinAnchorKind, _SkinAnchorState>{};

  Rect? _anchor(SkinAnchorKind kind) {
    final _SkinAnchorState? anchor = _anchors[kind];
    return anchor == null || !anchor.mounted || !anchor.shown
        ? null
        : SkinHost.rectOf(anchor.context);
  }

  SkinOccasionContext _withAnchors(SkinOccasionContext where) =>
      SkinOccasionContext(
        source: where.source,
        at: where.at,
        dial: where.dial ?? _anchor(SkinAnchorKind.dial),
        logButton: where.logButton ?? _anchor(SkinAnchorKind.logButton),
        placeBar: where.placeBar ?? _anchor(SkinAnchorKind.placeBar),
      );

  bool _faced = false;

  // The theme's faces become the ones in use, and everything under the host
  // is rebuilt in them: most styles are read from the type scale as a widget
  // builds, with nothing to tell it they have changed.
  void _face(SkinType type) {
    _faced = true;
    if (!DialFonts.use(
      text: type.text,
      display: type.display,
      mono: type.mono,
      heaviest: type.ceiling,
    )) {
      return;
    }
    void rebuild(Element element) {
      element
        ..markNeedsBuild()
        ..visitChildren(rebuild);
    }

    // After this frame: children cannot be walked while the tree builds.
    // What is first built under the host already has the faces.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.visitChildElements(rebuild);
    });
  }

  int _seeds = 0;

  /// A seed for the next dressed control, so no two drifts are alike.
  int nextSeed() => _seeds++;

  /// Whether the ticker is running, for tests of what moves.
  bool get ticking => _ticker?.isActive ?? false;
  int get liveParticles => _live;

  @override
  void initState() {
    super.initState();
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    _resumed = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (AppLifecycleState s) {
        _resumed = s == AppLifecycleState.resumed;
        _sync();
      },
    );
    if (widget.launch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) occasion(SkinOccasion.launch);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final SkinTheme? theme = SkinTheme.maybeOf(context);
    final Skin skin = theme?.skin ?? Skin.none;
    // The theme reaching the skin whose overlay is playing is the swap: the
    // overlay and its particles go on over the new theme to their own end.
    final bool arrived = identical(skin, _arriving);
    if (arrived) _arriving = null;
    if (!identical(skin, _skin) && !arrived && _arriving == null) {
      // The last theme's particles are not this one's to paint.
      _clear();
    }
    // The veil is the theme's, so it changes when the theme does: at the
    // swap, under the arriving skin's overlay.
    if (!identical(skin, _skin) || !_faced) _face(skin.type);
    _skin = skin;
    _themePalette = theme?.palette ?? DialPalette.light;
    if (_arriving == null) _palette = _themePalette;
    _still = MediaQuery.disableAnimationsOf(context);
    _screen = MediaQuery.sizeOf(context);
    _padding = MediaQuery.paddingOf(context);
    if (_still) _clear();
    _setAmbient(
      this,
      (_skin.veil?.animated ?? false) && !_still,
      paints: _skin.veil,
    );
  }

  @override
  void dispose() {
    _swap?.cancel();
    _wake?.cancel();
    // The next app (a test's) starts in the design system's own faces.
    DialFonts.use();
    _lifecycle.dispose();
    _ticker?.dispose();
    _frame.dispose();
    _ambientFrame.dispose();
    super.dispose();
  }

  void _clear() {
    for (final _Particle p in _pool) {
      p.live = false;
    }
    _live = 0;
    _overlay = null;
  }

  /// An animated layer says whether it is on screen and allowed to move;
  /// [paints] is the SkinLayer it draws, if it is one, so the clock can rest
  /// while that layer does.
  void setAmbient(Object layer, bool running, {SkinLayer? paints}) =>
      _setAmbient(layer, running, paints: paints);

  void _setAmbient(Object layer, bool running, {SkinLayer? paints}) {
    final bool was = _ambient.containsKey(layer);
    if (running) {
      if (was && identical(_ambient[layer], paints)) return;
      _ambient[layer] = paints;
    } else {
      if (!was) return;
      _ambient.remove(layer);
    }
    _sync();
  }

  // How long every animated layer on screen will rest from now: null if any
  // of them is moving, or never rests.
  Duration? _rest() {
    Duration? least;
    for (final SkinLayer? layer in _ambient.values) {
      final Duration? next = layer?.nextActiveIn(time);
      if (next == null || next <= Duration.zero) return null;
      if (least == null || next < least) least = next;
    }
    return least;
  }

  void _sync() {
    _wake?.cancel();
    _wake = null;
    final bool effects = _live > 0 || _overlay != null;
    final Duration? rest = effects || _ambient.isEmpty ? null : _rest();
    if (_resumed && rest != null) {
      // Nothing moves until then: no frames, and the layers' time jumps on.
      _wake = Timer(rest, () {
        _wake = null;
        time += rest.inMicroseconds / 1e6;
        if (mounted) _sync();
      });
    }
    final bool run =
        _resumed && (effects || (_ambient.isNotEmpty && rest == null));
    if (run) {
      final Ticker ticker = _ticker ??= createTicker(_tick);
      if (!ticker.isActive) {
        _last = null;
        ticker.start();
      }
    } else if (_ticker?.isActive ?? false) {
      _ticker!.stop();
    }
  }

  void _tick(Duration elapsed) {
    final Duration? last = _last;
    _last = elapsed;
    if (last == null) return;
    // A hitch (a debugger pause, a slow frame) is not a leap.
    final double dt = math.min((elapsed - last).inMicroseconds / 1e6, 0.05);
    time += dt;

    _hadEffects = _hadEffects || _live > 0 || _overlay != null;
    if (_live > 0) {
      final SkinPhysics physics = _effects.physics;
      final double floor = _screen.height + 60;
      for (final _Particle p in _pool) {
        if (!p.live) continue;
        p.age += dt;
        if (p.age < 0) continue;
        p.vy += physics.gravity * p.gravity * dt;
        p.vx += physics.wind * dt;
        if (p.drag > 0) {
          final double keep = math.exp(-p.drag * dt);
          p.vx *= keep;
          p.vy *= keep;
        }
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.rotation += p.spin * dt;
        if (p.age >= p.life || p.y > floor || p.y < -200) {
          p.live = false;
          _live--;
        }
      }
    }
    if (_overlay case final SkinOverlay overlay) {
      _overlayAge += dt;
      if (_overlayAge >= overlay.duration.inMicroseconds / 1e6) {
        setState(() => _overlay = null);
      }
    }
    // The effect layer repaints only while it has something to show, and
    // once more as the last of it goes.
    final bool effects = _live > 0 || _overlay != null;
    if (effects || _hadEffects) _frame.fire();
    _hadEffects = effects;
    _sinceAmbient += dt;
    if (_ambient.isNotEmpty && _sinceAmbient >= 1 / 30 - 0.002) {
      _sinceAmbient = 0;
      _ambientFrame.fire();
      // The layers may all have come to rest.
      if (!effects && _rest() != null) _sync();
    }
    if (_live == 0 && _overlay == null && _ambient.isEmpty) _sync();
  }

  @override
  void emit({
    required Offset at,
    Offset velocity = Offset.zero,
    int kind = 0,
    double size = 4,
    double life = 2,
    double rotation = 0,
    double spin = 0,
    double gravity = 1,
    double drag = 0,
    Color? color,
    double delay = 0,
  }) {
    if (_still || !mounted) return;
    // A full pool recycles its oldest slot.
    _Particle? slot;
    for (int i = 0; i < _pool.length; i++) {
      final _Particle p = _pool[(_next + i) % _pool.length];
      if (!p.live) {
        slot = p;
        _next = (_next + i + 1) % _pool.length;
        break;
      }
    }
    if (slot == null) {
      slot = _pool[_next];
      _next = (_next + 1) % _pool.length;
    } else {
      _live++;
    }
    slot
      ..live = true
      ..kind = kind
      ..seed = _emitted++
      ..x = at.dx
      ..y = at.dy
      ..vx = velocity.dx
      ..vy = velocity.dy
      ..rotation = rotation
      ..spin = spin
      ..size = size
      ..age = -delay
      ..life = life
      ..gravity = gravity
      ..drag = drag
      ..color = color ?? _palette.text
      ..tag = _tag;
    _sync();
  }

  @override
  void haptic(SkinHaptic haptic) {
    switch (haptic) {
      case SkinHaptic.none:
        break;
      case SkinHaptic.selection:
        HapticFeedback.selectionClick();
      case SkinHaptic.light:
        HapticFeedback.lightImpact();
      case SkinHaptic.medium:
        HapticFeedback.mediumImpact();
      case SkinHaptic.heavy:
        HapticFeedback.heavyImpact();
    }
  }

  int _tags = 0;
  int _tag = 0;

  /// A press on a skinned control: the skin's particles and its haptic. The
  /// number returned names what it threw, for [cancel].
  int press(Skin skin, SkinPress press) {
    haptic(skin.haptic(press.part));
    _tag = ++_tags;
    skin.onPress(press, this);
    _tag = 0;
    return _tags;
  }

  /// Takes back what a press threw: the touch turned into a scroll, or a
  /// page has come over the control. The particles fade out where they are.
  void cancel(int tag) {
    for (final _Particle p in _pool) {
      if (!p.live || p.tag != tag) continue;
      if (p.age < 0) {
        p.live = false;
        _live--;
      } else {
        // SkinParticle.alpha fades over a particle's last quarter.
        p.life = p.age + 0.16;
        p.age = p.life * 0.75;
      }
    }
  }

  void occasion(
    SkinOccasion occasion, {
    Skin? skin,
    DialPalette? palette,
    SkinOccasionContext where = SkinOccasionContext.nowhere,
  }) {
    final Skin s = skin ?? _skin;
    if (skin != null && !identical(skin, _skin)) {
      // Its particles are painted by the skin arriving.
      _clear();
      setState(() => _arriving = skin);
    }
    if (palette != null) _palette = palette;
    if (_still) return;
    where = _withAnchors(where);
    _where = where;
    s.onOccasion(occasion, this);
    _where = SkinOccasionContext.nowhere;
    final SkinOverlay? overlay = s.overlayAt(occasion, where);
    if (overlay != null) {
      setState(() {
        _skippable = occasion == SkinOccasion.launch;
        _overlay = overlay;
        _overlayPalette = palette ?? _palette;
        _overlayAge = 0;
      });
    }
    _sync();
  }

  /// Marks SkinOccasion.themeChosen for the theme arriving and runs [apply]
  /// once its overlay has covered the window; at once where nothing covers.
  void switchTheme(
    Skin skin,
    DialPalette palette,
    VoidCallback apply, {
    SkinOccasionContext where = SkinOccasionContext.nowhere,
  }) {
    where = _withAnchors(where);
    final SkinOverlay? cover = _still
        ? null
        : skin.overlayAt(SkinOccasion.themeChosen, where);
    occasion(
      SkinOccasion.themeChosen,
      skin: skin,
      palette: palette,
      where: where,
    );
    if (cover == null || cover.swapAfter == Duration.zero) {
      apply();
    } else {
      _swap?.cancel();
      _swap = Timer(cover.swapAfter, apply);
    }
  }

  void _paintParticles(Canvas canvas, SkinParticle view) {
    if (_live == 0) return;
    for (final _Particle p in _pool) {
      if (!p.live || p.age < 0) continue;
      view
        ..kind = p.kind
        ..seed = p.seed
        ..x = p.x
        ..y = p.y
        ..rotation = p.rotation
        ..size = p.size
        ..age = p.age
        ..life = p.life
        ..color = p.color;
      _effects.paintParticle(canvas, view, _palette);
    }
  }

  @override
  Widget build(BuildContext context) {
    final SkinLayer? veil = _skin.veil;
    // Always the same Stack, so the app under it is never remounted when a
    // theme with layers gives way to one without.
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        widget.child,
        if (veil != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SkinLayerPainter(
                    layer: veil,
                    host: this,
                    palette: _themePalette,
                    still: _still,
                    padding: _padding,
                  ),
                ),
              ),
            ),
          ),
        if (_overlay != null && _skippable)
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => setState(() => _overlay = null),
            ),
          ),
        if (!identical(_effects, Skin.none) || _overlay != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: _overlay == null
                    ? CustomPaint(painter: _EffectsPainter(this))
                    // While an overlay covers the window the status bar is
                    // read against it, not against the theme under it.
                    : AnnotatedRegion<SystemUiOverlayStyle>(
                        value:
                            (_overlayPalette ?? _palette).brightness ==
                                Brightness.dark
                            ? SystemUiOverlayStyle.light
                            : SystemUiOverlayStyle.dark,
                        child: CustomPaint(painter: _EffectsPainter(this)),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Frame extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _EffectsPainter extends CustomPainter {
  _EffectsPainter(this.host) : super(repaint: host.frame);

  final SkinHostState host;
  static final SkinParticle _view = SkinParticle();

  @override
  void paint(Canvas canvas, Size size) {
    // The undo bar is read, and tapped, through whatever is playing: nothing
    // is drawn over it (its content's box, out to the bar's own padding).
    if (host._anchor(SkinAnchorKind.undoBar) case final Rect words) {
      final Rect bar = Rect.fromLTRB(
        words.left - 20,
        words.top - 8,
        words.right + 20,
        words.bottom + 8,
      );
      canvas.clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          Path()..addRRect(
            RRect.fromRectAndRadius(bar, Radius.circular(bar.height / 2)),
          ),
        ),
      );
    }
    host._paintParticles(canvas, _view);
    if (host._overlay case final SkinOverlay overlay) {
      final double t =
          host._overlayAge / (overlay.duration.inMicroseconds / 1e6);
      overlay.paint(
        canvas,
        size,
        t.clamp(0, 1),
        host._overlayPalette ?? host._palette,
      );
    }
  }

  @override
  bool shouldRepaint(_EffectsPainter old) => true;
}

class SkinLayerPainter extends CustomPainter {
  SkinLayerPainter({
    required this.layer,
    required this.host,
    required this.palette,
    required this.still,
    required this.padding,
  }) : super(repaint: layer.animated && !still ? host?.ambientFrame : null);

  final SkinLayer layer;
  final SkinHostState? host;
  final DialPalette palette;
  final bool still;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) => layer.paint(
    canvas,
    size,
    SkinLayerState(
      time: still ? 0 : host?.time ?? 0,
      palette: palette,
      still: still,
      padding: padding,
    ),
  );

  @override
  bool shouldRepaint(SkinLayerPainter old) =>
      !identical(old.layer, layer) ||
      old.palette != palette ||
      old.still != still ||
      old.padding != padding;
}

/// Marks [child] as something an occasion can aim at; the host reports its
/// rectangle in SkinOccasionContext while its place is showing.
class SkinAnchor extends StatefulWidget {
  const SkinAnchor({super.key, required this.kind, required this.child});

  final SkinAnchorKind kind;
  final Widget child;

  @override
  State<SkinAnchor> createState() => _SkinAnchorState();
}

class _SkinAnchorState extends State<SkinAnchor> {
  SkinHostState? _host;
  bool shown = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _host = SkinHost.maybeOf(context);
    _host?._anchors[widget.kind] = this;
    shown = TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    if (identical(_host?._anchors[widget.kind], this)) {
      _host?._anchors.remove(widget.kind);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The ambient clock as a widget's painters see it: [time] runs and [frame]
/// fires (at most thirty times a second) only while the widget is on screen,
/// motion is allowed and the app is in front.
@immutable
class SkinClock {
  const SkinClock._(this._host, this.running, this.still);

  final SkinHostState? _host;
  final bool running;
  final bool still;

  double get time => running ? _host?.time ?? 0 : 0;
  Listenable? get frame => running ? _host?.ambientFrame : null;
}

/// Builds [builder] with the ambient clock, running while [animated] and
/// the rules above hold. For skin paint that moves at rest outside
/// SkinChrome (the Day Dial).
class SkinAmbient extends StatefulWidget {
  const SkinAmbient({super.key, required this.animated, required this.builder});

  final bool animated;
  final Widget Function(BuildContext context, SkinClock clock) builder;

  @override
  State<SkinAmbient> createState() => _SkinAmbientState();
}

class _SkinAmbientState extends State<SkinAmbient> {
  SkinHostState? _host;
  bool _running = false;

  void _sync() {
    final SkinHostState? host = SkinHost.maybeOf(context);
    if (!identical(host, _host)) {
      _host?.setAmbient(this, false);
      _host = host;
    }
    _running =
        widget.animated &&
        host != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    host?.setAmbient(this, _running);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SkinAmbient old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _host?.setAmbient(this, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    SkinClock._(_host, _running, MediaQuery.disableAnimationsOf(context)),
  );
}

/// The skin's backdrop, for the bottom of a Stack: behind the shell's places
/// and the card pages. It moves only while it is on screen (a hidden place's
/// TickerMode is off), motion is allowed and the app is in front. With no
/// backdrop it is an empty box.
class SkinBackdrop extends StatefulWidget {
  const SkinBackdrop({super.key});

  @override
  State<SkinBackdrop> createState() => _SkinBackdropState();
}

class _SkinBackdropState extends State<SkinBackdrop> {
  SkinHostState? _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final SkinHostState? host = SkinHost.maybeOf(context);
    if (!identical(host, _host)) {
      _host?.setAmbient(this, false);
      _host = host;
    }
    final SkinLayer? layer = Skin.of(context).backdrop;
    host?.setAmbient(
      this,
      layer != null &&
          layer.animated &&
          !MediaQuery.disableAnimationsOf(context) &&
          TickerMode.valuesOf(context).enabled,
      paints: layer,
    );
  }

  @override
  void dispose() {
    _host?.setAmbient(this, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final SkinTheme? theme = SkinTheme.maybeOf(context);
    final SkinLayer? layer = theme?.skin.backdrop;
    if (theme == null || layer == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: SkinLayerPainter(
            layer: layer,
            host: _host,
            palette: theme.palette,
            still: MediaQuery.disableAnimationsOf(context),
            padding: MediaQuery.paddingOf(context),
          ),
        ),
      ),
    );
  }
}

/// [child] over the skin's backdrop; [child] itself where there is none.
class SkinGround extends StatelessWidget {
  const SkinGround({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Skin.of(context).backdrop == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[const SkinBackdrop(), child],
    );
  }
}
