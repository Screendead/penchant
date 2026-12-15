import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/tokens.dart';

// One thing animating at rest: the layer it paints, where it is one (which
// may say it is resting), and the most it repaints in a second.
typedef _Ambient = ({SkinLayer? layer, int fps});

enum _Stage { awake, drowsy, asleep }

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
/// skin's veil, its particles and its occasion overlay, and the clock every
/// animated layer paints from. Particles and overlays run on a ticker that
/// exists only while one plays. What moves at rest runs on a timer at its
/// own rate, so no frame is drawn that nothing paints in; it slows ten
/// seconds after the last touch and stops at thirty, under reduce motion,
/// behind a sheet and while the app is not in front.
class SkinHost extends StatefulWidget {
  const SkinHost({
    super.key,
    required this.child,
    this.launch = false,
    this.budget = SkinBudget.normal,
  });

  final Widget child;
  // Marks SkinOccasion.launch on the first frame.
  final bool launch;
  // What the device can spare (Low Power Mode, heat).
  final SkinBudget budget;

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
  // The veil's own: a control on a sheet may share its rate.
  final _Frame _veilFrame = _Frame();

  /// Fires at most sixty times a second while particles or an overlay are
  /// alive.
  Listenable get frame => _frame;

  /// Fires whenever any of the ambient rates does.
  Listenable get ambientFrame => _ambientFrame;

  /// Fires at most [fps] times a second while something animated at that
  /// rate shows and the clock runs.
  Listenable ambientAt(int fps) => _rates.putIfAbsent(_rate(fps), _Frame.new);

  static int _rate(int fps) => fps.clamp(1, 60);

  /// Seconds the ambient clock has run; animated layers paint from it. It
  /// is held while nothing ambient moves, so motion resumes where it left
  /// off.
  double time = 0;

  /// The still paint of the theme's layers, kept as images.
  final SkinBake bake = SkinBake();

  final Map<Object, _Ambient> _ambient = <Object, _Ambient>{};
  // Those on screen that hold still because a sheet or a menu is over their
  // route.
  final Set<Object> _covered = <Object>{};
  final Map<int, _Frame> _rates = <int, _Frame>{};
  final Map<int, double> _since = <int, double>{};
  // The rates of what is running now.
  List<int> _beats = const <int>[];
  // Steps the ambient clock while no ticker runs, at the fastest rate due.
  Timer? _beat;
  int _beatFps = 0;
  int _beatTick = 0;
  // Set while every animated layer rests: it wakes the clock for the first
  // of them to move again.
  Timer? _wake;
  bool _hadEffects = false;
  Timer? _swap;
  Ticker? _ticker;
  Duration? _last;
  double _sinceFrame = 0;
  late final AppLifecycleListener _lifecycle;
  bool _resumed = true;

  // Ambient motion is for someone using the app: it runs in full for a
  // while after the last touch, then slowly, then not at all.
  static const Duration _awakeFor = Duration(seconds: 10);
  static const Duration _restAfter = Duration(seconds: 30);
  static const Duration _savingFor = Duration(seconds: 3);
  static const int _drowsyFps = 8;
  static const int _savingFps = 10;
  _Stage _stage = _Stage.awake;
  DateTime _stirred = clock.now();
  Timer? _idle;
  int _asked = 0;

  bool get _saving => widget.budget == SkinBudget.saving;
  bool get _spent => widget.budget == SkinBudget.none;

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
  bool get still => _still || _spent;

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

  /// Whether the clock is running (the ticker, or the ambient timer), for
  /// tests of what moves.
  bool get ticking => (_ticker?.isActive ?? false) || _beat != null;
  int get liveParticles => _live;

  @override
  void initState() {
    super.initState();
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    _resumed = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (AppLifecycleState s) {
        _resumed = s == AppLifecycleState.resumed;
        if (_resumed) _stir();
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
    if (!identical(skin, _skin)) bake.clear();
    _skin = skin;
    _themePalette = theme?.palette ?? DialPalette.light;
    if (_arriving == null) _palette = _themePalette;
    _still = MediaQuery.disableAnimationsOf(context);
    _screen = MediaQuery.sizeOf(context);
    _padding = MediaQuery.paddingOf(context);
    if (_still) _clear();
    setAmbient(
      this,
      (_skin.veil?.animated ?? false) && !_still,
      paints: _skin.veil,
      fps: _skin.veil?.fps ?? 20,
    );
  }

  @override
  void didUpdateWidget(SkinHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.budget == widget.budget) return;
    if (_spent) _clear();
    _idle?.cancel();
    _idle = null;
    _settle();
    _sync();
  }

