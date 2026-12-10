// Option B's Today: the dial, the day's line of figures, the tallies, and
// one card for the session and the coach's line.

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/trends/trends_sheet.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/tally_row.dart';

import 'day.dart';
import 'parts.dart';

class TodayB extends StatelessWidget {
  const TodayB({super.key});

  @override
  Widget build(BuildContext context) {
    if (trainIsWide(context)) return const _Wide();
    return OneFrame(
      child: Column(
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 5, 18, 0),
            child: OneHeader(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
              children: <Widget>[
                const Center(child: OneDial(side: 308)),
                const DayLine(),
                const SizedBox(height: 2),
                TallyGrid(children: tallies(afternoon)),
                const SizedBox(height: 8),
                const SessionAndCoach(),
                const SizedBox(height: 14),
                const TrendsFoot(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// The Mac: the rail, Today, and Trends open beside it as it is now.
class _Wide extends StatelessWidget {
  const _Wide();

  @override
  Widget build(BuildContext context) => OneFrame(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: 456,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
            child: Column(
              children: <Widget>[
                oneDayPicker(),
                const SizedBox(height: 6),
                OneDial(
                  side: min(368, MediaQuery.sizeOf(context).height * 0.46),
                ),
                const SizedBox(height: 4),
                const DayLine(),
                const SizedBox(height: 6),
                TallyGrid(children: tallies(afternoon)),
                const SizedBox(height: 8),
                const SessionAndCoach(),
              ],
            ),
          ),
        ),
        Expanded(
          child: TrendsSheet.pane(
            habits: habits,
            marks: marks,
            onOpenDay: (_) {},
          ),
        ),
      ],
    ),
  );
}

/// Trends' strip, at the foot of the page now that the bar has the bottom
/// edge. It opens the same sheet.
class TrendsFoot extends StatelessWidget {
  const TrendsFoot({super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(DialRadius.sheet),
    child: Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 0.5,
      child: SizedBox(
        height: 2 * _height,
        child: TrendsSheet(
          controller: DraggableScrollableController(),
          minSize: 0.5,
          habits: habits,
          marks: marks,
        ),
      ),
    ),
  );

  static const double _height = 128;
}
