import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';

// Chrome is ink on paper (paper on ink in dark). The five habit colours are
// kept out of every ColorScheme role, so no control shares a habit's colour.
ColorScheme dialColorScheme(DialPalette p) => ColorScheme(
  brightness: p.brightness,
  primary: p.accent,
  onPrimary: p.onAccent,
  primaryContainer: p.surface2,
  onPrimaryContainer: p.text,
  // Selection (navigation indicator, selected segment and chip) is ink.
  secondary: p.muted,
  onSecondary: p.bg,
  secondaryContainer: p.accent,
  onSecondaryContainer: p.onAccent,
  tertiary: p.muted,
  onTertiary: p.bg,
  tertiaryContainer: p.surface2,
  onTertiaryContainer: p.text,
  error: p.danger,
  onError: p.surface,
  errorContainer: p.dangerContainer,
  onErrorContainer: p.text,
  surface: p.bg,
  onSurface: p.text,
  onSurfaceVariant: p.muted,
  surfaceDim: p.surface2,
  surfaceBright: p.surface,
  surfaceContainerLowest: p.surface,
  surfaceContainerLow: p.surface,
  surfaceContainer: p.surface,
  surfaceContainerHigh: p.surface2,
  surfaceContainerHighest: p.surface2,
  outline: p.outline,
  outlineVariant: p.line,
  shadow: const Color(0xFF141B2D),
  scrim: p.scrim,
  inverseSurface: p.text,
  onInverseSurface: p.bg,
  inversePrimary: p.onAccent,
  surfaceTint: Colors.transparent,
);

TextTheme dialTextTheme(DialPalette p) {
  TextStyle display(FontWeight weight, double size, double line) => TextStyle(
    fontFamily: DialFonts.display,
    fontWeight: weight,
    fontSize: size,
    height: line / size,
    fontFeatures: DialFonts.tabular,
  );
  TextStyle text(FontWeight weight, double size, double line) => TextStyle(
    fontFamily: DialFonts.text,
    fontWeight: weight,
    fontSize: size,
    height: line / size,
    fontFeatures: DialFonts.tabular,
  );

  return TextTheme(
    displayLarge: display(FontWeight.w900, 57, 64),
    displayMedium: display(FontWeight.w900, 45, 52),
    displaySmall: display(FontWeight.w900, 36, 44),
    headlineLarge: DialTypeScale.displayXL,
    headlineMedium: DialTypeScale.displayL,
    headlineSmall: display(FontWeight.w700, 20, 26),
    titleLarge: display(FontWeight.w700, 20, 26),
    titleMedium: DialTypeScale.bodyL.copyWith(fontWeight: FontWeight.w600),
    titleSmall: DialTypeScale.label.copyWith(fontSize: 13, height: 18 / 13),
    bodyLarge: DialTypeScale.bodyL,
    bodyMedium: DialTypeScale.body,
    bodySmall: DialTypeScale.bodyS,
    labelLarge: DialTypeScale.label,
    labelMedium: DialTypeScale.label.copyWith(fontSize: 13, height: 18 / 13),
    labelSmall: text(FontWeight.w500, 11, 14),
  ).apply(bodyColor: p.text, displayColor: p.text);
}

