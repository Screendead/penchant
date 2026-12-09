import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/loads_draft.dart';
import 'package:tracker/train/settings/loads_editor_page.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/train_setup.dart'
    show TrainSetupWords, cardioWord, equipmentWord;
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Where the person trains, what they have (with the loads editor for what
/// takes loads) and what their cardio runs as. Each tap saves.
class TrainKitPage extends ConsumerWidget {
  const TrainKitPage({super.key});

  static const String title = 'Kit and loads';
  static const String eyebrow = 'Train settings';
  static const String whereLabel = 'Where you train';
  static const String home = 'Home';
  static const String gym = 'A gym';
  static const String gymFoot =
      'With a gym, your coach can plan barbell, cable and machine work as '
      'well as everything that needs no gym.';
  static const String homeFoot =
      'Sessions use what you have here, or nothing at all.';
  static const String haveLabel = 'What you have';
  static const String edit = 'Edit';
  static const String setLoads = 'Set loads';
  static const String notHere = 'Not in your kit: tap to add';
  static const String noticeTitle = 'Your plan uses what is here';
  static const String noticeBody =
      'Sessions ahead are chosen from this kit, and the loads you set are the '
      'only ones the session player and your coach offer.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    void save(ProfileEdit edit) => saveProfileEdit(ref, messenger, edit);
    if (p == null) {
      return const TrainRoute(
        eyebrow: eyebrow,
        title: title,
        children: <Widget>[SettingsLoading()],
      );
    }
    final TrainColors train = TrainColors.of(context);
    final bool withGym = p.equipment.contains(Equipment.gym);
    return TrainRoute(
      eyebrow: eyebrow,
      title: title,
      children: <Widget>[
        const TrainSectionLabel(whereLabel),
        TrainChoiceChips<bool>(
          options: const <(bool, String)>[(false, home), (true, gym)],
          selected: <bool>{withGym},
          even: true,
          hue: train.accent,
          onTap: (bool on) => save(withKit(Equipment.gym, on)),
        ),
        SettingsFoot(withGym ? gymFoot : homeFoot),
        settingsGap,
        const TrainSectionLabel(haveLabel),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            children: <Widget>[
              for (final Equipment e in Equipment.values)
                if (e != Equipment.gym)
                  if (takesLoads(e) && p.equipment.contains(e))
                    TrainInboxRow(
                      icon: const TrainIcon(TrainGlyph.dumbbell),
                      hue: train.accent,
                      title: kitWord(e),
                      detail: kitLoadsDetail(p, e),
                      action: rackOf(p.kit, e) == null ? setLoads : edit,
                      onTap: () => LoadsEditorPage.open(context, e),
                    )
                  else
                    TrainPickRow(
                      icon: takesLoads(e)
                          ? const TrainIcon(TrainGlyph.dumbbell)
                          : StrokeIcon(
                              p.equipment.contains(e)
                                  ? DialGlyph.check
                                  : DialGlyph.plus,
                            ),
                      title: takesLoads(e) ? kitWord(e) : equipmentWord(e),
                      detail: p.equipment.contains(e) ? null : notHere,
                      picked: p.equipment.contains(e),
                      onTap: () => save(withKit(e, !p.equipment.contains(e))),
                    ),
            ],
          ),
        ),
        const SettingsFoot(TrainSetupWords.kitFoot),
        settingsGap,
        const TrainSectionLabel(TrainSetupWords.cardioLabel),
        TrainChoiceChips<CardioActivity>(
          options: <(CardioActivity, String)>[
            for (final CardioActivity c in CardioActivity.values)
              (c, cardioWord(c)),
          ],
          selected: <CardioActivity>{p.cardio},
          hue: train.accent,
          onTap: (CardioActivity c) => save(withCardio(c)),
        ),
        const SettingsFoot(TrainSetupWords.cardioFoot),
        const SizedBox(height: DialSpace.l),
        const TrainNotice(
          icon: TrainIcon(TrainGlyph.coach),
          title: noticeTitle,
          body: noticeBody,
        ),
      ],
    );
  }
}