  @override
  void dispose() {
    _swap?.cancel();
    _wake?.cancel();
    _beat?.cancel();
    _idle?.cancel();
    bake.clear();
    for (final _Frame rate in _rates.values) {
      rate.dispose();
    }
    // The next app (a test's) starts in the design system's own faces.
    DialFonts.use();
    _lifecycle.dispose();
    _ticker?.dispose();
    _frame.dispose();
    _ambientFrame.dispose();
    _veilFrame.dispose();
    super.dispose();
  }

  void _clear() {
    for (final _Particle p in _pool) {
      p.live = false;
    }
    _live = 0;
    _overlay = null;
  }

  /// Something animated says whether it is on screen and allowed to move,
  /// and how often it repaints at most. [paints] is the SkinLayer it draws,
  /// if it is one, so the clock can rest while that layer does. [covered]
  /// is one that would move but for a sheet or a menu over its route.
  void setAmbient(
    Object who,
    bool running, {
    SkinLayer? paints,
    int fps = 20,
    bool covered = false,
  }) {
    final bool recovered = covered ? _covered.add(who) : _covered.remove(who);
    final _Ambient? was = _ambient[who];
    if (running) {
      final _Ambient now = (layer: paints, fps: _rate(fps));
      if (was == now) {
        if (recovered) _sync();
        return;
      }
      _ambient[who] = now;
      // A page or a place arriving is someone using the app.
      if (was == null) _stir();
    } else {
      if (was == null) {
        if (recovered) _sync();
        return;
      }
      _ambient.remove(who);
    }
    _sync();
  }

  /// A sign of someone using the app (a touch, a press, a place chosen):
  /// ambient motion runs in full again.
  void stir() => _stir();

  void _stir() {
    _stirred = clock.now();
    if (_stage == _Stage.awake) {
      _armIdle();
    } else {
      _stage = _Stage.awake;
      _sync();
    }
  }

  // One timer for the next change of stage. A touch only moves the time it
  // is measured from: the timer finds that out when it fires.
  void _armIdle() {
    if (_ambient.isEmpty || !_resumed || _spent) {
      _idle?.cancel();
      _idle = null;
      return;
    }
    if (_idle != null || _stage == _Stage.asleep) return;
    final Duration since = clock.now().difference(_stirred);
    final Duration until =
        (_stage == _Stage.awake
            ? (_saving ? _savingFor : _awakeFor)
            : _restAfter) -
        since;
    _idle = Timer(until.isNegative ? Duration.zero : until, () {
      _idle = null;
      if (!mounted) return;
      final _Stage was = _stage;
      _settle();
      if (_stage != was) {
        _sync();
      } else {
        _armIdle();
      }
    });
  }

  void _settle() {
    final Duration since = clock.now().difference(_stirred);
    _stage = since < (_saving ? _savingFor : _awakeFor)
        ? _Stage.awake
        : since < _restAfter && !_saving
        ? _Stage.drowsy
        : _Stage.asleep;
  }

  bool get _effecting => _live > 0 || _overlay != null;

  // Whether anything ambient is due to move. An animated veil alone holds
  // still while what is under it is covered and nothing plays over it.
  bool get _moving {
    if (_ambient.isEmpty || !_resumed || _spent || _stage == _Stage.asleep) {
      return false;
    }
    return _effecting ||
        _covered.isEmpty ||
        _ambient.length > 1 ||
        !_ambient.containsKey(this);
  }

  // The veil is over a sheet as well as what the sheet covers, and holds
  // still with what is covered whatever moves on the sheet itself.
  bool get _veilHeld => _covered.isNotEmpty && !_effecting;

  int get _cap => _saving
      ? _savingFps
      : _stage == _Stage.drowsy
      ? _drowsyFps
      : 60;

  // How long every animated layer on screen will rest from now: null if any
  // of them is moving, or never rests.
  Duration? _rest() {
    Duration? least;
    for (final _Ambient ambient in _ambient.values) {
      final Duration? next = ambient.layer?.nextActiveIn(time);
      if (next == null || next <= Duration.zero) return null;
      if (least == null || next < least) least = next;
    }
    return least;
  }

