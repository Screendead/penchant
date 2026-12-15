import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The dial's rim marks again, small, beside the words for them: a meal's dot
/// and a session's arc, hollow until it is done.
class RimKey extends StatelessWidget {
  const RimKey.meal({super.key}) : _session = false, done = true;
  const RimKey.session({super.key, required this.done}) : _session = true;

  final bool _session;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: _session ? 20 : 8,
      height: _session ? 9 : 8,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: Skin.of(context).pill(BorderSide(color: ink, width: 2)),
          color: done ? ink : null,
        ),
      ),
    );
  }
}
