import 'package:flutter_test/flutter_test.dart';

import 'truth_engines.dart';
import 'truth_harness.dart';
import 'truth_person.dart';

// The planted-link harness proved on engines whose verdict is known before it
// runs (docs/design/mood/stage-3.md, section 10): it must fail an engine
// that shows every correlation on its false share (recovery is measured
// against that engine, so it meets recovery by construction) and one that
// shows nothing on recovery, and it must tell stage 2's family, a calibrated
// engine, from both. Sized for CI; the define runs the table the spec quotes:
//   flutter test test/insights/truth/truth_harness_test.dart \
//     --dart-define=TRUTH_PEOPLE=200 --dart-define=TRUTH_DAYS=90,180,365 \
//     --dart-define=TRUTH_LINKS=wide --dart-define=TRUTH_STAGE2_PEOPLE=400

const int _people = int.fromEnvironment('TRUTH_PEOPLE', defaultValue: 30);
const String _days = String.fromEnvironment('TRUTH_DAYS', defaultValue: '180');
const String _links = String.fromEnvironment('TRUTH_LINKS', defaultValue: 'ci');
// Stage 2's own made-up people with no link, drawn as its null test draws
// them: a check that the adapter reads stage 2 as its own test does.
const int _stage2People = int.fromEnvironment('TRUTH_STAGE2_PEOPLE');

void main() {
  late final TruthRun run;
  late final Map<String, List<TruthFigures>> figures;

  setUpAll(() {
    run = runHarness(
      engines: const <TruthEngine>[
        stage2Engine,
        everythingEngine,
        nothingEngine,
      ],
      reference: everythingEngine,
      days: <int>[for (final String d in _days.split(',')) int.parse(d)],
      people: _people,
      links: _links == 'wide' ? TruthLinks.wide : TruthLinks.ci,
      stage2People: _stage2People,
    );
    figures = run.figures;
    // ignore: avoid_print
    print(truthTable(run));
  });

  test('an engine that shows every correlation fails on its false share', () {
    for (final TruthFigures f in figures[everythingEngine.name]!) {
      final List<String> failed = run.failures(f);
      expect(failed, contains(startsWith('false share')));
      expect(failed, contains(startsWith('null: people shown any')));
    }
  });

  test('an engine that shows nothing fails on recovery', () {
    for (final TruthFigures f in figures[nothingEngine.name]!) {
      final List<String> failed = run.failures(f);
      expect(failed, isNotEmpty);
      expect(failed, everyElement(startsWith('recovery')));
    }
  });

  test('stage 2’s family is told from both: it finds the link planted past '
      'its floors, and with no link shows few people anything', () {
    for (final TruthFigures f in figures[stage2Engine.name]!) {
      printOnFailure('${f.days} days: ${run.failures(f)}');
      // The wide set plants nothing past engine.md's sizes.
      if (f.strengths.contains(0.80)) {
        expect(f.recovery(0.80).share, greaterThanOrEqualTo(0.2));
      }
      expect(f.nullAny.share, lessThanOrEqualTo(0.25));
      expect(f.outOfReach, contains(startsWith(TruthNode.sleep)));
    }
  });
}