  void _sync() {
    final bool effects = _effecting;
    final bool moving = _moving;
    final Duration? rest = effects || !moving ? null : _rest();
    if (rest == null) {
      _wake?.cancel();
      _wake = null;
    } else {
      // Nothing moves until then: no frames, and the layers' time jumps on.
      // A rest already being waited out keeps its own end.
      _wake ??= Timer(rest, () {
        _wake = null;
        time += rest.inMicroseconds / 1e6;
        if (mounted) _sync();
      });
    }
    _beats = moving && rest == null
        ? <int>{
            for (final MapEntry<Object, _Ambient> a in _ambient.entries)
              if (!identical(a.key, this) || !_veilHeld) a.value.fps,
          }.toList()
        : const <int>[];
    // A ticker draws a frame at every refresh of the display, so it runs
    // only for particles and overlays, and steps the ambient clock while it
    // does.
    if (_resumed && effects) {
      final Ticker ticker = _ticker ??= createTicker(_tick);
      if (!ticker.isActive) {
        _last = null;
        ticker.start();
      }
    } else if (_ticker?.isActive ?? false) {
      _ticker!.stop();
    }
    int fastest = 0;
    if (!effects) {
      final int cap = _cap;
      for (final int fps in _beats) {
        fastest = math.max(fastest, math.min(fps, cap));
      }
    }
    if (fastest != _beatFps) {
      _beat?.cancel();
      _beat = null;
      _beatFps = fastest;
      _beatTick = 0;
      if (fastest > 0) {
        _beat = Timer.periodic(Duration(microseconds: 1000000 ~/ fastest), (
          Timer timer,
        ) {
          // A timer held up skips beats; a long hold is not a leap.
          final int beats = timer.tick - _beatTick;
          _beatTick = timer.tick;
          _step(math.min(beats / _beatFps, 0.25));
        });
      }
    }
    _armIdle();
  }

  // Moves ambient time on and repaints what is due at each rate.
  void _step(double dt) {
    if (_beats.isEmpty) return;
    time += dt;
    final int cap = _cap;
    final int? veil = _veilHeld ? null : _ambient[this]?.fps;
    bool fired = false;
    for (final int fps in _beats) {
      final double every = 1 / math.min(fps, cap);
      double since = (_since[fps] ?? every) + dt;
      if (since >= every - 0.002) {
        // What is left over counts toward the next, so a rate that does
        // not divide the clock's still comes out right.
        since -= every;
        if (since > every) since = 0;
        _rates[fps]?.fire();
        if (fps == veil) _veilFrame.fire();
        fired = true;
      }
      _since[fps] = since;
    }
    if (!fired) return;
    _ambientFrame.fire();
    // The layers may all have come to rest.
    if (!_effecting && _rest() != null) _sync();
  }

