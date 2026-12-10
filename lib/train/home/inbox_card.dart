import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// "Waiting on you": everything that needs an answer, one row each, in one
/// card. A row that is answered folds away over `inboxResolve` (it is
/// removed with a fade under reduce motion), and the card goes with its
/// last row.
class InboxCard extends StatefulWidget {
  const InboxCard({
    super.key,
    required this.items,
    required this.onTap,
    this.waiting,
  });

  final List<InboxItem> items;
  final ValueChanged<InboxItem> onTap;

  /// How many wait in all, when [items] is not every one.
  final int? waiting;

  static const String label = 'Waiting on you';

  @override
  State<InboxCard> createState() => _InboxCardState();
}

class _Row {
  _Row(this.item);

  InboxItem item;
  AnimationController? leaving;
}

class _InboxCardState extends State<InboxCard> with TickerProviderStateMixin {
  late final List<_Row> _rows = <_Row>[
    for (final InboxItem i in widget.items) _Row(i),
  ];

  @override
  void didUpdateWidget(InboxCard old) {
    super.didUpdateWidget(old);
    final Map<String, InboxItem> now = <String, InboxItem>{
      for (final InboxItem i in widget.items) i.id: i,
    };
    final Set<String> have = <String>{};
    for (final _Row row in _rows) {
      have.add(row.item.id);
      final InboxItem? item = now[row.item.id];
      if (item != null) {
        row.item = item;
        row.leaving?.dispose();
        row.leaving = null;
      } else {
        row.leaving ??=
            AnimationController(
                vsync: this,
                duration: trainDuration(context, TrainMotion.inboxResolve),
              )
              ..addStatusListener((AnimationStatus status) {
                if (status == AnimationStatus.completed && mounted) {
                  setState(() {
                    row.leaving?.dispose();
                    _rows.remove(row);
                  });
                }
              })
              ..forward();
      }
    }
    // New rows take the place the list gives them.
    for (final (int i, InboxItem item) in widget.items.indexed) {
      if (have.contains(item.id)) continue;
      final int before = i == 0
          ? -1
          : _rows.indexWhere((_Row r) => r.item.id == widget.items[i - 1].id);
      _rows.insert(before + 1, _Row(item));
    }
  }

  @override
  void dispose() {
    for (final _Row row in _rows) {
      row.leaving?.dispose();
    }
    super.dispose();
  }

  static (Widget, TrainHue) _mark(InboxKind kind, TrainColors train) =>
      switch (kind) {
        InboxKind.nextDay => (const TrainIcon(TrainGlyph.moon), train.dusk),
        InboxKind.owed => (const TrainIcon(TrainGlyph.flag), train.sun),
        InboxKind.commitment => (const StrokeIcon(DialGlyph.check), train.leaf),
        InboxKind.watchFinished ||
        InboxKind.watchAsk => (const TrainIcon(TrainGlyph.watch), train.tide),
        InboxKind.debrief => (const TrainIcon(TrainGlyph.medal), train.leaf),
        InboxKind.intake || InboxKind.weekToStart => (
          const TrainIcon(TrainGlyph.coach),
          train.flare,
        ),
        InboxKind.placement => (const TrainIcon(TrainGlyph.up), train.flare),
        InboxKind.healthAgain => (
          const TrainIcon(TrainGlyph.heart),
          train.tide,
        ),
      };

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final TrainColors train = TrainColors.of(context);
    final Color line = DialColors.of(context).line;
    final bool still = trainStill(context);
    final int waiting =
        widget.waiting ?? _rows.where((_Row r) => r.leaving == null).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainSectionLabel(
          InboxCard.label,
          trailing: waiting == 0 ? null : TrainTag('$waiting'),
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final (int i, _Row row) in _rows.indexed)
                _Fold(
                  key: ValueKey<String>(row.item.id),
                  leaving: row.leaving,
                  still: still,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 68),
                          child: SizedBox(
                            height: 1,
                            child: ColoredBox(color: line),
                          ),
                        ),
                      Builder(
                        builder: (BuildContext context) {
                          final (Widget icon, TrainHue hue) = _mark(
                            row.item.kind,
                            train,
                          );
                          return TrainInboxRow(
                            icon: icon,
                            hue: hue,
                            title: row.item.title,
                            detail: row.item.detail,
                            action: row.item.action,
                            onTap: row.leaving != null
                                ? null
                                : () => widget.onTap(row.item),
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// A row on its way out: its height and ink go together; with motion reduced
// it only fades, and its place closes when it is gone.
class _Fold extends StatelessWidget {
  const _Fold({
    super.key,
    required this.leaving,
    required this.still,
    required this.child,
  });

  final AnimationController? leaving;
  final bool still;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AnimationController? leaving = this.leaving;
    if (leaving == null) return child;
    final Animation<double> left = ReverseAnimation(
      CurvedAnimation(parent: leaving, curve: DialMotion.travel),
    );
    final Widget faded = FadeTransition(opacity: left, child: child);
    return ExcludeSemantics(
      child: still
          ? faded
          : SizeTransition(
              sizeFactor: left,
              alignment: Alignment.topCenter,
              child: faded,
            ),
    );
  }
}
