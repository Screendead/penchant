// Finds a shop's total in the lines Apple's Vision read from a photo of the
// receipt (lib/label/label_source.dart reads it, on the device). It never
// guesses: a total is proposed only when every line that names one agrees,
// and otherwise the figures are offered for the person to pick. Vision often
// reads a receipt's columns apart, so "TOTAL" and its figure may be on
// neighbouring lines.

import 'package:flutter/foundation.dart';
import 'package:tracker/train/food/spend/food_spend.dart';

@immutable
class ReceiptReading {
  const ReceiptReading(this.choices, {this.proposed});

  static const ReceiptReading none = ReceiptReading(<double>[]);

  /// Every total the receipt could mean, in the order read.
  final List<double> choices;

  /// Filled in only when the receipt states exactly one.
  final double? proposed;

  bool get found => choices.isNotEmpty;
}

final RegExp _totalWord = RegExp(
  r'\b(grand\s+total|total(\s+due|\s+to\s+pay)?|balance(\s+due|\s+to\s+pay)?|amount\s+(due|paid)|to\s+pay)\b',
  caseSensitive: false,
);

// Lines that name a total of something else.
final RegExp _notTheTotal = RegExp(
  r'\b(sub\s*-?\s*total|savings?|discounts?|promo|vat|tax|points|change|cashback|tips?)\b',
  caseSensitive: false,
);

// 12.34 or 12,34, after an optional currency sign; at most five whole digits.
final RegExp _money = RegExp(
  r'(?<![\d.,])[£$€]?\s?(\d{1,5})[.,](\d{2})(?![\d])',
);

List<double> _amounts(String line) => <double>[
  for (final RegExpMatch m in _money.allMatches(line))
    ?boundedTotal(double.parse('${m[1]}.${m[2]}')),
];

ReceiptReading readReceipt(List<String> lines) {
  final List<double> found = <double>[];
  for (int i = 0; i < lines.length; i++) {
    final String line = lines[i];
    if (!_totalWord.hasMatch(line) || _notTheTotal.hasMatch(line)) continue;
    final List<double> here = _amounts(line);
    final List<double> next = here.isEmpty && i + 1 < lines.length
        ? _amounts(lines[i + 1])
        : const <double>[];
    final double? total = here.lastOrNull ?? next.firstOrNull;
    if (total != null && !found.contains(total)) found.add(total);
  }
  return ReceiptReading(
    found,
    proposed: found.length == 1 ? found.single : null,
  );
}
