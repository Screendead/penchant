import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// "Why 95–120 g?", under the Food page's protein aim: opens [GuideWhyPage].
class GuideWhyLink extends StatelessWidget {
  const GuideWhyLink({super.key, required this.guide});

  final NutritionGuide guide;

  static String label(NutritionGuide g) =>
      'Why ${g.proteinAimLowG}–${g.proteinAimHighG} g?';

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => GuideWhyPage(guide: guide),
      ),
    );
    return Semantics(
      button: true,
      label: label(guide),
      hint: 'Opens what it does, what it won’t, and the evidence',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: skinRadius(context, DialRadius.tile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  label(guide),
                  style: DialTypeScale.label.copyWith(color: train.sun.ink),
                ),
              ),
              const SizedBox(width: 2),
              StrokeIcon(DialGlyph.right, size: 16, color: train.sun.ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// The meal guide with its reasons: the protein aim first, as the reason it
/// was opened for, then every other item, each with why it fits the person,
/// what it does and won't do, and how strong the evidence is. The words are
/// the guide's own, as the coach is told them.
class GuideWhyPage extends StatelessWidget {
  const GuideWhyPage({super.key, required this.guide});

  final NutritionGuide guide;

  static const String title = 'Your protein aim';
  static const String rest = 'The rest of your guide';
  static const String answer = 'Answer it';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final GuideItem protein = guide.protein;
    final List<GuideItem> others = guide.items.skip(1).toList();
    return TrainRoute(
      title: title,
      eyebrow: 'Meal guide',
      children: <Widget>[
        TrainCard(
          hue: train.sun,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'PROTEIN A DAY',
                style: TrainTypeScale.eyebrow.copyWith(color: train.sun.ink),
              ),
              const SizedBox(height: DialSpace.xs),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TrainNumeral(
                  '${guide.proteinAimLowG}–${guide.proteinAimHighG}',
                  unit: 'g',
                  color: train.sun.ink,
                  semanticsLabel:
                      '${guide.proteinAimLowG} to ${guide.proteinAimHighG} '
                      'grams of protein a day',
                ),
              ),
              const SizedBox(height: DialSpace.xxs),
              Text(
                'At least ${guide.proteinLowG} g',
                style: DialTypeScale.label.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: DialSpace.m),
              ..._reasons(context, protein, large: true),
            ],
          ),
        ),
        if (others.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel(rest),
          TrainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, GuideItem item)
                    in others.indexed) ...<Widget>[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: DialSpace.m,
                      ),
                      child: Divider(height: 1, color: dial.line),
                    ),
                  Text(
                    item.what,
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  ..._reasons(context, item),
                  if (item.topic == GuideTopic.feedingAsk)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TrainButton(
                        label: answer,
                        kind: TrainButtonKind.quiet,
                        expand: false,
                        flush: true,
                        onPressed: () => Navigator.of(
                          context,
                        ).pushNamed(IntakePage.answersRoute),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
        if (guide.caveat case final String caveat) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          Text(caveat, style: DialTypeScale.bodyS.copyWith(color: dial.muted)),
        ],
      ],
    );
  }

  List<Widget> _reasons(
    BuildContext context,
    GuideItem item, {
    bool large = false,
  }) {
    final DialColors dial = DialColors.of(context);
    final Color ink = Theme.of(context).colorScheme.onSurface;
    final TextStyle text = (large ? DialTypeScale.body : DialTypeScale.bodyS)
        .copyWith(color: large ? ink : dial.muted);
    final TextStyle head = text.copyWith(
      fontWeight: FontWeight.w600,
      color: ink,
    );
    return <Widget>[
      for (final (String name, String? words) in <(String, String?)>[
        ('Why', item.why),
        ('What it does', item.does),
        ('What it won’t do', item.wont),
        ('How sure', item.evidence),
      ])
        if (words != null)
          Padding(
            padding: EdgeInsets.only(top: large ? DialSpace.s : DialSpace.xxs),
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: '$name. ', style: head),
                  TextSpan(text: words),
                ],
              ),
              style: text,
            ),
          ),
    ];
  }
}
