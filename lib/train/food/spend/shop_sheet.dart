// The one editor of a food shop: logging one, typed or read from a photo of
// the receipt, and changing or deleting one.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/label/label_source.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/food/spend/receipt_reading.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

class ShopWords {
  static const String title = 'Log a shop';
  static const String changeTitle = 'Change shop';
  static const String totalLabel = 'Total paid';
  static const String totalError = 'Enter a total from 0.01 to 10,000.';
  static const String takeReceipt = 'Take a photo';
  static const String chooseReceipt = 'Choose a photo';
  static const String reading = 'Reading the receipt…';
  static const String receiptPrivacy =
      'Or take or choose a photo of the receipt, and Penchant fills in its '
      'total for you to check. Read on this phone; the photo is not kept and '
      'is sent nowhere.';
  static String fromReceipt(String money) =>
      'From the receipt: $money. Check it against the receipt.';
  static const String pickTotal =
      'The receipt shows more than one total. Tap the one you paid.';
  static const String noTotal =
      'No total was found on that receipt. Try closer, with it flat and well '
      'lit, or type it in.';
  static const String noCamera =
      'This device has no camera. Choose a photo instead.';
  static const String readFailed =
      'Penchant couldn’t read that photo. Try another.';
  static const String shopLabel = 'Shop';
  static const String noteLabel = 'Note';
  static const String when = 'When';
  static const String save = 'Save';
  static const String delete = 'Delete shop';
  static const String saved = 'Shop logged';
  static const String changed = 'Shop changed';
  static const String deleted = 'Shop deleted';
  static const String noKey =
      'Your journal key hasn’t loaded on this device yet, so nothing can be '
      'saved. Try again in a moment.';
  static const String privacy =
      'Kept in your journal, encrypted. Your coach sees only the weekly '
      'totals.';
}

/// Opens the editor: a new shop, or [editing] to change or delete.
Future<void> showShopSheet(BuildContext context, {LoggedFoodSpend? editing}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ShopSheet(editing: editing),
    );

class ShopSheet extends ConsumerStatefulWidget {
  const ShopSheet({super.key, this.editing});

  final LoggedFoodSpend? editing;

  @override
  ConsumerState<ShopSheet> createState() => _ShopSheetState();
}

class _ShopSheetState extends ConsumerState<ShopSheet> {
  late final FoodSpend? _was = widget.editing?.entry;
  late final String _currency =
      _was?.currency ??
      spendCurrency(
        ref.read(foodSpendProvider).value ?? const <LoggedFoodSpend>[],
        deviceCurrency(),
      );
  late DateTime _at = _was?.at ?? clock.now();
  late final TextEditingController _total = TextEditingController(
    text: _was == null ? '' : formatAmount(_was.total),
  );
  late final TextEditingController _shop = TextEditingController(
    text: _was?.shop ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: _was?.note ?? '',
  );
  late SpendVia _via = _was?.via ?? SpendVia.typed;
  bool _reading = false;
  ReceiptReading? _receipt;
  String? _receiptError;
  bool _busy = false;