  void _tick(Duration elapsed) {
    final Duration? last = _last;
    _last = elapsed;
    if (last == null) return;
    // A hitch (a debugger pause, a slow frame) is not a leap.
    final double dt = math.min((elapsed - last).inMicroseconds / 1e6, 0.05);

    _hadEffects = _hadEffects || _effecting;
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
    // The effect layer repaints only while it has something to show, at
    // most sixty times a second whatever the display's rate, and once more
    // as the last of it goes.
    final bool effects = _effecting;
    _sinceFrame += dt;
    if ((effects && _sinceFrame >= 1 / 60 - 0.002) ||
        (!effects && _hadEffects)) {
      _sinceFrame = 0;
      _frame.fire();
    }
    _hadEffects = effects;
    _step(dt);
    // The last of it has gone: the ticker stops, and what moves at rest
    // goes back to its timer.
    if (!effects) _sync();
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
    if (_still || _spent || !mounted) return;
    // Half of them where power is being saved.
    if (_saving && (_asked++).isOdd) return;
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
    _stir();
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
    if (_still || _spent) return;
    _stir();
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
    final SkinOverlay? cover = _still || _spent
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
        // Any touch, wherever it lands and whoever takes it.
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _stir(),
          onPointerMove: (_) => _stir(),
          onPointerHover: (_) => _stir(),
          onPointerSignal: (_) => _stir(),
          onPointerPanZoomUpdate: (_) => _stir(),
          // A face wider than the design system's is set smaller (its
          // SkinType.scale), so a line holds what it held in Red Hat. Always
          // the same MediaQuery, its data unchanged at a scale of 1.
          child: MediaQuery(
            data: _faceScaled(MediaQuery.of(context), _skin.type.scale),
            child: widget.child,
          ),
        ),
        if (veil != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SkinLayerPainter(
                    layer: veil,
                    host: this,
                    frame: _veilFrame,
                    palette: _themePalette,
                    still: _still,
                    padding: _padding,
                    ratio: MediaQuery.devicePixelRatioOf(context),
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

/// The paint of the theme's layers that does not move, each drawn once
/// into an image for each size it is shown at: a layer that is not
/// animated, and an animated one's SkinLayer.paintStatic. Without it the
/// same picture would be drawn again in full on every frame anything over
/// or under it changes.
class SkinBake {
  // A layer is shown at more than one size at a time (two routes in a
  // push, a body the keyboard resizes), and the veil and the backdrop
  // share this.
  static const int _room = 4;

  final List<_Baked> _kept = <_Baked>[];

  void clear() {
    for (final _Baked baked in _kept) {
      baked.dispose();
    }
    _kept.clear();
  }

  /// Draws [layer]'s still paint at [size], [ratio] pixels to the point.
  void paint(
    Canvas canvas,
    Size size,
    SkinLayer layer,
    SkinLayerState state,
    double ratio,
  ) {
    final double scale = ratio * layer.bakeScale;
    _Baked? baked;
    for (final _Baked b in _kept) {
      if (identical(b.layer, layer) &&
          b.size == size &&
          b.scale == scale &&
          b.palette == state.palette &&
          b.padding == state.padding &&
          b.still == state.still) {
        baked = b;
        break;
      }
    }
    if (baked == null) {
      baked = _Baked(layer, size, scale, state);
      if (_kept.length == _room) _kept.removeAt(0).dispose();
    } else {
      _kept.remove(baked);
    }
    _kept.add(baked);
    // At one image pixel to one of the screen's nothing is resampled.
    final Paint paint = Paint()
      ..filterQuality = layer.bakeScale == 1
          ? FilterQuality.none
          : FilterQuality.low;
    for (final (Rect area, ui.Image image) in baked.tiles) {
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        area,
        paint,
      );
    }
  }
}

class _Baked {
  _Baked(this.layer, this.size, this.scale, SkinLayerState state)
    : palette = state.palette,
      padding = state.padding,
      still = state.still {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    SkinLayerPainter.paintStill(Canvas(recorder), size, layer, state);
    final ui.Picture picture = recorder.endRecording();
    for (final Rect asked
        in layer.bakeAreas(size) ?? <Rect>[Offset.zero & size]) {
      // Out to whole pixels, so the image lies exactly on the screen's.
      final Rect area = Rect.fromLTRB(
        (asked.left * scale).floorToDouble() / scale,
        (asked.top * scale).floorToDouble() / scale,
        (asked.right * scale).ceilToDouble() / scale,
        (asked.bottom * scale).ceilToDouble() / scale,
      );
      final int width = (area.width * scale).round();
      final int height = (area.height * scale).round();
      if (width <= 0 || height <= 0) continue;
      final ui.PictureRecorder cut = ui.PictureRecorder();
      Canvas(cut)
        ..scale(scale)
        ..translate(-area.left, -area.top)
        ..clipRect(area)
        ..drawPicture(picture);
      final ui.Picture tile = cut.endRecording();
      tiles.add((area, tile.toImageSync(width, height)));
      tile.dispose();
    }
    picture.dispose();
  }

  final SkinLayer layer;
  final Size size;
  final double scale;
  final DialPalette palette;
  final EdgeInsets padding;
  final bool still;
  final List<(Rect, ui.Image)> tiles = <(Rect, ui.Image)>[];

  void dispose() {
    for (final (Rect _, ui.Image image) in tiles) {
      image.dispose();
    }
  }
}

class SkinLayerPainter extends CustomPainter {
  SkinLayerPainter({
    required this.layer,
    required this.host,
    required this.palette,
    required this.still,
    required this.padding,
    required this.ratio,
    bool running = true,
    Listenable? frame,
  }) : super(
         repaint: layer.animated && !still && running
             ? frame ?? host?.ambientAt(layer.fps)
             : null,
       );

  final SkinLayer layer;
  final SkinHostState? host;
  final DialPalette palette;
  final bool still;
  final EdgeInsets padding;
  // The screen's pixels to the point, for what is kept as an image.
  final double ratio;

  /// What of [layer] never moves: all of one that is not animated, and an
  /// animated one's paintStatic.
  static void paintStill(
    Canvas canvas,
    Size size,
    SkinLayer layer,
    SkinLayerState state,
  ) {
    layer.paintStatic(canvas, size, state);
    if (!layer.animated) layer.paint(canvas, size, state);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final SkinLayerState at0 = SkinLayerState(
      time: 0,
      palette: palette,
      still: still,
      padding: padding,
    );
    final SkinBake? bake = host?.bake;
    if (bake != null && (layer.hasStatic || !layer.animated)) {
      bake.paint(canvas, size, layer, at0, ratio);
    } else {
      paintStill(canvas, size, layer, at0);
    }
    if (!layer.animated) return;
    layer.paint(
      canvas,
      size,
      still
          ? at0
          : SkinLayerState(
              time: host?.time ?? 0,
              palette: palette,
              still: still,
              padding: padding,
            ),
    );
  }

  @override
  bool shouldRepaint(SkinLayerPainter old) =>
      !identical(old.layer, layer) ||
      old.palette != palette ||
      old.still != still ||
      old.padding != padding ||
      old.ratio != ratio;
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
/// fires (at most [fps] times a second) only while the widget is on screen
/// with nothing over its route, motion is allowed, the app is in front and
/// someone is using it.
@immutable
class SkinClock {
  const SkinClock._(this._host, this.running, this.still, this.fps);

  final SkinHostState? _host;
  final bool running;
  final bool still;
  final int fps;

  // Held, not zero, while a sheet is over the widget: it must not jump.
  double get time => _host?.time ?? 0;
  Listenable? get frame => running ? _host?.ambientAt(fps) : null;
}

// True while [context]'s route has a sheet, a menu or a dialog over it.
bool _under(BuildContext context) => !(ModalRoute.isCurrentOf(context) ?? true);

/// Builds [builder] with the ambient clock, running while [animated] and
/// the rules above hold. For skin paint that moves at rest outside
/// SkinChrome (the Day Dial).
class SkinAmbient extends StatefulWidget {
  const SkinAmbient({
    super.key,
    required this.animated,
    required this.builder,
    this.fps = 20,
  });

  final bool animated;
  // The most it repaints in a second.
  final int fps;
  final Widget Function(BuildContext context, SkinClock clock) builder;

  @override
  State<SkinAmbient> createState() => _SkinAmbientState();
}

class _SkinAmbientState extends State<SkinAmbient> {
  SkinHostState? _host;
  bool _running = false;
  // Animated and on screen, running or held under a sheet.
  bool _moves = false;

  void _sync() {
    final SkinHostState? host = SkinHost.maybeOf(context);
    if (!identical(host, _host)) {
      _host?.setAmbient(this, false);
      _host = host;
    }
    final bool shown =
        widget.animated &&
        host != null &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final bool under = _under(context);
    _running = shown && !under;
    _moves = shown;
    host?.setAmbient(this, _running, fps: widget.fps, covered: shown && under);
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
    SkinClock._(
      _moves ? _host : null,
      _running,
      MediaQuery.disableAnimationsOf(context),
      widget.fps,
    ),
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
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final SkinHostState? host = SkinHost.maybeOf(context);
    if (!identical(host, _host)) {
      _host?.setAmbient(this, false);
      _host = host;
    }
    final SkinLayer? layer = Skin.of(context).backdrop;
    final bool shown =
        layer != null &&
        layer.animated &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    final bool under = _under(context);
    _running = shown && !under;
    host?.setAmbient(
      this,
      _running,
      paints: layer,
      fps: layer?.fps ?? 20,
      covered: shown && under,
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
            running: _running,
            palette: theme.palette,
            still: MediaQuery.disableAnimationsOf(context),
            padding: MediaQuery.paddingOf(context),
            ratio: MediaQuery.devicePixelRatioOf(context),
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

MediaQueryData _faceScaled(MediaQueryData data, double scale) => scale == 1
    ? data
    : data.copyWith(textScaler: _FaceScaler(data.textScaler, scale));

// The system's text size, times a face's own scale.
@immutable
class _FaceScaler extends TextScaler {
  const _FaceScaler(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @Deprecated('Use scale instead.')
  @override
  double get textScaleFactor => base.scale(1) * factor;

  @override
  bool operator ==(Object other) =>
      other is _FaceScaler && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}
