import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/dial_layout.dart' show minuteOfDay;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_petals.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_history_page.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/widgets/day_dial.dart' show RimMark;

/// [day]'s mood logs while Mood is on; nothing, and no query, while it is
/// off.
List<Mood> moodsShownOn(WidgetRef ref, DateTime day) =>
    ref.watch(moodPreviewProvider)
    ? ref.watch(dayMoodsProvider(day)).value ?? const <Mood>[]
    : const <Mood>[];

/// Whether [mood] sits at a minute of [day]: a log about now, made that day.
/// A log about the day overall has no minute, and one made after midnight
/// about the day before would sit at the wrong end of it; those show in the
/// line under the dial instead.
bool moodTimedOn(Mood mood, DateTime day) =>
    mood.log?.span == MoodSpan.now && dayKey(mood.at) == dayKey(day);

/// The day's timed logs as petals on the dial's rim; a tap opens the log.
List<RimMark> moodRimMarks(
  List<Mood> moods,
  DateTime day, {
  required MoodColors colors,
  required bool alwaysUse24HourFormat,
  required void Function(Mood mood) onTap,
}) => <RimMark>[
  for (final Mood m in moods)
    if (m.log case final MoodLog log when moodTimedOn(m, day))
      RimMark.mood(
        id: 'mood-${m.id}',
        minute: minuteOfDay(m.at),
        petals: <RimPetal>[
          if (log.cantSay || log.feelings.isEmpty)
            (fill: null, strength: null)
          else
            for (final MoodFeeling f in log.feelings)
              (fill: colors.family(f.family).fill, strength: f.strength),
        ],
        label:
            'Felt ${describeMoodLog(log).toLowerCase()} at '
            '${formatTime(m.at, alwaysUse24HourFormat: alwaysUse24HourFormat)}',
        onTap: () => onTap(m),
      ),
];

/// Under the dial while Mood is on: the day's feelings, each at its time
/// ("09:10 Anxious, quite"), and how the day went overall; it opens the mood
/// history. With nothing logged it is the way in.
class MoodDayLine extends ConsumerWidget {
  const MoodDayLine({super.key, required this.day});

  final DateTime day;

  static const String empty = 'How you’ve felt';
  static const String overall = 'Overall';
  static const int shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(moodPreviewProvider)) return const SizedBox.shrink();
    final List<Mood> moods = moodsShownOn(ref, day);
    final DialColors colors = DialColors.of(context);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final TextStyle words = DialTypeScale.bodyS.copyWith(
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: 13.5,
    );
    final TextStyle time = DialType.of(
      context,
    ).monoM.copyWith(fontSize: 13.5, color: colors.muted, height: 1.2);
    // Oldest first, as the dial reads round.
    final List<Mood> logs = <Mood>[
      for (final Mood m in moods.reversed)
        if (m.log != null) m,
    ];
    final List<Mood> recent = logs.length > shown
        ? logs.sublist(logs.length - shown)
        : logs;

    // One run of text, so at large sizes it wraps as words do.
    List<InlineSpan> item(Mood m) {
      final MoodLog log = m.log!;
      final List<MoodFeelingDisplay> f = moodLogDisplay(context, log);
      return <InlineSpan>[
        TextSpan(
          text: log.span == MoodSpan.today
              ? overall
              : formatTime(m.at, alwaysUse24HourFormat: h24),
          style: time,
        ),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: MoodPetalMark(
              fill: f.isEmpty ? null : f.first.hue.fill,
              // A widget span is scaled with the text already.
              size: (words.fontSize ?? 13.5) * 0.8,
            ),
          ),
        ),
        TextSpan(
          text: f.isEmpty
              ? moodCantSayLabel
              : f.map((MoodFeelingDisplay x) => x.label).join(', '),
        ),
      ];
    }

    final bool large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final List<InlineSpan> spans = <InlineSpan>[
      if (recent.isEmpty)
        TextSpan(
          text: empty,
          style: TextStyle(color: colors.muted),
        ),
      for (final (int i, Mood m) in recent.indexed) ...<InlineSpan>[
        if (i > 0) const TextSpan(text: '   '),
        ...item(m),
      ],
      if (logs.length > recent.length)
        TextSpan(
          text: '   +${formatCount(logs.length - recent.length)}',
          style: TextStyle(color: colors.muted),
        ),
    ];
    final Widget text = Text.rich(
      TextSpan(style: words, children: spans),
      textAlign: TextAlign.center,
      softWrap: large,
    );
    final Widget line = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (large) Flexible(child: text) else text,
        const SizedBox(width: 4),
        StrokeIcon(DialGlyph.right, size: 14, color: colors.muted),
      ],
    );
    void open() => MoodHistoryPage.open(context, day: day);

    return Semantics(
      button: true,
      label: logs.isEmpty
          ? empty
          : <String>[
              MoodHistoryPage.title,
              for (final Mood m in logs)
                m.log!.span == MoodSpan.today
                    ? '$overall ${describeMoodLog(m.log!)}'
                    : '${formatTime(m.at, alwaysUse24HourFormat: h24)} '
                          '${describeMoodLog(m.log!)}',
            ].join(', '),
      hint: 'Opens your mood history',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: skinRadius(context, DialRadius.tile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: large
                  ? line
                  : FittedBox(fit: BoxFit.scaleDown, child: line),
            ),
          ),
        ),
      ),
    );
  }
}
