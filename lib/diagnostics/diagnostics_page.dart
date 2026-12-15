import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/export.dart';
import 'package:tracker/account/export_action.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/diagnostics/console/console_card.dart';
import 'package:tracker/diagnostics/console/console_text.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_keeper.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/diag_share.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/train/ui/train_chips.dart';
import 'package:tracker/widgets/dial_segments.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Settings › About › Diagnostics: a debug bundle to send, the console and
/// the event log (docs/architecture/diagnostics.md).
class DiagnosticsPage extends ConsumerStatefulWidget {
  const DiagnosticsPage({super.key});

  static const String title = 'Diagnostics';
  static const String rowSubtitle =
      'What to send when something doesn’t work as it should';
  static const String bundleSection = 'Debug bundle';
  static const String sendLabel = 'Send a debug bundle';
  static const String stateOnly = 'State only';
  static const String full = 'Full';
  static const String stateSubtitle =
      'Settings, counts and dates, sync and key status, the event log, and '
      'how Insights reached its findings';
  static const String fullSubtitle =
      'Everything in State only, and your journal, notes, food and training, '
      'opened';
  static const String fullFoot =
      'Full is everything you wrote, unencrypted: entries, notes, meals, '
      'training, weigh-ins and Health values, and the calendar times and '
      'places Insights compares. Send it only to your own Mac. It leaves '
      'this device only through the share sheet, and the copy made for it is '
      'removed once it is sent.';
  static const String bundleFoot =
      'State only holds nothing you wrote: no entries, notes, meals or Health '
      'readings. It does hold Insights’ working, each comparison’s '
      'figures with habits numbered rather than named. The bundle leaves this '
      'device only through the share sheet, to wherever you send it.';
  static const String failed = 'Couldn’t make the bundle. Try again.';
  static const String bundleSubject = 'Penchant debug bundle';
  static const String consoleSection = 'Console';
  static const String consoleFoot =
      'Runs a read-only probe on this device and shows what it finds, your '
      'own words and values included: type help for the probes. A result '
      'leaves this device only if you copy or share it.';
  static const String logSection = 'Event log';
  static const String allAreas = 'All';
  static const String logEmpty = 'Nothing recorded yet';
  static String logFoot(int shown, int all) =>
      '${shown < all ? 'The newest $shown of $all events. ' : ''}'
      'The last two weeks, at most 2,000 events: what happened and the ids it '
      'touched, never what you wrote. Kept sealed on this device, sent only '
      'in a bundle, and wiped when you sign out.';

  /// The most rows the viewer lays out; the bundle carries every event.
  static const int shownEvents = 200;

  @override
  ConsumerState<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

String _two(int n) => n.toString().padLeft(2, '0');

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// An event's time as the viewer shows it: the clock alone today.
String diagEventTime(DateTime at, DateTime now) {
  final DateTime l = at.toLocal();
  final String clock = '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
  final DateTime n = now.toLocal();
  return l.year == n.year && l.month == n.month && l.day == n.day
      ? clock
      : '${l.day} ${_months[l.month - 1]} $clock';
}

class _DiagnosticsPageState extends ConsumerState<DiagnosticsPage> {
  final GlobalKey _sendRow = GlobalKey();
  DiagScope _scope = DiagScope.state;
  bool _sending = false;
  DiagArea? _area;
  StreamSubscription<void>? _changes;

  @override
  void initState() {
    super.initState();
    // A bundle left by a share the app did not see finish.
    unawaited(ref.read(diagBundleFilesProvider).sweep());
    _changes = ref.read(diagLogProvider).changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final Rect? origin = exportOrigin(_sendRow);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    final DiagBundleFiles files = ref.read(diagBundleFilesProvider);
    final ExportShare share = ref.read(exportShareProvider);
    setState(() => _sending = true);
    try {
      await ref.read(diagLogProvider).flush();
      final DiagBundle bundle = await collectDiagBundle(container, _scope);
      final String name = diagBundleFileName(
        build: bundle.build,
        at: bundle.createdAt,
        scope: bundle.scope,
      );
      final String path = await files.stage(name, bundle.encode());
      try {
        await share.share(
          <ExportFile>[
            ExportFile(name: name, mimeType: 'application/json', path: path),
          ],
          origin: origin,
          subject: DiagnosticsPage.bundleSubject,
        );
      } finally {
        files.shared();
      }
    } catch (e, stack) {
      reportError(e, stack, context: 'while sending a debug bundle');
      messenger.showSnackBar(
        const SnackBar(content: Text(DiagnosticsPage.failed)),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DiagLog log = ref.watch(diagLogProvider);
    final bool offersFull = ref
        .watch(diagSectionsProvider)
        .any((DiagSection s) => s.scope == DiagScope.full);
    final List<DiagEvent> all = <DiagEvent>[
      for (final DiagEvent e in log.events)
        if (_area == null || e.code.area == _area) e,
    ];
    final List<DiagEvent> shown = all
        .take(DiagnosticsPage.shownEvents)
        .toList();
    final DateTime now = clock.now();
    final TextStyle mono = TextStyle(
      fontFamily: DialFonts.mono,
      fontFeatures: DialFonts.tabular,
    );
    return CardPage(
      title: DiagnosticsPage.title,
      children: <Widget>[
        const CardSectionLabel(DiagnosticsPage.bundleSection),
        if (offersFull) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          DialSegments<DiagScope>(
            choices: DiagScope.values,
            selected: _scope,
            label: (DiagScope s) => switch (s) {
              DiagScope.state => DiagnosticsPage.stateOnly,
              DiagScope.full => DiagnosticsPage.full,
            },
            onChanged: (DiagScope s) => setState(() => _scope = s),
          ),
        ],
        DialCard(
          top: offersFull ? DialSpace.m : 0,
          children: <Widget>[
            CardRow(
              key: _sendRow,
              label: DiagnosticsPage.sendLabel,
              subtitle: _scope == DiagScope.full
                  ? DiagnosticsPage.fullSubtitle
                  : DiagnosticsPage.stateSubtitle,
              enabled: !_sending,
              glyph: _sending ? null : DialGlyph.share,
              trailing: _sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _send,
            ),
          ],
        ),
        CardFoot(
          _scope == DiagScope.full
              ? DiagnosticsPage.fullFoot
              : DiagnosticsPage.bundleFoot,
        ),
        const CardSectionLabel(DiagnosticsPage.consoleSection),
        const ConsoleCard(),
        const CardFoot(DiagnosticsPage.consoleFoot),
        const CardSectionLabel(DiagnosticsPage.logSection),
        const SizedBox(height: DialSpace.s),
        TrainChoiceChips<DiagArea?>(
          options: <(DiagArea?, String)>[
            (null, DiagnosticsPage.allAreas),
            for (final DiagArea a in DiagArea.values) (a, a.name),
          ],
          selected: <DiagArea?>{_area},
          dense: true,
          scroll: true,
          onTap: (DiagArea? a) => setState(() => _area = a),
        ),
        DialCard(
          top: DialSpace.m,
          children: <Widget>[
            if (shown.isEmpty) const CardRow(label: DiagnosticsPage.logEmpty),
            for (final DiagEvent e in shown)
              CardRow(
                label: e.code.wire,
                subtitle: e.fields.isEmpty ? null : diagEventFields(e),
                value: Text(diagEventTime(e.at, now), style: mono),
              ),
          ],
        ),
        CardFoot(DiagnosticsPage.logFoot(shown.length, all.length)),
      ],
    );
  }
}
