import 'dart:async';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/full_sections.dart';
import 'package:tracker/diagnostics/insights_trace_section.dart';
import 'package:tracker/diagnostics/state_sections.dart';
import 'package:tracker/providers/package_info_provider.dart';

/// What a section reads through: the app's providers as the screens see
/// them, and the scope and time of the bundle being made.
class DiagContext {
  DiagContext(this._container, {required this.scope, required this.now});

  final ProviderContainer _container;
  final DiagScope scope;
  final DateTime now;

  T read<T>(ProviderListenable<T> provider) => _container.read(provider);

  /// [provider]'s value once it has one, listening meanwhile (a read with
  /// no listener would never load); null on an error or after [wait].
  Future<T?> value<T>(
    ProviderListenable<AsyncValue<T>> provider, {
    Duration wait = const Duration(seconds: 10),
  }) async {
    final Completer<T?> done = Completer<T?>();
    final ProviderSubscription<AsyncValue<T>> sub = _container.listen(
      provider,
      (_, AsyncValue<T> next) {
        if (done.isCompleted) return;
        if (next.hasError) {
          done.complete(null);
        } else if (next.hasValue && !next.isLoading) {
          done.complete(next.value);
        }
      },
      fireImmediately: true,
    );
    try {
      return await done.future.timeout(wait, onTimeout: () => null);
    } finally {
      sub.close();
    }
  }

  /// [provider]'s first value [done] accepts, listening meanwhile; the
  /// last value seen after [wait].
  Future<T> until<T>(
    ProviderListenable<T> provider,
    bool Function(T value) done, {
    Duration wait = const Duration(seconds: 10),
  }) async {
    final Completer<void> found = Completer<void>();
    late T last;
    final ProviderSubscription<T> sub = _container.listen(provider, (
      _,
      T next,
    ) {
      last = next;
      if (!found.isCompleted && done(next)) found.complete();
    }, fireImmediately: true);
    try {
      await found.future.timeout(wait, onTimeout: () {});
      return last;
    } finally {
      sub.close();
    }
  }
}

/// One part of a bundle: [id] is its key under `sections`; it goes into
/// every bundle whose scope includes [scope]. [collect] returns a JSON
/// value, and only what that scope allows: at [DiagScope.state], ids,
/// counts, dates, switches and codes, never what the person wrote.
class DiagSection {
  const DiagSection({
    required this.id,
    required this.collect,
    this.scope = DiagScope.state,
    this.wait = diagSectionWait,
  });

  final String id;
  final DiagScope scope;

  /// How long [collect] may take before the section is left as an error.
  final Duration wait;
  final Future<Object?> Function(DiagContext c) collect;
}

/// The registry: each part of the app that has something to say in a
/// bundle adds its sections here.
final List<DiagSection> diagSections = <DiagSection>[
  ...stateSections,
  ...fullSections,
  // After full.insights, which may open Insights and wait for its run.
  insightsTraceSection,
];

final diagSectionsProvider = Provider<List<DiagSection>>((ref) => diagSections);

/// How long a section may take, unless it says otherwise, before it is
/// left as an error.
const Duration diagSectionWait = Duration(seconds: 30);

/// Collects every registered section [scope] includes. A section that
/// throws or runs out of its [DiagSection.wait] holds only [diagSectionError] and the
/// error's type, so one broken part never stops the rest.
Future<DiagBundle> collectDiagBundle(
  ProviderContainer container,
  DiagScope scope,
) async {
  final DateTime now = clock.now();
  final DiagContext c = DiagContext(container, scope: scope, now: now);
  final PackageInfo? info = await c.value(packageInfoProvider);
  final Map<String, Object?> sections = <String, Object?>{};
  for (final DiagSection s in container.read(diagSectionsProvider)) {
    if (!scope.includes(s.scope)) continue;
    try {
      sections[s.id] = await s.collect(c).timeout(s.wait);
    } catch (e) {
      sections[s.id] = <String, Object?>{
        diagSectionError: e.runtimeType.toString(),
      };
    }
  }
  return DiagBundle(
    version: info?.version ?? 'unknown',
    build: info?.buildNumber ?? 'unknown',
    os: defaultTargetPlatform.name,
    osVersion: kIsWeb ? 'web' : Platform.operatingSystemVersion,
    createdAt: now,
    scope: scope,
    sections: sections,
  );
}
