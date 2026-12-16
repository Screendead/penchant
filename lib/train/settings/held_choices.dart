import 'package:material_ui/material_ui.dart';

class _Held {
  _Held(this.value, this.stored);

  final Object value;
  final Object? Function() stored;
  bool sent = false;
}

/// Choices a settings page shows before their writes come back. The coach's
/// state reaches the page only once a transaction commits and the listener
/// opens the new state, seconds after the tap, so a switch reading the store
/// alone stays where it was meanwhile. Each choice is shown from the moment
/// it is made until the store holds it, and dropped at once when its write is
/// refused or failed.
mixin HeldChoices<W extends StatefulWidget> on State<W> {
  final Map<String, _Held> _held = <String, _Held>{};

  /// [stored], or the choice made for [key] while its write is in flight.
  T shown<T>(String key, T stored) {
    final _Held? held = _held[key];
    return held == null ? stored : held.value as T;
  }

  /// Shows [value] for [key] at once and runs [save]: false drops it, true
  /// keeps it until [stored] reads [value]. An edit held offline answers
  /// true, so it stays shown while it is retried.
  Future<void> hold(
    String key,
    Object value,
    Future<bool> Function() save, {
    required Object? Function() stored,
  }) async {
    final _Held held = _Held(value, stored);
    setState(() => _held[key] = held);
    final bool ok = await save();
    if (!mounted || !identical(_held[key], held)) return;
    if (!ok || stored() == value) {
      setState(() => _held.remove(key));
    } else {
      held.sent = true;
    }
  }

  /// Drops each sent choice the store now holds. Call it from a listener on
  /// what [stored] reads, which the page also watches, so the rebuild that
  /// change brings shows the stored value.
  void settleHeld() =>
      _held.removeWhere((String _, _Held h) => h.sent && h.stored() == h.value);
}
