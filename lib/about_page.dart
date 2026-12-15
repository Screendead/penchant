import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/diagnostics/diagnostics_page.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Settings › About: the version, the licences and Diagnostics.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  static const String title = 'About';
  static const String versionLabel = 'Version';
  static const String licencesLabel = 'Licences';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? version = ref
        .watch(packageInfoProvider)
        .whenOrNull(
          data: (PackageInfo info) => '${info.version} (${info.buildNumber})',
        );
    return CardPage(
      title: title,
      children: <Widget>[
        DialCard(
          children: <Widget>[
            CardRow(
              label: versionLabel,
              value: version == null
                  ? null
                  : Text(
                      version,
                      style: TextStyle(
                        fontFamily: DialFonts.mono,
                        fontFeatures: DialFonts.tabular,
                      ),
                    ),
            ),
            CardRow(
              label: licencesLabel,
              glyph: DialGlyph.right,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Penchant',
                applicationVersion: version == null ? null : 'Version $version',
              ),
            ),
            CardRow(
              label: DiagnosticsPage.title,
              subtitle: DiagnosticsPage.rowSubtitle,
              glyph: DialGlyph.right,
              onTap: () => pushSettings<void>(context, const DiagnosticsPage()),
            ),
          ],
        ),
      ],
    );
  }
}