ThemeData appTheme(
  Brightness brightness, [
  PenchantTheme penchant = PenchantTheme.paper,
]) {
  final DialPalette p = penchant.palette(brightness);
  final Skin skin = penchant.skin;
  final ColorScheme scheme = dialColorScheme(p);
  // The skin's faces, for every style that comes from the theme.
  final SkinType type = skin.type;
  TextStyle faced(TextStyle s) => switch (s.fontFamily) {
    DialFonts.text when type.text != null => s.copyWith(fontFamily: type.text),
    DialFonts.display when type.display != null => s.copyWith(
      fontFamily: type.display,
    ),
    DialFonts.mono when type.mono != null => s.copyWith(fontFamily: type.mono),
    _ => s,
  };
  final TextTheme plain = dialTextTheme(p);
  final bool refaced =
      type.text != null || type.display != null || type.mono != null;
  final TextTheme textTheme = !refaced
      ? plain
      : TextTheme(
          displayLarge: faced(plain.displayLarge!),
          displayMedium: faced(plain.displayMedium!),
          displaySmall: faced(plain.displaySmall!),
          headlineLarge: faced(plain.headlineLarge!),
          headlineMedium: faced(plain.headlineMedium!),
          headlineSmall: faced(plain.headlineSmall!),
          titleLarge: faced(plain.titleLarge!),
          titleMedium: faced(plain.titleMedium!),
          titleSmall: faced(plain.titleSmall!),
          bodyLarge: faced(plain.bodyLarge!),
          bodyMedium: faced(plain.bodyMedium!),
          bodySmall: faced(plain.bodySmall!),
          labelLarge: faced(plain.labelLarge!),
          labelMedium: faced(plain.labelMedium!),
          labelSmall: faced(plain.labelSmall!),
        );
  final DialType plainType = DialType.colored(p.text, p.muted);
  final DialType dialType = !refaced
      ? plainType
      : DialType(
          displayXL: faced(plainType.displayXL),
          displayL: faced(plainType.displayL),
          displayM: faced(plainType.displayM),
          dialNumeral: faced(plainType.dialNumeral),
          monoXL: faced(plainType.monoXL),
          monoL: faced(plainType.monoL),
          monoM: faced(plainType.monoM),
          monoS: faced(plainType.monoS),
          dialTime: faced(plainType.dialTime),
        );
  final TextStyle label = textTheme.labelLarge!;

  // A skin's backdrop lies under every pushed page.
  PageTransitionsBuilder grounded(PageTransitionsBuilder builder) =>
      skin.backdrop == null ? builder : SkinPageTransitions(builder);

  // A text or icon button the skin dresses keeps its own Material: the skin
  // paints inside its shape and answers its presses.
  ButtonStyle within(ButtonStyle style, SkinPart part) => !skin.skins(part)
      ? style
      : style.copyWith(
          backgroundBuilder:
              (BuildContext context, Set<WidgetState> states, Widget? child) =>
                  SkinButtonChrome(
                    part: part,
                    states: states,
                    child: child ?? const SizedBox.shrink(),
                  ),
        );

  // A Material button the skin dresses: its Material becomes a clear box
  // with room round the pill, and the skin draws the pill and what lies on
  // it. Material clips a button with a layer builder to its shape, which is
  // why the shape is the box and not the pill. The room comes from the
  // visual density, which grows the box whatever size a call site asks for
  // (a call site's minimumSize would replace the theme's).
  ButtonStyle dressed(ButtonStyle style, SkinPart part) {
    if (!skin.skins(part)) return style;
    final EdgeInsets room = skin.buttonRoom;
    return style.copyWith(
      backgroundColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      shape: const WidgetStatePropertyAll<OutlinedBorder>(SkinButtonBox()),
      visualDensity: VisualDensity(
        horizontal: (room.horizontal / 8).clamp(0, 4),
        vertical: (room.vertical / 4).clamp(0, 4),
      ),
      backgroundBuilder:
          (BuildContext context, Set<WidgetState> states, Widget? child) =>
              SkinButtonChrome(
                part: part,
                states: states,
                child: child ?? const SizedBox.shrink(),
              ),
    );
  }

  const StadiumBorder pill = StadiumBorder();
  final RoundedRectangleBorder card = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(DialRadius.card),
  );
  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(DialRadius.input),
        borderSide: BorderSide(color: color, width: width),
      );

  // The system's focus ring: 2px of accent at a 2px offset. strokeAlign 3
  // centres a 2px stroke 3px outside the shape, so it spans 2px to 4px.
  const double focusWidth = 2;
  final BorderSide focusRing = BorderSide(
    color: p.accent,
    width: focusWidth,
    strokeAlign: 3,
  );
  // A button with no fill takes the ring on its own edge.
  final BorderSide focusEdge = BorderSide(color: p.accent, width: focusWidth);
  WidgetStateProperty<BorderSide?> sideWhenFocused(
    BorderSide focused, [
    BorderSide? rest,
  ]) => WidgetStateProperty.resolveWith(
    (Set<WidgetState> s) => s.contains(WidgetState.focused) ? focused : rest,
  );

  final ButtonStyle primaryButton = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> s) =>
          s.contains(WidgetState.disabled) ? p.surface2 : p.accent,
    ),
    foregroundColor: WidgetStateProperty.resolveWith(
      (Set<WidgetState> s) =>
          s.contains(WidgetState.disabled) ? p.muted : p.onAccent,
    ),
    overlayColor: WidgetStatePropertyAll<Color>(
      p.onAccent.withValues(alpha: 0.12),
    ),
    elevation: const WidgetStatePropertyAll<double>(0),
    textStyle: WidgetStatePropertyAll<TextStyle>(label),
    minimumSize: const WidgetStatePropertyAll<Size>(
      Size(64, DialSize.pillHeight),
    ),
    padding: const WidgetStatePropertyAll<EdgeInsets>(
      EdgeInsets.symmetric(horizontal: DialSpace.xl),
    ),
    shape: const WidgetStatePropertyAll<OutlinedBorder>(pill),
    side: sideWhenFocused(focusRing),
  );
  final ButtonStyle skinnedPrimary = dressed(
    primaryButton,
    SkinPart.filledButton,
  );

  // Selection is ink: Material's time picker marks the selected hour or
  // minute with primaryContainer, which here is the same surface2 as an
  // unselected one. A focused input field keeps a surface fill so its accent
  // cursor and border show.
  bool selectedOnly(Set<WidgetState> s) =>
      s.contains(WidgetState.selected) && !s.contains(WidgetState.focused);
  OutlineInputBorder timeFieldBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: scheme,
    textTheme: textTheme,
    fontFamily: DialFonts.text,
    scaffoldBackgroundColor: p.bg,
    canvasColor: p.bg,
    dividerColor: p.line,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        for (final TargetPlatform platform in TargetPlatform.values)
          platform: grounded(
            skin.pageTransitions ??
                DialPageTransitionsBuilder(
                  backGesture: platform == TargetPlatform.iOS,
                ),
          ),
      },
    ),
    extensions: <ThemeExtension<dynamic>>[
      DialColors.fromPalette(p),
      dialType,
      TrainColors.fromPalette(penchant.train(brightness)),
      SkinTheme(skin: skin, palette: p),
    ],
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.22),
      selectionHandleColor: p.accent,
    ),
    iconTheme: IconThemeData(color: p.text),
    // Every back button is the design's chevron, as on the back circle.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (BuildContext context) =>
          const StrokeIcon(DialGlyph.left, size: 20),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: DialTypeScale.displayL.copyWith(
        fontSize: 21,
        height: 26 / 21,
        color: p.text,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      floatingLabelBehavior: FloatingLabelBehavior.always,
      floatingLabelAlignment: FloatingLabelAlignment.center,
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: DialSpace.l,
        vertical: DialSpace.m,
      ),
      labelStyle: textTheme.bodyLarge!.copyWith(color: p.muted),
      floatingLabelStyle: textTheme.bodyLarge!.copyWith(color: p.text),
      hintStyle: textTheme.bodyLarge!.copyWith(
        color: p.muted,
        fontWeight: FontWeight.w400,
      ),
      prefixIconColor: p.muted,
      suffixIconColor: p.muted,
      border: inputBorder(p.outline),
      enabledBorder: inputBorder(p.outline),
      focusedBorder: inputBorder(p.accent, 2),
      errorBorder: inputBorder(p.danger),
      focusedErrorBorder: inputBorder(p.danger, 2),
      disabledBorder: inputBorder(p.line),
      errorStyle: textTheme.bodySmall!.copyWith(color: p.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(style: skinnedPrimary),
    elevatedButtonTheme: ElevatedButtonThemeData(style: skinnedPrimary),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: dressed(
        OutlinedButton.styleFrom(
          foregroundColor: p.text,
          textStyle: label,
          minimumSize: const Size(64, DialSize.pillHeight),
          shape: pill,
        ).copyWith(
          side: sideWhenFocused(focusEdge, BorderSide(color: p.outline)),
        ),
        SkinPart.outlinedButton,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: within(
        TextButton.styleFrom(
          foregroundColor: p.text,
          textStyle: label,
          minimumSize: const Size(DialSize.minTapTarget, DialSize.minTapTarget),
          shape: pill,
        ).copyWith(side: sideWhenFocused(focusEdge)),
        SkinPart.textButton,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: within(
        IconButton.styleFrom(
          foregroundColor: p.text,
        ).copyWith(side: sideWhenFocused(focusEdge)),
        SkinPart.iconButton,
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      hourMinuteColor: WidgetStateColor.resolveWith(
        (Set<WidgetState> s) => selectedOnly(s) ? p.accent : p.surface,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (Set<WidgetState> s) => selectedOnly(s) ? p.onAccent : p.text,
      ),
      dayPeriodColor: WidgetStateColor.resolveWith(
        (Set<WidgetState> s) =>
            s.contains(WidgetState.selected) ? p.accent : Colors.transparent,
      ),
      dayPeriodTextColor: WidgetStateColor.resolveWith(
        (Set<WidgetState> s) =>
            s.contains(WidgetState.selected) ? p.onAccent : p.muted,
      ),
      dayPeriodBorderSide: BorderSide(color: p.outline),
      dialBackgroundColor: p.surface,
      // Replaces Material's, whose fields have no border at rest and whose
      // hint (the current value, shown while a field is unfocused) is 36%.
      inputDecorationTheme: InputDecorationThemeData(
        contentPadding: EdgeInsets.zero,
        filled: true,
        enabledBorder: timeFieldBorder(p.outline),
        focusedBorder: timeFieldBorder(p.accent, 2),
        errorBorder: timeFieldBorder(p.danger, 2),
        focusedErrorBorder: timeFieldBorder(p.danger, 2),
        hintStyle: textTheme.displayMedium!.copyWith(color: p.muted),
        errorStyle: const TextStyle(fontSize: 0),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      // Material's is onSurface at 60%: 4.2:1 on surface2 in light.
      subHeaderForegroundColor: p.muted,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const CircleBorder(),
      largeSizeConstraints: const BoxConstraints.tightFor(
        width: DialSize.logButton,
        height: DialSize.logButton,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> s) =>
              s.contains(WidgetState.selected) ? p.accent : p.surface2,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (Set<WidgetState> s) => s.contains(WidgetState.disabled)
              ? p.muted.withValues(alpha: 0.5)
              : s.contains(WidgetState.selected)
              ? p.onAccent
              : p.muted,
        ),
        textStyle: WidgetStatePropertyAll<TextStyle>(textTheme.labelMedium!),
        side: const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
        shape: const WidgetStatePropertyAll<OutlinedBorder>(pill),
      ),
    ),
    chipTheme: ChipThemeData(
      color: WidgetStateProperty.resolveWith(
        (Set<WidgetState> s) =>
            s.contains(WidgetState.selected) ? p.accent : p.surface2,
      ),
      labelStyle: textTheme.labelMedium!.copyWith(
        color: WidgetStateColor.resolveWith(
          (Set<WidgetState> s) =>
              s.contains(WidgetState.selected) ? p.onAccent : p.text,
        ),
      ),
      checkmarkColor: p.onAccent,
      iconTheme: IconThemeData(color: p.muted, size: 18),
      side: BorderSide.none,
      shape: pill,
      padding: const EdgeInsets.symmetric(horizontal: DialSpace.xxs),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.text,
      contentTextStyle: textTheme.bodyMedium!.copyWith(
        color: p.bg,
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
      actionTextColor: p.bg,
      closeIconColor: p.bg,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(
        DialSpace.m,
        0,
        DialSpace.m,
        DialSpace.m,
      ),
      // Half the pill height: a one-line bar is a pill, a longer one stays
      // rounded without clipping its text.
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DialSize.pillHeight / 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: card,
      barrierColor: p.scrim,
      titleTextStyle: textTheme.headlineSmall,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      modalBackgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
      modalBarrierColor: p.scrim,
      dragHandleColor: p.outline,
      shape: skin.skins(SkinPart.sheet)
          ? SkinDecorShape(
              skin: skin,
              palette: p,
              part: SkinPart.sheet,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(DialRadius.sheet),
              ),
            )
          : const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(DialRadius.sheet),
              ),
            ),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DialRadius.card),
        side: BorderSide(color: p.line),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.muted,
      textColor: p.text,
      subtitleTextStyle: textTheme.bodySmall!.copyWith(color: p.muted),
    ),
    dividerTheme: DividerThemeData(color: p.line, space: 1, thickness: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.accent,
      linearTrackColor: p.surface2,
      circularTrackColor: Colors.transparent,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.outline,
      thumbColor: p.accent,
      overlayColor: p.accent,
      overlayShape: const SliderRingOverlay(),
      valueIndicatorColor: p.text,
      valueIndicatorTextStyle: textTheme.labelMedium!.copyWith(color: p.bg),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: p.text,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      textStyle: textTheme.bodySmall!.copyWith(color: p.bg),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: card,
      textStyle: textTheme.bodyLarge,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(p.surface),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
        elevation: const WidgetStatePropertyAll<double>(2),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DialRadius.tile),
          ),
        ),
      ),
    ),
  );
}

// The slider's hover, focus and drag halo as a 2 pt accent ring round the
// thumb, not Material's 12% disc, which is about 1.2:1 against the ground.
class SliderRingOverlay extends SliderComponentShape {
  const SliderRingOverlay({this.radius = 16});

  final double radius;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      Size.fromRadius(radius + 2);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final double t = activationAnimation.value;
    if (t == 0) {
      return;
    }
    final Color color = sliderTheme.overlayColor ?? const Color(0xFF000000);
    context.canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color.withValues(alpha: color.a * t),
    );
  }
}
