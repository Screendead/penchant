// Speaking with the coach. Dictation fills the composer while the mic is on;
// Talk listens, sends what was said after a pause through the composer's own
// Send, reads the coach's reply aloud and listens again, so it works as a
// back-and-forth mid-workout. The recording stays on the device
// (lib/say_it/speech.dart); only the words are sent, as typed ones would be.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/say_it/speech.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';

/// Null where there is no speech channel (tests, other platforms).
final Provider<CoachSpeech?> coachSpeechProvider = Provider<CoachSpeech?>(
  (Ref ref) => ref.watch(speechChannelProvider),
);

/// Whether this device can turn speech into words on the device for the
/// person's language; false where asking fails.
final FutureProvider<bool> coachCanListenProvider =
    FutureProvider.autoDispose<bool>((Ref ref) async {
      final CoachSpeech? speech = ref.watch(coachSpeechProvider);
      if (speech == null) return false;
      try {
        return await speech.available();
      } catch (_) {
        return false;
      }
    });

enum VoicePhase { idle, listening, thinking, speaking }

class CoachVoice extends ChangeNotifier {
  CoachVoice({
    required this.speech,
    required this.text,
    required this.send,
    this.silence = const Duration(milliseconds: 1500),
    this.replyWait = const Duration(seconds: 5),
    this.maxChars = 2000,
  });

  static const String denied =
      'Penchant can’t hear you: allow speech recognition and the microphone '
      'in Settings.';
  static const String missed = 'Didn’t catch that. Try again or type.';

  final CoachSpeech? speech;

  /// The composer's field: the words heard go here.
  final TextEditingController text;

  /// The composer's Send, for what is in [text]; true when the coach answered.
  final Future<bool> Function() send;

  /// How long a pause in Talk ends what the person is saying.
  final Duration silence;

  /// How long Talk waits for the reply to reach the thread after a send.
  final Duration replyWait;
  final int maxChars;

  /// Set by the page from [coachCanListenProvider] as it builds, so the
  /// widgets under it read the new value without a notification.
  bool canListen = false;

  bool _talk = false;
  bool get talk => _talk;
  VoicePhase _phase = VoicePhase.idle;
  VoicePhase get phase => _phase;
  bool get dictating => !_talk && _phase == VoicePhase.listening;
  String? _note;
  String? get note => _note;

  StreamSubscription<String>? _heard;
  Timer? _silenceTimer;
  Timer? _replyTimer;
  int _misses = 0;
  bool _disposed = false;

  Set<String>? _seen;
  Set<String> _replyWords = const <String>{};
  int _echoWords = 0;

  void _set(VoicePhase phase, {String? note}) {
    _phase = phase;
    _note = note;
    if (!_disposed) notifyListeners();
  }

  /// The mic button: starts or stops dictation into the field.
  Future<void> toggleDictation() async {
    final CoachSpeech? s = speech;
    if (s == null || _talk) return;
    if (_heard != null) {
      await s.stop();
      return;
    }
    if (!await _access()) return;
    _listen();
  }

  /// The composer is sending: dictation stops so no late words refill it.
  void sending() {
    if (!dictating) return;
    _drop();
    unawaited(speech?.stop());
    _set(VoicePhase.idle);
  }

  /// The Talk toggle. With nothing to listen with, replies are still read
  /// aloud and the person types.
  Future<void> setTalk(bool on) async {
    final CoachSpeech? s = speech;
    if (s == null || on == _talk) return;
    if (!on) {
      _talk = false;
      _stopAll();
      _set(VoicePhase.idle);
      return;
    }
    if (dictating) {
      _drop();
      await s.stop();
    }
    _talk = true;
    _misses = 0;
    _set(VoicePhase.idle);
    if (canListen && await _access()) _listen();
  }

  /// Listen again after Talk went idle (a failure or nothing heard).
  void resume() {
    if (_talk && canListen && _phase == VoicePhase.idle) {
      _misses = 0;
      _listen();
    }
  }

  /// Stops the reply being read; in Talk it then listens.
  Future<void> skip() async {
    if (_phase != VoicePhase.speaking) return;
    await speech?.stopSpeaking();
  }

  /// The thread, newest first, each time it changes: a coach message that
  /// arrived while Talk is on is read aloud.
  void messages(List<StoredMessage>? thread) {
    if (thread == null) return;
    final Set<String>? seen = _seen;
    _seen = <String>{...?seen, for (final StoredMessage m in thread) m.id};
    if (seen == null || !_talk) return;
    final List<String> fresh = <String>[
      for (final StoredMessage m in thread.reversed)
        if (!seen.contains(m.id) &&
            m.message.role == MessageRole.coach &&
            (m.message.text ?? '').trim().isNotEmpty)
          m.message.text!.trim(),
    ];
    if (fresh.isNotEmpty) unawaited(_speak(fresh.join('\n\n')));
  }

