import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';

/// The note on a mood log: what was going on, in the person's own words.
class MoodNoteField extends StatelessWidget {
  const MoodNoteField({
    super.key,
    required this.controller,
    this.focusNode,
    this.onChanged,
    this.errorText,
    this.helperText,
    this.unfocusOnTapOutside = true,
  });

  static const Key fieldKey = ValueKey<String>('mood-note');
  static const String hint = 'What was going on? For you to read later.';

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final String? helperText;

  /// Off on the wheel: dropping the keyboard as a finger lands would slide
  /// the wheel under it before the lift that picks.
  final bool unfocusOnTapOutside;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final BorderRadius radius = skinRadius(context, DialRadius.tile);
    return TextField(
      key: fieldKey,
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onTapOutside: unfocusOnTapOutside
          ? (_) => FocusScope.of(context).unfocus()
          : (_) {},
      minLines: 2,
      maxLines: 8,
      maxLength: maxMoodNoteLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      style: DialTypeScale.body.copyWith(color: theme.colorScheme.onSurface),
      // The count shows only near the end, where it helps.
      buildCounter:
          (
            BuildContext context, {
            required int currentLength,
            required bool isFocused,
            required int? maxLength,
          }) => maxLength != null && currentLength > maxLength - 200
          ? Text('$currentLength / $maxLength', style: _muted(dial))
          : null,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: DialTypeScale.body.copyWith(color: dial.muted),
        hintMaxLines: 3,
        errorText: errorText,
        errorMaxLines: 3,
        helperText: helperText,
        helperStyle: _muted(dial),
        helperMaxLines: 2,
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: dial.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: theme.colorScheme.onSurface, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: theme.colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: theme.colorScheme.error, width: 2),
        ),
      ),
    );
  }

  static TextStyle _muted(DialColors dial) =>
      DialTypeScale.bodyS.copyWith(color: dial.muted);
}
