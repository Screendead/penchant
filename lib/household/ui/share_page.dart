import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The household switches as [on], agreed to under the current words, and
/// [name] as the name the other member sees (none when blank).
ProfileEdit withHouseholdShares(Set<HouseholdShare> on, {String? name}) =>
    (TrainingProfile p) => p.copyWith(
      householdShares: <HouseholdShare>[
        for (final HouseholdShare s in HouseholdShare.values)
          if (on.contains(s)) s,
      ],
      householdShareSeen: householdShareWords,
      householdName: name == null ? null : () => householdNameOf(name),
    );

/// [typed] as a stored household name: trimmed, or null when blank.
String? householdNameOf(String typed) {
  final String t = typed.trim();
  return t.isEmpty ? null : t;
}

/// "What you share": the three switches, each with what goes and where. At
/// the end of [pairing] it closes with Done; from Settings each switch saves
/// as it changes.
class SharePage extends ConsumerStatefulWidget {
  const SharePage({super.key, this.pairing = false});

  final bool pairing;

  static Key switchKey(HouseholdShare part) => Key('household-share-$part');
  static const Key nameField = Key('household-share-name');
  static const Key doneButton = Key('household-share-done');
  static const Key agreeButton = Key('household-share-agree');

  @override
  ConsumerState<SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<SharePage> {
  Set<HouseholdShare>? _on;
  bool _saving = false;
  final TextEditingController _name = TextEditingController();
  bool _nameRead = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    final Set<HouseholdShare>? on = _on;
    if (on == null) return true;
    return saveProfileEdit(
      ref,
      ScaffoldMessenger.of(context),
      withHouseholdShares(on, name: _name.text),
    );
  }

  void _nameDone() {
    FocusManager.instance.primaryFocus?.unfocus();
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (widget.pairing ||
        profile == null ||
        householdNameOf(_name.text) == profile.householdName) {
      return;
    }
    unawaited(_save());
  }

  void _toggle(HouseholdShare part, bool value) {
    setState(() {
      final Set<HouseholdShare> on = <HouseholdShare>{...?_on};
      value ? on.add(part) : on.remove(part);
      _on = on;
    });
    if (!widget.pairing) unawaited(_save());
  }

  Future<void> _done() async {
    setState(() => _saving = true);
    final bool saved = await _save();
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) popToHousehold(context);
  }

  Future<void> _agree() async {
    setState(() => _saving = true);
    await _save();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    if (profile != null) _on ??= profile.householdShares.toSet();
    if (profile != null && !_nameRead) {
      _nameRead = true;
      _name.text = profile.householdName ?? '';
    }
    final Set<HouseholdShare>? on = _on;
    final ThemeData theme = Theme.of(context);
    return CardPage(
      title: HouseholdCopy.shareTitle,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
          child: Text(
            HouseholdCopy.shareIntro,
            style: theme.textTheme.bodyLarge,
          ),
        ),
        if (profile != null) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
            child: TextField(
              key: SharePage.nameField,
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              inputFormatters: <TextInputFormatter>[
                LengthLimitingTextInputFormatter(householdNameMax),
              ],
              decoration: const InputDecoration(
                labelText: HouseholdCopy.nameLabel,
                hintText: HouseholdCopy.nameHint,
              ),
              onSubmitted: (_) => _nameDone(),
              onTapOutside: (_) => _nameDone(),
            ),
          ),
          const CardFoot(HouseholdCopy.nameFoot),
        ],
        DialCard(
          children: <Widget>[
            for (final HouseholdShare part in HouseholdShare.values)
              MergeSemantics(
                child: CardRow(
                  label: HouseholdCopy.shareSwitch(part),
                  subtitle: HouseholdCopy.shareWords(part),
                  enabled: on != null,
                  onTap: on == null
                      ? null
                      : () => _toggle(part, !on.contains(part)),
                  trailing: Switch.adaptive(
                    key: SharePage.switchKey(part),
                    value: on?.contains(part) ?? false,
                    activeTrackColor: theme.colorScheme.primary,
                    onChanged: on == null ? null : (bool v) => _toggle(part, v),
                  ),
                ),
              ),
          ],
        ),
        CardFoot(
          profile == null
              ? HouseholdCopy.shareNoProfile
              : HouseholdCopy.shareAlways,
        ),
        if (!widget.pairing &&
            profile != null &&
            profile.householdShareSeen < householdShareWords) ...<Widget>[
          const CardFoot(HouseholdCopy.shareAgreeNote),
          FilledButton(
            key: SharePage.agreeButton,
            onPressed: _saving ? null : _agree,
            child: const Text(HouseholdCopy.shareAgree),
          ),
        ],
        if (widget.pairing) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          FilledButton(
            key: SharePage.doneButton,
            onPressed: _saving
                ? null
                : profile == null
                ? () => popToHousehold(context)
                : _done,
            child: const Text(HouseholdCopy.done),
          ),
        ],
      ],
    );
  }
}
