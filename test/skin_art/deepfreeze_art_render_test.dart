// Deep Freeze's art on a mock Today, in light and dark, and its motion as
// frame sequences: a press, the page and place transitions, the three
// occasions and three seconds of the backdrop. Skipped unless a directory is
// given; PIECE picks one group (stills, press, page, place, launch, theme,
// saved, backdrop) for a quicker look:
//   flutter test test/skin_art/deepfreeze_art_render_test.dart \
//     --dart-define=RENDER_DIR=<dir> [--dart-define=PIECE=stills]
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skin_art/deepfreeze/deepfreeze.dart';
import 'package:tracker/design/skin_art/deepfreeze/deepfreeze_skin.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/themes/deepfreeze.dart';
import 'package:tracker/design/tokens.dart';

import 'package:tracker/widgets/undo_bar.dart';

import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _piece = String.fromEnvironment('PIECE');

const Size _screen = Size(390, 844);
const double _ratio = 2;

bool _wants(String piece) => _piece.isEmpty || _piece == piece;

void main() {
  setUpAll(loadRenderFonts);

  testWidgets('Deep Freeze art', (WidgetTester tester) async {
    final List<_Mock> mocks = <_Mock>[
      _Mock(IceTones.of(DeepFreezePalette.light)),
      _Mock(IceTones.of(DeepFreezePalette.dark)),
    ];

    if (_wants('fan')) {
      // The Log fan's wedges, each pressed in turn: at rest, cracking,
      // holding, and refrozen.
      const DeepFreezeSkin skin = DeepFreezeSkin();
      for (final _Mock m in mocks) {
        await _frame(tester, 'fan_${m.name}', const Size(390, 260), (Canvas c) {
          c.drawRect(
            const Rect.fromLTWH(0, 0, 390, 260),
            Paint()..color = m.p.bg,
          );
          const Offset hub = Offset(195, 240);
          for (int k = 0; k < 5; k++) {
            final double a0 = math.pi + k * math.pi / 5 + 0.03;
            final double a1 = a0 + math.pi / 5 - 0.06;
            final Path wedge = Path()
              ..addArc(Rect.fromCircle(center: hub, radius: 200), a0, a1 - a0)
              ..arcTo(
                Rect.fromCircle(center: hub, radius: 70),
                a1,
                a0 - a1,
                false,
              )
              ..close();
            c.drawPath(wedge, Paint()..color = m.p.data[k]);
            final double mid = (a0 + a1) / 2;
            final Offset touch =
                hub + Offset(math.cos(mid), math.sin(mid)) * 140;
            skin.paintOver(
              c,
              SkinSurface(
                part: SkinPart.fanTile,
                rect: wedge.getBounds(),
                radius: 0,
                palette: m.p,
                seed: k,
                index: k,
                count: 5,
                shape: wedge,
                touch: touch,
                sincePress: <double>[
                  double.infinity,
                  0.08,
                  0.18,
                  0.5,
                  double.infinity,
                ][k],
              ),
            );
          }
        });
      }
    }

    if (_wants('stills')) {
      for (final _Mock m in mocks) {
        await _frame(tester, 'today_${m.name}', _screen, (Canvas c) {
          m.today(c, seconds: 2.2);
        });
        await _frame(tester, 'sheet_${m.name}', _screen, (Canvas c) {
          m.sheetScreen(c, seconds: 2.2);
        });
        await _frame(tester, 'states_${m.name}', _screen, m.states);
      }
    }

    if (_wants('press')) {
      for (final _Mock m in mocks) {
        // Both grounds in each brightness: the filled button, and a card,
        // where the fracture has room to show.
        for (final (String kind, IceControl k, Offset touch)
            in <(String, IceControl, Offset)>[
              ('filled', m.filled, const Offset(146, 628)),
              ('card', m.card2, const Offset(122, 548)),
            ]) {
          final IcePress press = IcePress(
            bounds: k.rrect,
            touch: touch,
            seed: 5,
            deep: k.style == IceSlabStyle.filled,
          );
          const Rect crop = Rect.fromLTWH(0, 470, 390, 330);
          for (int i = 0; i < 60; i++) {
            final double s = i / 60;
            await _frame(
              tester,
              'press_${kind}_${m.name}/f${_n(i)}',
              crop.size,
              (Canvas c) {
                c.translate(-crop.left, -crop.top);
                m.today(c, seconds: 3.5, press: (k, press, s));
              },
            );
          }
        }
      }
    }

    final FrostSheet sheet = FrostSheet(_screen);
    if (_wants('page') ||
        _wants('place') ||
        _wants('launch') ||
        _wants('theme')) {
      for (final _Mock m in mocks) {
        sheet.rasterize(m.t, _ratio);
      }
    }

    if (_wants('page')) {
      for (final _Mock m in mocks) {
        final IcePageTransition page = IcePageTransition(sheet);
        for (int i = 0; i < 48; i++) {
          final double p = i / 47;
          await _frame(tester, 'page_${m.name}/f${_n(i)}', _screen, (Canvas c) {
            if (IcePageTransition.showsNew(p)) {
              m.second(c, seconds: 1);
            } else {
              m.today(c, seconds: 1);
            }
            page.paint(c, m.t, p);
          });
        }
      }
    }

    if (_wants('place')) {
      for (final _Mock m in mocks) {
        final IcePlaceSwitch place = IcePlaceSwitch(sheet);
        for (int i = 0; i < 36; i++) {
          final double p = i / 35;
          final double x = place.split(p);
          await _frame(tester, 'place_${m.name}/f${_n(i)}', _screen, (
            Canvas c,
          ) {
            // Forward: the pane travels right to left; the old place is
            // ahead of it, the new one behind.
            c.save();
            c.clipRect(Rect.fromLTRB(0, 0, x, _screen.height));
            m.today(c, seconds: 1);
            c.restore();
            c.save();
            c.clipRect(Rect.fromLTRB(x, 0, _screen.width, _screen.height));
            m.second(c, seconds: 1);
            c.restore();
            place.paint(c, m.t, p);
          });
        }
      }
    }

    if (_wants('launch')) {
      for (final _Mock m in mocks) {
        final IceLaunch launch = IceLaunch(sheet);
        for (int i = 0; i < 72; i++) {
          final double p = i / 71;
          await _frame(tester, 'launch_${m.name}/f${_n(i)}', _screen, (
            Canvas c,
          ) {
            m.today(c, seconds: p * 1.2, frost: iceSpan(p, 0.35, 1));
            launch.paint(c, m.t, p);
          });
        }
      }
    }

    if (_wants('theme')) {
      for (final _Mock m in mocks) {
        final IceThemeSwitch sw = IceThemeSwitch(
          sheet,
          tap: const Offset(300, 520),
        );
        for (int i = 0; i < 102; i++) {
          final double p = i / 101;
          await _frame(tester, 'theme_${m.name}/f${_n(i)}', _screen, (
            Canvas c,
          ) {
            if (IceThemeSwitch.showsNew(p)) {
              m.today(c, seconds: p * 1.7);
            } else {
              _paperToday(c, m.t.dark);
            }
            sw.paint(c, m.t, p);
          });
        }
      }
    }

    if (_wants('saved')) {
      for (final _Mock m in mocks) {
        final IceBloom bloom = IceBloom(
          center: const Offset(195, 770),
          radius: 104,
          seed: 4,
        );
        for (int i = 0; i < 90; i++) {
          final double p = i / 89;
          await _frame(tester, 'saved_${m.name}/f${_n(i)}', _screen, (
            Canvas c,
          ) {
            m.sheetScreen(c, seconds: 4 + p * 1.5, savePressed: p < 0.08);
            bloom.paint(c, m.t, p);
          });
        }
      }
    }

    if (_wants('backdrop')) {
      for (final _Mock m in mocks) {
        final double t0 = m.busiestWindow(3);
        for (int i = 0; i < 90; i++) {
          await _frame(tester, 'backdrop_${m.name}/f${_n(i)}', _screen, (
            Canvas c,
          ) {
            m.today(c, seconds: t0 + i / 30);
          });
        }
      }
    }
  }, skip: _dir.isEmpty);

  // The undo bar in the theme's ice, as the app shows it.
  testWidgets('Deep Freeze undo bar', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(390 * 2, 240 * 2);
    addTearDown(tester.view.reset);
    for (final Brightness b in Brightness.values) {
      final GlobalKey frame = GlobalKey();
      final GlobalKey<ScaffoldMessengerState> messenger =
          GlobalKey<ScaffoldMessengerState>();
      await tester.pumpWidget(
        RepaintBoundary(
          key: frame,
          child: MaterialApp(
            key: ValueKey<Brightness>(b),
            debugShowCheckedModeBanner: false,
            theme: appTheme(b, deepfreezeTheme),
            scaffoldMessengerKey: messenger,
            home: const Scaffold(),
          ),
        ),
      );
      showUndoBar(
        messenger.currentState!,
        const TextSpan(text: 'Logged 1 drink of Water at 11:34'),
        detail: 'What was going on?',
        onUndo: () {},
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.runAsync(() async {
        final ui.Image img =
            await (frame.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final ByteData? png = await img.toByteData(
          format: ui.ImageByteFormat.png,
        );
        final File f = File('$_dir/undo_bar_${b.name}.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(png!.buffer.asUint8List());
      });
    }
  }, skip: _dir.isEmpty || !_wants('bar'));
}

String _n(int i) => i.toString().padLeft(4, '0');

Future<void> _frame(
  WidgetTester tester,
  String name,
  Size size,
  void Function(Canvas) draw,
) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec);
  c.scale(_ratio);
  draw(c);
  final ui.Picture pic = rec.endRecording();
  await tester.runAsync(() async {
    final ui.Image img = await pic.toImage(
      (size.width * _ratio).round(),
      (size.height * _ratio).round(),
    );
    final ByteData? png = await img.toByteData(format: ui.ImageByteFormat.png);
    final File f = File('$_dir/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(png!.buffer.asUint8List());
    img.dispose();
  });
  pic.dispose();
}

typedef _Press = (IceControl, IcePress, double);

// A Today-like screen: header, the dial, two cards, three kinds of button, a
// round button, the place bar and the Log gem; a second place; a sheet.
class _Mock {
  _Mock(this.t)
    : backdrop = IceBackdrop(_screen),
      veil = IceVeil(_screen),
      rim = IceDialRim(center: const Offset(195, 262), radius: 112, width: 16),
      card1 = _ctl(16, 410, 374, 500, 20, IceSlabStyle.card, 21),
      card2 = _ctl(16, 512, 374, 590, 20, IceSlabStyle.card, 22),
      filled = _ctl(16, 608, 206, 656, 24, IceSlabStyle.filled, 31),
      outlined = _ctl(216, 608, 374, 656, 24, IceSlabStyle.outlined, 32),
      quiet = _ctl(16, 680, 160, 716, 18, IceSlabStyle.quiet, 33),
      coin = _ctl(306, 674, 350, 718, 22, IceSlabStyle.coin, 34),
      bead = _ctl(254, 678, 290, 714, 18, IceSlabStyle.bead, 35),
      bar = _ctl(16, 752, 374, 812, 30, IceSlabStyle.bar, 41),
      gem = IceLogGem(center: const Offset(195, 772), radius: 30),
      plan = _ctl(16, 150, 374, 330, 22, IceSlabStyle.card, 51),
      rows = <IceControl>[
        for (int i = 0; i < 3; i++)
          _ctl(
            16,
            346.0 + i * 84,
            374,
            418.0 + i * 84,
            18,
            IceSlabStyle.card,
            52 + i,
          ),
      ],
      sheet = _ctl(0, 420, 390, 900, 28, IceSlabStyle.sheet, 61),
      save = _ctl(20, 742, 370, 794, 26, IceSlabStyle.filled, 62),
      less = _ctl(40, 560, 96, 616, 28, IceSlabStyle.coin, 63),
      more = _ctl(294, 560, 350, 616, 28, IceSlabStyle.coin, 64);

  static IceControl _ctl(
    double l,
    double tp,
    double r,
    double b,
    double radius,
    IceSlabStyle style,
    int seed,
  ) => IceControl(
    style == IceSlabStyle.sheet
        ? RRect.fromLTRBAndCorners(
            l,
            tp,
            r,
            b,
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
          )
        : RRect.fromLTRBR(l, tp, r, b, Radius.circular(radius)),
    style: style,
    seed: seed,
  );

  final IceTones t;
  final IceBackdrop backdrop;
  final IceVeil veil;
  final IceDialRim rim;
  final IceControl card1, card2, filled, outlined, quiet, coin, bead, bar;
  final IceLogGem gem;
  final IceControl plan;
  final List<IceControl> rows;
  final IceControl sheet, save, less, more;

  String get name => t.dark ? 'dark' : 'light';
  DialPalette get p => t.palette;

  // Where in the first minute three seconds hold the most shimmers and
  // drips, so the backdrop sequence shows them.
  double busiestWindow(double len) {
    double best = 0;
    int bestScore = -1;
    for (double t0 = 0; t0 < 60; t0 += 0.5) {
      int score = 0;
      for (double s = t0; s < t0 + len; s += 0.1) {
        for (final IceControl k in <IceControl>[filled, outlined, coin, bar]) {
          if (k.animatingAt(s)) score++;
        }
        if (filled.icicles!.dripAt(s) != null) score += 2;
        if (bar.icicles!.dripAt(s) != null) score += 2;
      }
      if (score > bestScore) {
        bestScore = score;
        best = t0;
      }
    }
    return best;
  }

  void _control(
    Canvas c,
    IceControl k,
    double seconds,
    double frost,
    _Press? press,
    void Function() label, {
    bool live = true,
  }) {
    final bool hit = press != null && press.$1 == k;
    c.save();
    if (hit) {
      final Offset o = IcePress.joltAt(press.$3);
      c.translate(o.dx, o.dy);
    }
    k.paint(
      c,
      t,
      frost: hit ? math.min(frost, IcePress.frostAt(press.$3)) : frost,
      seconds: live ? seconds : null,
      pressed: hit && press.$3 < 0.3,
    );
    label();
    if (hit) press.$2.paintOnControl(c, t, press.$3);
    c.restore();
  }

  void today(Canvas c, {double seconds = 0, double frost = 1, _Press? press}) {
    backdrop.paint(c, t, seconds);
    _header(c, 'WEDNESDAY 9 DECEMBER', 'Today');

    rim.paint(
      c,
      t,
      frost: frost,
      shimmer: iceShimmerPhase(seconds, 7, period: 9, sweep: 1.6),
    );
    _text(
      c,
      '6',
      const Offset(195, 222),
      DialFonts.display,
      64,
      FontWeight.w800,
      p.text,
      center: true,
    );
    _text(
      c,
      'logged today',
      const Offset(195, 300),
      DialFonts.text,
      14,
      FontWeight.w500,
      p.muted,
      center: true,
    );

    _control(c, card1, seconds, frost, press, () {
      _bead(c, const Offset(40, 440), 0);
      _text(
        c,
        'Coffee',
        const Offset(56, 431),
        DialFonts.text,
        16,
        FontWeight.w600,
        p.text,
      );
      _text(
        c,
        '3 drinks',
        const Offset(350, 431),
        DialFonts.mono,
        15,
        FontWeight.w500,
        p.dataInk[0],
        right: true,
      );
      _bead(c, const Offset(40, 472), 4);
      _text(
        c,
        'Doomscrolling',
        const Offset(56, 463),
        DialFonts.text,
        16,
        FontWeight.w600,
        p.text,
      );
      _text(
        c,
        '45 min',
        const Offset(350, 463),
        DialFonts.mono,
        15,
        FontWeight.w500,
        p.dataInk[4],
        right: true,
      );
    });
    _control(c, card2, seconds, frost, press, () {
      _text(
        c,
        'UPPER BODY',
        const Offset(36, 528),
        DialFonts.text,
        11,
        FontWeight.w700,
        p.muted,
        spacing: 1.4,
      );
      _text(
        c,
        'Push and pull, 40 min',
        const Offset(36, 546),
        DialFonts.display,
        19,
        FontWeight.w700,
        p.text,
      );
    });
    _control(c, filled, seconds, frost, press, () {
      _text(
        c,
        'Start session',
        const Offset(111, 621),
        DialFonts.text,
        16,
        FontWeight.w700,
        p.onAccent,
        center: true,
      );
    });
    _control(c, outlined, seconds, frost, press, () {
      _text(
        c,
        'Move',
        const Offset(295, 621),
        DialFonts.text,
        16,
        FontWeight.w700,
        p.text,
        center: true,
      );
    });
    _control(c, quiet, seconds, frost, press, () {
      _text(
        c,
        'See all trends',
        const Offset(88, 688),
        DialFonts.text,
        15,
        FontWeight.w600,
        p.accent,
        center: true,
      );
    }, live: false);
    _control(c, bead, seconds, frost, press, () {
      _gear(c, const Offset(272, 696));
    }, live: false);
    _control(c, coin, seconds, frost, press, () {
      _plus(c, const Offset(328, 696), 7, p.text, 2);
    });
    _placeBar(c, seconds, frost);
    if (press != null) {
      press.$2.paintParticles(c, t, press.$3);
    }
    veil.paint(c, t);
  }

  // Training, as the place a transition arrives at.
  void second(Canvas c, {double seconds = 0}) {
    backdrop.paint(c, t, seconds);
    _header(c, 'WEEK 6 OF 12', 'Training');
    _control(c, plan, seconds, 1, null, () {
      _text(
        c,
        'TODAY',
        const Offset(36, 170),
        DialFonts.text,
        11,
        FontWeight.w700,
        p.muted,
        spacing: 1.4,
      );
      _text(
        c,
        'Push and pull',
        const Offset(36, 188),
        DialFonts.display,
        26,
        FontWeight.w800,
        p.text,
      );
      _text(
        c,
        '40 min · 6 moves · dumbbells',
        const Offset(36, 224),
        DialFonts.text,
        14,
        FontWeight.w500,
        p.muted,
      );
      for (int i = 0; i < 7; i++) {
        final Rect r = Rect.fromLTWH(36.0 + i * 46, 262, 38, 38);
        c.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(19)),
          Paint()
            ..style = i < 3 ? PaintingStyle.fill : PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = i < 3 ? iceAlpha(p.accent, 0.85) : p.outline,
        );
        _text(
          c,
          'MTWTFSS'[i],
          r.center - const Offset(0, 9),
          DialFonts.text,
          13,
          FontWeight.w700,
          i < 3 ? p.onAccent : p.muted,
          center: true,
        );
      }
    });
    const List<(String, String)> items = <(String, String)>[
      ('Kit and loads', 'Dumbbells, 2 to 24 kg'),
      ('Schedule', 'Mon, Tue, Wed, Fri, Sat'),
      ('Progress', '3 sessions this week'),
    ];
    for (int i = 0; i < 3; i++) {
      final double y = 346.0 + i * 84;
      _control(c, rows[i], seconds, 1, null, () {
        _text(
          c,
          items[i].$1,
          Offset(36, y + 16),
          DialFonts.text,
          16,
          FontWeight.w700,
          p.text,
        );
        _text(
          c,
          items[i].$2,
          Offset(36, y + 40),
          DialFonts.text,
          14,
          FontWeight.w500,
          p.muted,
        );
      });
    }
    _placeBar(c, seconds, 1, on: 1);
    veil.paint(c, t);
  }

  // Today under the amount sheet: the sheet's chrome and its buttons.
  void sheetScreen(Canvas c, {double seconds = 0, bool savePressed = false}) {
    today(c, seconds: seconds);
    c.drawRect(Offset.zero & _screen, Paint()..color = p.scrim);
    _control(c, sheet, seconds, 1, null, () {
      paintIceGrabber(c, const Offset(195, 434), t);
      _text(
        c,
        'Coffee',
        const Offset(195, 462),
        DialFonts.display,
        24,
        FontWeight.w800,
        p.text,
        center: true,
      );
      _text(
        c,
        'How many?',
        const Offset(195, 498),
        DialFonts.text,
        15,
        FontWeight.w500,
        p.muted,
        center: true,
      );
      _text(
        c,
        '2',
        const Offset(195, 548),
        DialFonts.display,
        60,
        FontWeight.w800,
        p.text,
        center: true,
      );
      _text(
        c,
        'drinks',
        const Offset(195, 626),
        DialFonts.text,
        15,
        FontWeight.w500,
        p.muted,
        center: true,
      );
      _text(
        c,
        'Now · 15:30',
        const Offset(195, 690),
        DialFonts.mono,
        14,
        FontWeight.w500,
        p.muted,
        center: true,
      );
    }, live: false);
    _control(c, less, seconds, 1, null, () {
      _minus(c, const Offset(68, 588));
    });
    _control(c, more, seconds, 1, null, () {
      _plus(c, const Offset(322, 588), 8, p.text, 2.4);
    });
    save.paint(c, t, seconds: seconds, pressed: savePressed);
    _text(
      c,
      'Save',
      const Offset(195, 757),
      DialFonts.text,
      17,
      FontWeight.w700,
      p.onAccent,
      center: true,
    );
  }

  // Every button kind at rest, pressed and disabled.
  void states(Canvas c) {
    backdrop.paint(c, t, 1);
    _header(c, 'BUTTONS', 'At rest, pressed, off');
    const List<String> heads = <String>['Rest', 'Pressed', 'Off'];
    for (int col = 0; col < 3; col++) {
      _text(
        c,
        heads[col],
        Offset(72.0 + col * 124, 150),
        DialFonts.text,
        12,
        FontWeight.w700,
        p.muted,
        center: true,
      );
    }
    final List<(IceSlabStyle, String, double)> kinds =
        <(IceSlabStyle, String, double)>[
          (IceSlabStyle.filled, 'Start', 48),
          (IceSlabStyle.outlined, 'Move', 48),
          (IceSlabStyle.quiet, 'See all', 40),
          (IceSlabStyle.card, 'Card', 64),
          (IceSlabStyle.bead, '', 40),
          (IceSlabStyle.coin, '', 48),
        ];
    double y = 178;
    for (final (IceSlabStyle style, String label, double h) in kinds) {
      for (int col = 0; col < 3; col++) {
        final bool round =
            style == IceSlabStyle.bead || style == IceSlabStyle.coin;
        final double w = round ? h : 112;
        final Rect r = Rect.fromCenter(
          center: Offset(72.0 + col * 124, y + h / 2),
          width: w,
          height: h,
        );
        final IceControl k = IceControl(
          RRect.fromRectAndRadius(
            r,
            Radius.circular(style == IceSlabStyle.card ? 18 : h / 2),
          ),
          style: style,
          seed: 70 + col,
        );
        final Color ink = col == 2
            ? p.muted
            : style == IceSlabStyle.filled
            ? p.onAccent
            : style == IceSlabStyle.quiet
            ? p.accent
            : p.text;
        k.paint(c, t, pressed: col == 1, disabled: col == 2);
        if (label.isNotEmpty) {
          _text(
            c,
            label,
            r.center - const Offset(0, 10),
            DialFonts.text,
            16,
            FontWeight.w700,
            ink,
            center: true,
          );
        } else if (style == IceSlabStyle.coin) {
          _plus(c, r.center, 7, ink, 2);
        } else {
          _gear(c, r.center, color: ink);
        }
      }
      y += h + 34;
    }
    veil.paint(c, t);
  }

  void _header(Canvas c, String eyebrow, String title) {
    _text(
      c,
      eyebrow,
      const Offset(24, 58),
      DialFonts.text,
      12,
      FontWeight.w700,
      p.muted,
      spacing: 1.6,
    );
    _text(
      c,
      title,
      const Offset(24, 76),
      DialFonts.display,
      34,
      FontWeight.w800,
      p.text,
    );
  }

  void _placeBar(Canvas c, double seconds, double frost, {int on = 0}) {
    bar.paint(c, t, frost: frost, seconds: seconds);
    const List<(double, String)> places = <(double, String)>[
      (56, 'Today'),
      (124, 'Training'),
      (266, 'Food'),
      (334, 'Coach'),
    ];
    for (int i = 0; i < places.length; i++) {
      final (double x, String label) = places[i];
      _dot(c, Offset(x, 772), i == on);
      _text(
        c,
        label,
        Offset(x, 784),
        DialFonts.text,
        11,
        i == on ? FontWeight.w700 : FontWeight.w500,
        i == on ? p.text : p.muted,
        center: true,
      );
    }
    gem.paint(c, t, frost: frost, seconds: seconds);
    _plus(c, const Offset(195, 772), 10, p.onAccent, 3);
  }

  void _bead(Canvas c, Offset at, int habit) {
    c.drawCircle(at, 6, Paint()..color = p.data[habit]);
    c.drawCircle(
      at,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = p.dataRim[habit],
    );
  }

  void _dot(Canvas c, Offset at, bool on) {
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = on ? p.text : p.muted;
    c.drawCircle(at - const Offset(0, 6), 7, s);
    if (on) c.drawCircle(at - const Offset(0, 6), 3, Paint()..color = p.text);
  }

  void _gear(Canvas c, Offset at, {Color? color}) {
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = color ?? p.text;
    c.drawCircle(at, 5, s);
    for (int i = 0; i < 6; i++) {
      final double a = i * math.pi / 3;
      c.drawLine(
        at + Offset(math.cos(a), math.sin(a)) * 6.5,
        at + Offset(math.cos(a), math.sin(a)) * 9,
        s,
      );
    }
  }

  void _plus(Canvas c, Offset at, double r, Color color, double w) {
    final Paint s = Paint()
      ..color = color
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    c.drawLine(at - Offset(r, 0), at + Offset(r, 0), s);
    c.drawLine(at - Offset(0, r), at + Offset(0, r), s);
  }

  void _minus(Canvas c, Offset at) {
    c.drawLine(
      at - const Offset(8, 0),
      at + const Offset(8, 0),
      Paint()
        ..color = p.text
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
  }
}