  Future<bool> _access() async {
    final bool allowed = await speech!.requestAccess().catchError(
      (Object _) => false,
    );
    if (!allowed) _set(VoicePhase.idle, note: denied);
    return allowed;
  }

  void _drop() {
    _silenceTimer?.cancel();
    unawaited(_heard?.cancel());
    _heard = null;
  }

  void _stopAll() {
    _replyTimer?.cancel();
    final bool listening = _heard != null;
    _drop();
    if (listening) unawaited(speech?.stop());
    if (_phase == VoicePhase.speaking) unawaited(speech?.stopSpeaking());
  }

  static Iterable<String> _words(String s) => s
      .toLowerCase()
      .split(RegExp(r"[^\p{L}\p{N}’']+", unicode: true))
      .where((String w) => w.isNotEmpty);

  /// The words heard, less any of the coach's own voice heard before the
  /// person spoke over it.
  String _mine(String heard) {
    if (_echoWords == 0) return heard;
    final List<String> parts = heard.trim().split(RegExp(r'\s+'));
    return parts.skip(_echoWords).join(' ');
  }

  void _listen() {
    final CoachSpeech s = speech!;
    _drop();
    _echoWords = 0;
    final String before = _talk ? '' : text.text.trim();
    if (_talk) text.clear();
    if (_phase != VoicePhase.speaking) _set(VoicePhase.listening);
    late final StreamSubscription<String> sub;
    sub = s
        .listen(talk: _talk)
        .listen(
          (String heard) => _heard == sub ? _onWords(heard, before) : null,
          onError: (Object e) => _heard == sub ? _onError(e) : null,
          onDone: () => _heard == sub ? _onDone() : null,
        );
    _heard = sub;
  }

  void _onWords(String heard, String before) {
    if (_phase == VoicePhase.speaking) {
      final List<String> said = _words(heard).toList();
      if (said.every(_replyWords.contains)) return;
      // The person spoke over the reply: stop it, and keep only their words.
      final List<String> parts = heard.trim().split(RegExp(r'\s+'));
      _echoWords = parts
          .takeWhile((String p) => _words(p).every(_replyWords.contains))
          .length;
      unawaited(speech?.stopSpeaking());
      _set(VoicePhase.listening);
    }
    final String words = _mine(heard).trim();
    String all = before.isEmpty ? words : '$before $words';
    if (all.length > maxChars) all = all.substring(0, maxChars);
    text.value = TextEditingValue(
      text: all,
      selection: TextSelection.collapsed(offset: all.length),
    );
    if (_talk && words.isNotEmpty) {
      _silenceTimer?.cancel();
      _silenceTimer = Timer(silence, () => unawaited(speech?.stop()));
    }
  }

  void _onError(Object e) {
    final String reason = e is SpeechFailed ? e.reason : 'audio';
    if (reason == 'recognition' && _talk) return;
    _drop();
    if (_phase == VoicePhase.listening) {
      _set(VoicePhase.idle, note: reason == 'denied' ? denied : missed);
    }
  }

  void _onDone() {
    _drop();
    if (_disposed) return;
    if (!_talk) {
      if (_phase == VoicePhase.listening) _set(VoicePhase.idle);
      return;
    }
    if (_phase != VoicePhase.listening) return;
    if (text.text.trim().isNotEmpty) {
      unawaited(_submit());
    } else if (++_misses < 3) {
      _listen();
    } else {
      _set(VoicePhase.idle);
    }
  }

  Future<void> _submit() async {
    _misses = 0;
    _set(VoicePhase.thinking);
    final bool answered = await send();
    if (_disposed || !_talk || _phase != VoicePhase.thinking) return;
    if (!answered) {
      _set(VoicePhase.idle);
      return;
    }
    _replyTimer?.cancel();
    _replyTimer = Timer(replyWait, () {
      if (_talk && _phase == VoicePhase.thinking) _listen();
    });
  }

  Future<void> _speak(String reply) async {
    final CoachSpeech s = speech!;
    _replyTimer?.cancel();
    _replyWords = _words(reply).toSet();
    _set(VoicePhase.speaking);
    // Listening while it speaks is what lets the person interrupt.
    if (canListen) _listen();
    final bool finished = await s
        .speak(reply, talk: canListen)
        .catchError((Object _) => false);
    if (_disposed || !_talk || _phase != VoicePhase.speaking) return;
    if (!finished && !canListen) return _set(VoicePhase.idle);
    if (canListen) {
      // A fresh listen drops whatever of the reply the microphone caught.
      _set(VoicePhase.listening);
      _listen();
    } else {
      _set(VoicePhase.idle);
    }
  }

  /// Leaving the page: nothing goes on listening or speaking.
  @override
  void dispose() {
    _disposed = true;
    _stopAll();
    if (_talk) unawaited(speech?.stopSpeaking());
    super.dispose();
  }
}
