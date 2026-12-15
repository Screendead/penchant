import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/export_action.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/diagnostics/console/console_probes.dart';
import 'package:tracker/diagnostics/console/console_snapshot.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Gathers what a probe reads; tests override it with a fixed snapshot.
final consoleSnapshotProvider =
    Provider<Future<ConsoleSnapshot> Function(ProviderContainer)>(
      (ref) => gatherConsoleSnapshot,
    );

/// The Diagnostics console: a probe in, its result out, with Copy and Share.
/// The result lives in this widget's memory only.
class ConsoleCard extends ConsumerStatefulWidget {
  const ConsoleCard({super.key});

  static const Key fieldKey = ValueKey<String>('diagnostics-console-field');
  static const String hint = 'help';
  static const String run = 'Run';
  static const String copy = 'Copy result';
  static const String share = 'Share result';
  static const String copied = 'Result copied';
  static const String shareSubject = 'Penchant console result';
  static String cut(int shown, int all) =>
      'The first $shown of $all characters; Copy and Share carry them all.';

  /// The most characters the card lays out; Copy and Share carry the rest.
  static const int shownChars = 20000;

  @override
  ConsumerState<ConsoleCard> createState() => _ConsoleCardState();
}

// Kept alive: the page's list would otherwise drop the probe and its result
// once scrolled past.
class _ConsoleCardState extends ConsumerState<ConsoleCard>
    with AutomaticKeepAliveClientMixin<ConsoleCard> {
  @override
  bool get wantKeepAlive => true;

  final TextEditingController _probe = TextEditingController();
  final GlobalKey _shareRow = GlobalKey();
  bool _running = false;
  String? _result;

  @override
  void dispose() {
    _probe.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_running) return;
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    final Future<ConsoleSnapshot> Function(ProviderContainer) gather = ref.read(
      consoleSnapshotProvider,
    );
    final String probe = _probe.text.trim().isEmpty
        ? ConsoleCard.hint
        : _probe.text;
    setState(() => _running = true);
    String result;
    try {
      result = await runConsoleProbe(probe, await gather(container));
    } catch (e) {
      // Never the message, nor the probe: either could quote the data.
      result = 'The probe could not read this device (${e.runtimeType}).';
    }
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = result;
    });
  }

  Future<void> _copy() async {
    final String? result = _result;
    if (result == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: result));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(ConsoleCard.copied)));
  }

  Future<void> _share() async {
    final String? result = _result;
    if (result == null) return;
    // As text, never a file: a file would sit unsealed in the share folder.
    await ref
        .read(exportShareProvider)
        .shareText(
          result,
          origin: exportOrigin(_shareRow),
          subject: ConsoleCard.shareSubject,
        );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final DialColors colors = DialColors.of(context);
    final TextStyle mono = DialTypeScale.bodyS.copyWith(
      fontFamily: DialFonts.mono,
      fontFeatures: DialFonts.tabular,
    );
    final String? result = _result;
    final bool cut = result != null && result.length > ConsoleCard.shownChars;
    final OutlineInputBorder border = OutlineInputBorder(
      borderRadius: skinRadius(context, DialRadius.tile),
      borderSide: BorderSide(color: colors.line),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: DialSpace.s),
          child: TextField(
            key: ConsoleCard.fieldKey,
            controller: _probe,
            minLines: 1,
            maxLines: 6,
            style: mono,
            autocorrect: false,
            enableSuggestions: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            textCapitalization: TextCapitalization.none,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: ConsoleCard.hint,
              filled: true,
              fillColor: colors.surface2,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: border,
              enabledBorder: border,
            ),
          ),
        ),
        DialCard(
          top: DialSpace.m,
          children: <Widget>[
            CardRow(
              label: ConsoleCard.run,
              enabled: !_running,
              glyph: _running ? null : DialGlyph.right,
              trailing: _running
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _run,
            ),
            if (result != null) ...<Widget>[
              CardRow(label: ConsoleCard.copy, onTap: _copy),
              CardRow(
                key: _shareRow,
                label: ConsoleCard.share,
                glyph: DialGlyph.share,
                onTap: _share,
              ),
            ],
          ],
        ),
        if (result != null)
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.m),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface2,
                borderRadius: skinRadius(context, DialRadius.tile),
                border: Border.all(color: colors.line),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  cut ? result.substring(0, ConsoleCard.shownChars) : result,
                  style: mono,
                ),
              ),
            ),
          ),
        if (cut)
          CardFoot(ConsoleCard.cut(ConsoleCard.shownChars, result.length)),
      ],
    );
  }
}