// The app in Paper before the switch: flat paper and ink, no ice.
void _paperToday(Canvas c, bool dark) {
  final DialPalette p = dark ? DialPalette.dark : DialPalette.light;
  c.drawRect(Offset.zero & _screen, Paint()..color = p.bg);
  _text(
    c,
    'WEDNESDAY 9 DECEMBER',
    const Offset(24, 58),
    DialFonts.text,
    12,
    FontWeight.w700,
    p.muted,
    spacing: 1.6,
  );
  _text(
    c,
    'Today',
    const Offset(24, 76),
    DialFonts.display,
    34,
    FontWeight.w800,
    p.text,
  );
  c.drawCircle(
    const Offset(195, 262),
    112,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..color = p.surface2,
  );
  _text(
    c,
    '6',
    const Offset(195, 222),
    DialFonts.display,
    64,
    FontWeight.w800,
    p.text,
    center: true,
  );
  final Paint card = Paint()..color = p.surface;
  final Paint rim = Paint()
    ..style = PaintingStyle.stroke
    ..color = p.line;
  for (final RRect r in <RRect>[
    RRect.fromLTRBR(16, 410, 374, 500, const Radius.circular(20)),
    RRect.fromLTRBR(16, 512, 374, 590, const Radius.circular(20)),
  ]) {
    c.drawRRect(r, card);
    c.drawRRect(r, rim);
  }
  _text(
    c,
    'Coffee',
    const Offset(56, 431),
    DialFonts.text,
    16,
    FontWeight.w600,
    p.text,
  );
  _text(
    c,
    'Doomscrolling',
    const Offset(56, 463),
    DialFonts.text,
    16,
    FontWeight.w600,
    p.text,
  );
  _text(
    c,
    'Push and pull, 40 min',
    const Offset(36, 546),
    DialFonts.display,
    19,
    FontWeight.w700,
    p.text,
  );
  c.drawRRect(
    RRect.fromLTRBR(16, 608, 206, 656, const Radius.circular(24)),
    Paint()..color = p.accent,
  );
  _text(
    c,
    'Start session',
    const Offset(111, 621),
    DialFonts.text,
    16,
    FontWeight.w700,
    p.onAccent,
    center: true,
  );
  c.drawRRect(
    RRect.fromLTRBR(216, 608, 374, 656, const Radius.circular(24)),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = p.outline,
  );
  _text(
    c,
    'Move',
    const Offset(295, 621),
    DialFonts.text,
    16,
    FontWeight.w700,
    p.text,
    center: true,
  );
  c.drawRect(const Rect.fromLTWH(0, 744, 390, 100), Paint()..color = p.surface);
  c.drawCircle(const Offset(195, 780), 28, Paint()..color = p.accent);
}

void _text(
  Canvas c,
  String s,
  Offset at,
  String family,
  double size,
  FontWeight weight,
  Color color, {
  bool center = false,
  bool right = false,
  double spacing = 0,
}) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        fontFeatures: DialFonts.tabular,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final double dx = center ? -tp.width / 2 : (right ? -tp.width : 0);
  tp.paint(c, at + Offset(dx, 0));
  tp.dispose();
}