  @override
  void dispose() {
    _total.dispose();
    _shop.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _value => boundedTotal(parseAmount(_total.text));

  String _money(double v) => formatMoney(v, _currency);

  void _fill(double v) {
    _total.text = formatAmount(v);
    _via = SpendVia.receipt;
  }

  Future<void> _scan(LabelSource source, LabelPhoto from) async {
    setState(() {
      _reading = true;
      _receiptError = null;
    });
    final LabelScan scan = await source.scan(from);
    if (!mounted) return;
    setState(() {
      _reading = false;
      switch (scan.status) {
        case LabelScanStatus.read:
          final ReceiptReading r = readReceipt(scan.lines);
          _receipt = r;
          if (r.proposed case final double v) _fill(v);
        case LabelScanStatus.cancelled:
          break;
        case LabelScanStatus.noCamera:
          _receiptError = ShopWords.noCamera;
        case LabelScanStatus.failed:
          _receiptError = ShopWords.readFailed;
      }
    });
  }

  Future<void> _pickWhen() async {
    final DateTime now = clock.now();
    final DateTime? day = await showDatePicker(
      context: context,
      initialDate: _at.isAfter(now) ? now : _at,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    // The day picked, at the time of day it had.
    setState(
      () => _at = DateTime(day.year, day.month, day.day, _at.hour, _at.minute),
    );
  }

  Future<void> _save() async {
    final double? total = _value;
    if (total == null) return;
    final FoodSpend entry = FoodSpend(
      at: _at,
      total: total,
      currency: _currency,
      shop: _shop.text,
      note: _note.text,
      via: _via,
    );
    final LoggedFoodSpend? editing = widget.editing;
    final FoodSpendStore store = ref.read(foodSpendStoreProvider);
    await _write(
      editing == null
          ? FoodSpendWrite(
              store.newId(),
              createdAt: clock.now(),
              creates: true,
              entry: entry,
            )
          : FoodSpendWrite(
              editing.id,
              createdAt: editing.createdAt,
              creates: false,
              entry: entry,
              was: editing.entry,
            ),
      editing == null ? ShopWords.saved : ShopWords.changed,
    );
  }

  Future<void> _delete() async {
    final LoggedFoodSpend editing = widget.editing!;
    await _write(
      FoodSpendWrite(
        editing.id,
        createdAt: editing.createdAt,
        creates: false,
        was: editing.entry,
      ),
      ShopWords.deleted,
      undo: FoodSpendWrite(
        editing.id,
        createdAt: editing.createdAt,
        creates: true,
        entry: editing.entry,
      ),
    );
  }

  Future<void> _write(
    FoodSpendWrite change,
    String done, {
    FoodSpendWrite? undo,
  }) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    setState(() => _busy = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    final FoodSpendStore store = ref.read(foodSpendStoreProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    final SentWrite sent;
    try {
      sent = await store.write(uid, change);
    } on CoachStateRefused {
      if (mounted) setState(() => _busy = false);
      showUndoBar(messenger, const TextSpan(text: ShopWords.noKey));
      return;
    }
    navigator.pop();
    showUndoBar(
      messenger,
      TextSpan(text: done),
      onUndo: undo == null
          ? null
          : () async {
              final SentWrite back = await store.write(uid, undo);
              unawaited(settleFoodSpend(rejected, back, undo));
            },
    );
    unawaited(settleFoodSpend(rejected, sent, change));
  }

  List<Widget> _receiptPart(BuildContext context, LabelSource source) {
    final DialColors colors = DialColors.of(context);
    final TextStyle muted = DialTypeScale.bodyS.copyWith(color: colors.muted);
    final ReceiptReading? r = _receipt;
    final double? shown = _value;
    final List<Widget> buttons = <Widget>[
      TrainButton(
        key: const ValueKey<String>('shop-receipt-camera'),
        label: ShopWords.takeReceipt,
        kind: TrainButtonKind.outline,
        icon: const TrainIcon(TrainGlyph.camera),
        onPressed: _reading || _busy
            ? null
            : () => unawaited(_scan(source, LabelPhoto.camera)),
      ),
      TrainButton(
        key: const ValueKey<String>('shop-receipt-library'),
        label: ShopWords.chooseReceipt,
        kind: TrainButtonKind.outline,
        icon: const TrainIcon(TrainGlyph.photo),
        onPressed: _reading || _busy
            ? null
            : () => unawaited(_scan(source, LabelPhoto.library)),
      ),
    ];
    final bool stack =
        MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
        MediaQuery.sizeOf(context).width < 360;
    return <Widget>[
      if (stack)
        for (final (int i, Widget b) in buttons.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: b,
          )
      else
        Row(
          spacing: 8,
          children: <Widget>[
            for (final Widget b in buttons) Expanded(child: b),
          ],
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
        child: Text(
          _reading
              ? ShopWords.reading
              : _receiptError ??
                    switch (r) {
                      null => ShopWords.receiptPrivacy,
                      ReceiptReading(found: false) => ShopWords.noTotal,
                      ReceiptReading(:final double proposed) =>
                        ShopWords.fromReceipt(_money(proposed)),
                      _ => ShopWords.pickTotal,
                    },
          style: muted,
        ),
      ),
      if (r != null && r.proposed == null && r.choices.length > 1) ...<Widget>[
        const SizedBox(height: DialSpace.s),
        TrainChoiceChips<double>(
          options: <(double, String)>[
            for (final double c in r.choices) (c, _money(c)),
          ],
          selected: <double>{?shown},
          onTap: (double v) => setState(() => _fill(v)),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final LabelSource? source = ref.watch(labelSourceProvider);
    final bool totalOk = _total.text.trim().isEmpty || _value != null;
    final bool ready = _value != null && !_busy && !_reading;
    final DateTime today = startOfDay(clock.now());
    final String symbol = currencySign(_currency);

    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.editing == null
                        ? ShopWords.title
                        : ShopWords.changeTitle,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: DialSpace.m),
          TextField(
            key: const ValueKey<String>('shop-total'),
            controller: _total,
            autofocus: widget.editing == null && source == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
              LengthLimitingTextInputFormatter(8),
            ],
            decoration: InputDecoration(
              labelText: ShopWords.totalLabel,
              prefixText: symbol.isEmpty ? null : '$symbol ',
              suffixText: symbol.isEmpty ? _currency : null,
              errorText: totalOk ? null : ShopWords.totalError,
            ),
            onChanged: (_) => setState(() => _via = SpendVia.typed),
          ),
          if (source != null) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            ..._receiptPart(context, source),
          ],
          const SizedBox(height: DialSpace.m),
          TextField(
            key: const ValueKey<String>('shop-name'),
            controller: _shop,
            textCapitalization: TextCapitalization.words,
            inputFormatters: <TextInputFormatter>[
              LengthLimitingTextInputFormatter(maxShopName),
            ],
            decoration: const InputDecoration(labelText: ShopWords.shopLabel),
          ),
          const SizedBox(height: DialSpace.s),
          TextField(
            key: const ValueKey<String>('shop-note'),
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            maxLines: null,
            inputFormatters: <TextInputFormatter>[
              LengthLimitingTextInputFormatter(maxShopNote),
            ],
            decoration: const InputDecoration(labelText: ShopWords.noteLabel),
          ),
          const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.today),
              title: ShopWords.when,
              detail: '${dayWord(_at, today)}, ${formatShortDay(_at)}',
              onTap: _busy ? null : () => unawaited(_pickWhen()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              ShopWords.privacy,
              style: DialTypeScale.bodyS.copyWith(color: colors.muted),
            ),
          ),
          const SizedBox(height: DialSpace.l),
          TrainButton(
            key: const ValueKey<String>('shop-save'),
            label: ShopWords.save,
            large: true,
            onPressed: ready ? () => unawaited(_save()) : null,
          ),
          if (widget.editing != null) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            TrainButton(
              label: ShopWords.delete,
              kind: TrainButtonKind.quiet,
              danger: true,
              onPressed: _busy ? null : () => unawaited(_delete()),
            ),
          ],
        ],
      ),
    );
  }
}

/// The sign [formatMoney] puts on [currency], or empty when it writes the
/// code instead.
String currencySign(String currency) {
  final String sign = formatMoney(
    0,
    currency,
  ).replaceAll(RegExp(r'[\d\s.,\u00a0-]'), '');
  return sign == currency ? '' : sign;
}
