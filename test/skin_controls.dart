// One of each control a skin can dress, for the theme render harnesses.
library;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/train/home/plan_place.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/dial_page.dart' as page;
import 'package:tracker/widgets/pill_toggle.dart';
import 'package:tracker/widgets/settings_card.dart';

// One of each control a skin can dress, Material's and the app's own.
class SkinControls extends StatelessWidget {
  const SkinControls({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SkinGround(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: <Widget>[
              FilledButton(onPressed: () {}, child: const Text('Save entry')),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {},
                child: const Text('Move a session'),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  TextButton(onPressed: () {}, child: const Text('Cancel')),
                  const FilledButton(onPressed: null, child: Text('Waiting')),
                  FilledButton(
                    style: filledIn(
                      context,
                      fill: scheme.error,
                      ink: scheme.onError,
                    ),
                    onPressed: () {},
                    child: const Text('Delete'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TrainButton(label: 'Start session', onPressed: () {}),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TrainButton(
                      label: PlanPlace.moveLabel,
                      kind: TrainButtonKind.outline,
                      onPressed: () {},
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TrainButton(
                      label: 'Skip it',
                      kind: TrainButtonKind.quiet,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  CircleButton(
                    icon: DialGlyph.left,
                    tooltip: 'Back',
                    onPressed: () {},
                  ),
                  CircleButton(
                    icon: DialGlyph.plus,
                    tooltip: 'Add',
                    onPressed: () {},
                    flat: true,
                  ),
                  PillSegments<int>(
                    segments:
                        const <({int value, String label, String spoken})>[
                          (value: 0, label: 'Day', spoken: 'Day'),
                          (value: 1, label: 'Week', spoken: 'Week'),
                          (value: 2, label: 'Month', spoken: 'Month'),
                        ],
                    selected: 1,
                    onChanged: (_) {},
                  ),
                ],
              ),
              const CardSectionLabel('A settings card'),
              DialCard(
                top: 0,
                children: <Widget>[
                  CardRow(
                    label: 'Appearance',
                    value: const Text('Match system'),
                    glyph: DialGlyph.right,
                    onTap: () {},
                  ),
                  CardRow(label: 'Reduce motion', onTap: () {}),
                ],
              ),
              const page.SectionLabel('A page card'),
              const page.DialCard(
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('Three coffees before noon, most days.'),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const TrainCard(child: Text('Intervals · 32 min · Zone 4')),
            ],
          ),
        ),
      ),
    );
  }
}

// Material's inputs and the app's bars: a field, chips, a segmented
// button, a checkbox, progress bars and a Train meter.
class SkinInputs extends StatefulWidget {
  const SkinInputs({super.key});

  @override
  State<SkinInputs> createState() => _SkinInputsState();
}

class _SkinInputsState extends State<SkinInputs> {
  final TextEditingController _field = TextEditingController(
    text: 'Coffee -> tea != worse',
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final List<TrainHue> hues = <TrainHue>[
      train.dusk,
      train.tide,
      train.leaf,
      train.sun,
      train.flare,
    ];
    return Scaffold(
      body: SkinGround(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: <Widget>[
              TextField(
                controller: _field,
                decoration: const InputDecoration(labelText: 'A note'),
              ),
              const SizedBox(height: 16),
              const TextField(
                decoration: InputDecoration(
                  labelText: 'Grams',
                  errorText: 'More than the day allows',
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Morning'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('Evening'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TrainChoiceChips<int>(
                options: const <(int, String)>[(0, 'Plan'), (1, 'Progress')],
                selected: const <int>{0},
                onTap: (_) {},
              ),
              const SizedBox(height: 16),
              SegmentedButton<int>(
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('Kg')),
                  ButtonSegment<int>(value: 1, label: Text('Lb')),
                ],
                selected: const <int>{0},
                onSelectionChanged: (_) {},
              ),
              CheckboxListTile(
                value: true,
                onChanged: (_) {},
                title: const Text('Remind me'),
              ),
              const SizedBox(height: 8),
              const SkinProgress(
                value: 0.6,
                child: LinearProgressIndicator(value: 0.6),
              ),
              const SizedBox(height: 12),
              // A bar in a slot too short for a line (an app bar's foot).
              const SizedBox(
                height: 4,
                child: SkinProgress(
                  value: 0.4,
                  child: LinearProgressIndicator(value: 0.4, minHeight: 4),
                ),
              ),
              const SizedBox(height: 16),
              TrainMeter(value: 0.35, hue: train.sun, divisions: 4),
              const SizedBox(height: 16),
              if (TermAnsi.of(context) case final TermAnsi ansi) ...<Widget>[
                TermBox(
                  title: 'Coach',
                  child: Text(
                    '${termBracket('START')} ${termBar(0.3, 10)}',
                    style: TextStyle(
                      color: ansi.warning,
                      fontFeatures: termLiteral,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TermBox(
                  child: Text(
                    'An untitled box, its words wrapping inside it at any '
                    'width.',
                    style: TextStyle(color: ansi.secondary),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  children: <Widget>[
                    for (final Color c in ansi.colors)
                      Container(width: 20, height: 20, color: c),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text('Zones', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  for (final TrainHue hue in hues)
                    Expanded(
                      child: Container(
                        height: 28,
                        color: hue.fill,
                        alignment: Alignment.center,
                        child: Text(
                          '${hues.indexOf(hue) + 1}',
                          style: TextStyle(color: train.onFill),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (BuildContext context) {
                  final TextTheme t = Theme.of(context).textTheme;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final FontWeight w in <FontWeight>[
                        FontWeight.w400,
                        FontWeight.w500,
                        FontWeight.w700,
                      ]) ...<Widget>[
                        Text(
                          'w${w.value} => != -> <= >= ===',
                          style: t.bodyLarge!.copyWith(fontWeight: w),
                        ),
                        Text(
                          'w${w.value} italic fi fl',
                          style: t.bodyLarge!.copyWith(
                            fontWeight: w,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
