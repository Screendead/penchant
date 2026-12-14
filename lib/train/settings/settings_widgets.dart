import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/model.dart' show kgPerPound;
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/settings/loads_draft.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Pushes [page] as a settings page.
Future<T?> pushSettings<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push(DialPageRoute<T>(builder: (_) => page));

/// A line or two under a card saying what a setting does.
class SettingsFoot extends StatelessWidget {
  const SettingsFoot(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, DialSpace.s, 4, 0),
    child: Text(
      text,
      style: DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted),
    ),
  );
}

/// The space between one section of a settings page and the next.
const Widget settingsGap = SizedBox(height: DialSpace.xl);

/// A quiet stand-in while the profile loads.
class SettingsLoading extends StatelessWidget {
  const SettingsLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: DialSpace.xl),
    child: Center(child: CircularProgressIndicator.adaptive()),
  );
}

/// [kg] of body weight in the person's unit: "72.5 kg", "160 lb".
String bodyWeightWords(double kg, {required bool pounds}) => pounds
    ? '${weightNumber((kg / kgPerPound).roundToDouble())} lb'
    : '${weightNumber(kg)} kg';

/// Asks for one weight the quick picks do not hold, in the person's unit:
/// the only typing in the loads editor. Returns kilograms to 0.01, or null.
Future<double?> askForWeight(
  BuildContext context, {
  required String title,
  required String label,
  required bool pounds,
  required String? Function(double kg) refuse,
}) => showModalBottomSheet<double>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  // The sheet inside draws its own frame; this clear host has none.
  shape: const RoundedRectangleBorder(),
  builder: (BuildContext context) =>
      _WeightEntry(title: title, label: label, pounds: pounds, refuse: refuse),
);

class _WeightEntry extends StatefulWidget {
  const _WeightEntry({
    required this.title,
    required this.label,
    required this.pounds,
    required this.refuse,
  });

  final String title;
  final String label;
  final bool pounds;
  final String? Function(double kg) refuse;

  @override
  State<_WeightEntry> createState() => _WeightEntryState();
}

class _WeightEntryState extends State<_WeightEntry> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  // Kilograms to 0.01, or null for an empty or unreadable entry.
  double? get _kg {
    final double? shown = double.tryParse(
      _text.text.trim().replaceAll(',', '.'),
    );
    if (shown == null || !shown.isFinite || shown <= 0) return null;
    return kgOf(shown, pounds: widget.pounds);
  }

  @override
  Widget build(BuildContext context) {
    final double? kg = _kg;
    final String? why = kg == null ? null : widget.refuse(kg);
    final bool typed = _text.text.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: TrainSheet(
        title: widget.title,
        children: <Widget>[
          TextField(
            controller: _text,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              LengthLimitingTextInputFormatter(6),
            ],
            textAlign: TextAlign.center,
            style: TrainTypeScale.numeralM.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              labelText: widget.label,
              suffixText: loadUnit(pounds: widget.pounds),
              errorText: typed && kg == null
                  ? 'Enter a weight, like 3.75.'
                  : why,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (kg != null && why == null) Navigator.of(context).pop(kg);
            },
          ),
          const SizedBox(height: DialSpace.l),
          TrainButton(
            label: 'Add',
            large: true,
            onPressed: kg != null && why == null
                ? () => Navigator.of(context).pop(kg)
                : null,
          ),
        ],
      ),
    );
  }
}
