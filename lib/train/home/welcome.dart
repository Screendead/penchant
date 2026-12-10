import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/home/session_bits.dart';
import 'package:tracker/train/train_setup.dart' show TrainFirstRun;
import 'package:tracker/train/ui/train_ui.dart';

/// Plan before Train is set up: what it is, and the way into first run.
class TrainWelcome extends StatelessWidget {
  const TrainWelcome({super.key});

  static const String action = 'Set up your training';

  static const List<String> _figures = <String>[
    'squat',
    'walk',
    'row',
    'plank',
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainColumns(
      main: <Widget>[
        TrainCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'START HERE',
                style: TrainTypeScale.eyebrow.copyWith(color: train.accent.ink),
              ),
              const SizedBox(height: 4),
              const TrainTitle('Training that fits you'),
              const SizedBox(height: DialSpace.xs),
              Text(
                'Sessions sized to where you are now, shown step by step, '
                'with a coach that adjusts them as you go.',
                style: DialTypeScale.bodyL.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: DialSpace.l),
              Row(
                children: <Widget>[
                  for (final (int i, String f) in _figures.indexed) ...<Widget>[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: FigureTile(f)),
                  ],
                ],
              ),
              const SizedBox(height: DialSpace.l),
              TrainButton(
                label: action,
                large: true,
                hue: train.accent,
                onPressed: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext context) =>
                          const TrainSetupRoute(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.xs),
              Text(
                'A few details, and your plan starts today.',
                style: trainSmall(context),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
      side: const <Widget>[],
    );
  }
}

/// First-run setup on its own page: the details the plan is built from.
/// Saving them starts the plan and returns to Plan, which has it.
class TrainSetupRoute extends StatelessWidget {
  const TrainSetupRoute({super.key});

  @override
  Widget build(BuildContext context) {
    final NavigatorState navigator = Navigator.of(context);
    return TrainFirstRun(onDone: () => navigator.pop());
  }
}
