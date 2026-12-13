// What a day of each vitamin and mineral is set against: the table of
// docs/fitness/evidence.md §6.4, figure for figure. UK reference nutrient
// intakes and advice (PHE 2016) where there is one, else the EU's label values (EU
// 2011). Pure.

import 'package:tracker/train/food/nutrients.dart';

enum ReferenceSource {
  uk('UK dietary recommendation'),
  eu('EU nutrient reference value'),
  dairyFree('NHS dietitians, breastfeeding without dairy');

  const ReferenceSource(this.words);
  final String words;
}

class ReferenceIntake {
  const ReferenceIntake(this.amount, this.source, {this.limit = false});

  /// A day, in the nutrient's own unit.
  final double amount;
  final ReferenceSource source;

  /// The most to have, not an amount to reach (salt).
  final bool limit;
}

enum ReferenceSex { male, female }

typedef _Row = ({double male, double female});

_Row _all(double v) => (male: v, female: v);

// From this age on, until the next.
typedef _Ages = Map<int, _Row>;

final Map<Nutrient, _Ages> _uk = <Nutrient, _Ages>{
  Nutrient.fibreG: <int, _Row>{0: _all(30)},
  Nutrient.vitAUg: <int, _Row>{0: (male: 700, female: 600)},
  Nutrient.vitCMg: <int, _Row>{0: _all(40)},
  Nutrient.vitDUg: <int, _Row>{0: _all(10)},
  Nutrient.b1Mg: <int, _Row>{
    0: (male: 1.0, female: 0.8),
    65: (male: 0.9, female: 0.8),
    75: (male: 0.9, female: 0.7),
  },
  Nutrient.b2Mg: <int, _Row>{0: (male: 1.3, female: 1.1)},
  Nutrient.b3Mg: <int, _Row>{
    0: (male: 16.5, female: 13.2),
    65: (male: 15.5, female: 12.6),
    75: (male: 15.1, female: 12.1),
  },
  Nutrient.b6Mg: <int, _Row>{
    0: (male: 1.5, female: 1.2),
    19: (male: 1.4, female: 1.2),
  },
  Nutrient.folateUg: <int, _Row>{0: _all(200)},
  Nutrient.b12Ug: <int, _Row>{0: _all(1.5)},
  Nutrient.calciumMg: <int, _Row>{0: (male: 1000, female: 800), 19: _all(700)},
  Nutrient.ironMg: <int, _Row>{
    0: (male: 11.3, female: 14.8),
    19: (male: 8.7, female: 14.8),
    51: _all(8.7),
  },
  Nutrient.magnesiumMg: <int, _Row>{0: _all(300), 19: (male: 300, female: 270)},
  Nutrient.phosphorusMg: <int, _Row>{
    0: (male: 775, female: 625),
    19: _all(550),
  },
  Nutrient.potassiumMg: <int, _Row>{0: _all(3500)},
  Nutrient.zincMg: <int, _Row>{0: (male: 9.5, female: 7.0)},
  Nutrient.copperMg: <int, _Row>{0: _all(1.0), 19: _all(1.2)},
  Nutrient.seleniumUg: <int, _Row>{
    0: (male: 70, female: 60),
    19: (male: 75, female: 60),
  },
  Nutrient.iodineUg: <int, _Row>{0: _all(140)},
  Nutrient.chlorideMg: <int, _Row>{0: _all(2500)},
};

const Map<Nutrient, double> _eu = <Nutrient, double>{
  Nutrient.vitEMg: 12,
  Nutrient.vitKUg: 75,
  Nutrient.b5Mg: 6,
  Nutrient.b7Ug: 50,
  Nutrient.manganeseMg: 2,
};

/// A day's reference for [n] at [age], or null where the sources give none
/// (choline, the macronutrients). Without a [sex], the higher of the two.
///
/// A breastfeeding parent who cut out dairy for their baby ([dairyFree])
/// aims for 1,250 mg of calcium and 200 µg of iodine (UH Sussex, CUH;
/// evidence.md 6.8).
ReferenceIntake? referenceIntake(
  Nutrient n, {
  required int age,
  ReferenceSex? sex,
  bool dairyFree = false,
}) {
  if (dairyFree && n == Nutrient.calciumMg) {
    return const ReferenceIntake(1250, ReferenceSource.dairyFree);
  }
  if (dairyFree && n == Nutrient.iodineUg) {
    return const ReferenceIntake(200, ReferenceSource.dairyFree);
  }
  if (n == Nutrient.saltG) {
    return const ReferenceIntake(6, ReferenceSource.uk, limit: true);
  }
  if (_eu[n] case final double v) return ReferenceIntake(v, ReferenceSource.eu);
  final _Ages? ages = _uk[n];
  if (ages == null) return null;
  final _Row row = ages.entries
      .lastWhere(
        (MapEntry<int, _Row> e) => e.key <= age,
        orElse: () => ages.entries.first,
      )
      .value;
  return ReferenceIntake(switch (sex) {
    ReferenceSex.male => row.male,
    ReferenceSex.female => row.female,
    null => row.male > row.female ? row.male : row.female,
  }, ReferenceSource.uk);
}
