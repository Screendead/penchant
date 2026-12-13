// "Your supermarket": where the shopping list's lines search. Kept in the
// sealed training profile like the other small Train choices.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/supermarket.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a web link outside the app: in the app it belongs to when one is
/// installed (a universal link), else the browser.
final Provider<Future<bool> Function(Uri)> openLinkProvider =
    Provider<Future<bool> Function(Uri)>(
      (Ref ref) =>
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
    );

class SupermarketWords {
  static const String title = 'Your supermarket';
  static const String none = 'None';
  static const String foot =
      'Each line of your shopping list gets a link to search this '
      'supermarket for it, in its app if you have it.';
  static String searchFor(Supermarket shop, String name) =>
      'Search ${shop.label} for $name';
}

/// The row that opens [SupermarketPage], with the choice as its detail.
/// Nothing until the training profile is in.
class SupermarketRow extends ConsumerWidget {
  const SupermarketRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    if (p == null) return const SizedBox.shrink();
    return TrainInboxRow(
      icon: const TrainIcon(TrainGlyph.basket),
      title: SupermarketWords.title,
      detail: p.supermarket?.label ?? SupermarketWords.none,
      onTap: () => pushSettings<void>(context, const SupermarketPage()),
    );
  }
}

class SupermarketPage extends ConsumerWidget {
  const SupermarketPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    void pick(Supermarket? shop) => saveProfileEdit(
      ref,
      ScaffoldMessenger.of(context),
      withSupermarket(shop),
    );
    return TrainRoute(
      title: SupermarketWords.title,
      children: p == null
          ? const <Widget>[SettingsLoading()]
          : <Widget>[
              TrainCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TrainRows(
                  inset: DialSpace.m,
                  children: <Widget>[
                    TrainPickRow(
                      title: SupermarketWords.none,
                      picked: p.supermarket == null,
                      exclusive: true,
                      onTap: () => pick(null),
                    ),
                    for (final Supermarket s in Supermarket.values)
                      TrainPickRow(
                        title: s.label,
                        picked: p.supermarket == s,
                        exclusive: true,
                        onTap: () => pick(s),
                      ),
                  ],
                ),
              ),
              const SettingsFoot(SupermarketWords.foot),
            ],
    );
  }
}
