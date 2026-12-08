import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/session_heart.dart';

/// A session's heart rate in one line, for a log row:
/// "31 min: 11 above target, 4 below · avg 142 bpm".
class SessionHeartText extends StatelessWidget {
  const SessionHeartText(this.heart, {super.key});

  final SessionHeart heart;

  @override
  Widget build(BuildContext context) {
    final Color muted = DialColors.of(context).muted;
    final TextStyle style = Theme.of(
      context,
    ).textTheme.bodySmall!.copyWith(color: muted);
    return Semantics(
      label: 'Heart rate: ${heartLine(heart)}',
      excludeSemantics: true,
      child: Row(
        children: <Widget>[
          Icon(Icons.favorite_border, size: 14, color: muted),
          const SizedBox(width: DialSpace.xs),
          Expanded(child: Text(heartLine(heart), style: style)),
        ],
      ),
    );
  }
}

/// The heart rate of [session] before it is logged, from its Health workout;
/// nothing while it loads or when there is none.
class PendingSessionHeart extends ConsumerWidget {
  const PendingSessionHeart(this.session, {super.key});

  final ScheduledSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SessionHeart? heart = ref
        .watch(pendingSessionHeartProvider(session))
        .value;
    if (heart == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.m),
      child: SessionHeartText(heart),
    );
  }
}
