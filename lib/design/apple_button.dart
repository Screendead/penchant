import 'package:material_ui/material_ui.dart';

// Apple's Human Interface Guidelines allow a Sign in with Apple button only in
// black or white, logo and title the same colour; the shape, size and title
// font may follow the app. The logo is the Apple glyph of the system font.
const String _appleLogo = '';

const TextStyle _system = TextStyle(
  fontFamily: 'CupertinoSystemText',
  fontFamilyFallback: <String>['.AppleSystemUIFont'],
  fontWeight: FontWeight.w600,
  height: 1,
);

// Full width, as tall as the sign-in screen's primary button: black on a light
// screen, white on a dark one. While busy it keeps its colours and shows a
// spinner.
class AppleSignInButton extends StatelessWidget {
  const AppleSignInButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color fill = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final Color ink = dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    return ElevatedButton(
      onPressed: busy ? () {} : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: ink,
        disabledBackgroundColor: fill,
        disabledForegroundColor: ink,
        overlayColor: ink.withValues(alpha: 0.12),
        elevation: 0,
        minimumSize: const Size.fromHeight(54),
        padding: const EdgeInsets.symmetric(horizontal: 20),
      ),
      child: busy
          ? Semantics(
              label: label,
              child: SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: ink,
                  backgroundColor: ink.withValues(alpha: 0.3),
                ),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ExcludeSemantics(
                  child: Text(
                    _appleLogo,
                    style: _system.copyWith(fontSize: 19, color: ink),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: _system.copyWith(fontSize: 17, color: ink),
                  ),
                ),
              ],
            ),
    );
  }
}
