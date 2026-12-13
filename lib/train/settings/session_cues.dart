import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// How a session tells the person its steps when they are not looking: the
/// Watch's taps, a sound on the iPhone (and its step alerts' sound), and a
/// few spoken words to headphones, or to the speaker when allowed. Kept on
/// this device, since they are about its speaker, its headphones and its
/// Watch, and handed to the native side (`StepSounds` in
/// ios/Runner/WorkoutChannel.swift), which a launch in the background for
/// the Watch's step marks reads; the Watch's taps travel with each cue.
@immutable
class SessionCues {
  const SessionCues({
    this.taps = true,
    this.sounds = true,
    this.voice = true,
    this.speaker = false,
  });

  final bool taps;
  final bool sounds;

  /// Spoken words, to headphones only unless [speaker].
  final bool voice;
  final bool speaker;

  SessionCues copyWith({
    bool? taps,
    bool? sounds,
    bool? voice,
    bool? speaker,
  }) => SessionCues(
    taps: taps ?? this.taps,
    sounds: sounds ?? this.sounds,
    voice: voice ?? this.voice,
    speaker: speaker ?? this.speaker,
  );

  @override
  bool operator ==(Object other) =>
      other is SessionCues &&
      other.taps == taps &&
      other.sounds == sounds &&
      other.voice == voice &&
      other.speaker == speaker;

  @override
  int get hashCode => Object.hash(taps, sounds, voice, speaker);
}

final NotifierProvider<SessionCuesNotifier, SessionCues> sessionCuesProvider =
    NotifierProvider<SessionCuesNotifier, SessionCues>(SessionCuesNotifier.new);

class SessionCuesNotifier extends Notifier<SessionCues> {
  static const String tapsKey = 'train.cues.taps';
  static const String soundsKey = 'train.cues.sounds';
  static const String voiceKey = 'train.cues.voice';
  static const String speakerKey = 'train.cues.speaker';

  static const MethodChannel _channel = MethodChannel(
    'com.screendead.penchant/workouts',
  );

  @override
  SessionCues build() {
    unawaited(_load());
    return const SessionCues();
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      state = SessionCues(
        taps: prefs.getBool(tapsKey) ?? true,
        sounds: prefs.getBool(soundsKey) ?? true,
        voice: prefs.getBool(voiceKey) ?? true,
        speaker: prefs.getBool(speakerKey) ?? false,
      );
      _tellNative();
    } catch (_) {}
  }

  Future<void> set(SessionCues next) async {
    state = next;
    _tellNative();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(tapsKey, next.taps);
    await prefs.setBool(soundsKey, next.sounds);
    await prefs.setBool(voiceKey, next.voice);
    await prefs.setBool(speakerKey, next.speaker);
  }

  void _tellNative() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    _channel
        .invokeMethod<void>('cuePrefs', <String, Object>{
          'sounds': state.sounds,
          'voice': state.voice,
          'speaker': state.speaker,
        })
        .catchError((Object _) {});
  }
}

/// "Watch taps, sounds and spoken", for the settings row.
String sessionCuesSummary(SessionCues c) {
  final List<String> on = <String>[
    if (c.taps) 'Watch taps',
    if (c.sounds) 'sounds',
    if (c.voice) c.speaker ? 'spoken aloud' : 'spoken to headphones',
  ];
  if (on.isEmpty) return 'All off';
  final String all = on.length == 1
      ? on.first
      : '${on.sublist(0, on.length - 1).join(', ')} and ${on.last}';
  return '${all[0].toUpperCase()}${all.substring(1)}';
}

/// Train settings, "During a session".
class TrainSessionCuesPage extends ConsumerWidget {
  const TrainSessionCuesPage({super.key});

  static const String title = 'During a session';
  static const String tapsTitle = 'Watch taps';
  static const String tapsDetail =
      'Three rising taps as each step begins, two light ones a few seconds '
      'before a timed step ends.';
  static const String soundsTitle = 'Sounds';
  static const String soundsDetail =
      'A chime on your iPhone at each step, through headphones when they are '
      'on, even with the ringer off.';
  static const String voiceTitle = 'Spoken cues';
  static const String voiceDetail =
      'A few words in your headphones before each step and as it begins: '
      '“Brisk walk next, 10 minutes.”';
  static const String speakerTitle = 'Speak without headphones';
  static const String speakerDetail =
      'Say them through the iPhone’s speaker when no headphones are on.';
  static const String foot =
      'Music and podcasts dip under each cue and carry on. With the iPhone '
      'locked in a pocket, sounds and words come while the session runs on '
      'your Watch; without one, a step alert sounds instead.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SessionCues cues = ref.watch(sessionCuesProvider);
    final SessionCuesNotifier edit = ref.read(sessionCuesProvider.notifier);
    return TrainRoute(
      eyebrow: 'Train settings',
      title: title,
      children: <Widget>[
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            children: <Widget>[
              TrainSwitchRow(
                title: tapsTitle,
                detail: tapsDetail,
                value: cues.taps,
                onChanged: (bool on) => edit.set(cues.copyWith(taps: on)),
              ),
              TrainSwitchRow(
                title: soundsTitle,
                detail: soundsDetail,
                value: cues.sounds,
                onChanged: (bool on) => edit.set(cues.copyWith(sounds: on)),
              ),
              TrainSwitchRow(
                title: voiceTitle,
                detail: voiceDetail,
                value: cues.voice,
                onChanged: (bool on) => edit.set(cues.copyWith(voice: on)),
              ),
              TrainSwitchRow(
                title: speakerTitle,
                detail: speakerDetail,
                value: cues.voice && cues.speaker,
                onChanged: cues.voice
                    ? (bool on) => edit.set(cues.copyWith(speaker: on))
                    : null,
              ),
            ],
          ),
        ),
        const SettingsFoot(foot),
      ],
    );
  }
}
