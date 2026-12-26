import 'dart:convert';

import 'package:fanta_comune/core/persistence/local_data_store.dart';

enum Observation {
  present('Ancora presente'),
  changed('Situazione cambiata'),
  unsure('Non verificabile');

  const Observation(this.label);
  final String label;
}

/// Only these three synthetic scenarios have an independent demo source.
/// The outcome is never inferred from the user's observation or prediction.
const demoReports = {
  'problem-1':
      'La buca è stata delimitata. La riparazione resta da verificare.',
  'problem-2': 'Due lampioni sono tornati accesi. Il terzo è ancora spento.',
  'problem-3':
      'I cassonetti sono stati svuotati. Restano sacchi sul marciapiede.',
};

class WatchState {
  const WatchState({
    this.following = false,
    this.observation,
    this.observedAt,
    this.reportAt,
    this.read = false,
  });
  final bool following;
  final Observation? observation;
  final DateTime? observedAt;
  final DateTime? reportAt;
  final bool read;
  bool get unread => following && reportAt != null && !read;

  factory WatchState.decode(Object? raw) {
    if (raw == null) return const WatchState();
    try {
      final map = raw as Map;
      DateTime? date(String key) => map[key] == null
          ? null
          : DateTime.parse(map[key] as String).toLocal();
      final state = WatchState(
        following: map['following'] as bool,
        observation: map['observation'] == null
            ? null
            : Observation.values.byName(map['observation'] as String),
        observedAt: date('observedAt'),
        reportAt: date('reportAt'),
        read: map['read'] as bool,
      );
      if ((state.observation == null) != (state.observedAt == null) ||
          (state.read && state.reportAt == null)) {
        throw const LocalDataCorruptException();
      }
      return state;
    } catch (_) {
      throw const LocalDataCorruptException();
    }
  }

  Map<String, Object?> encode() => {
    'following': following,
    'observation': observation?.name,
    'observedAt': observedAt?.toUtc().toIso8601String(),
    'reportAt': reportAt?.toUtc().toIso8601String(),
    'read': read,
  };
}

class WatchStore {
  WatchStore(
    this.storage,
    String user,
    String municipality,
    String problem, {
    this.clock = DateTime.now,
  }) : key = jsonEncode(['sentinella-v1', user, municipality, problem]),
       epoch = storage.epoch {
    if (!demoReports.containsKey(problem)) throw ArgumentError.value(problem);
  }
  final LocalDataStore storage;
  final String key;
  final int epoch;
  final DateTime Function() clock;

  WatchState get state => WatchState.decode(storage.read(key));

  Future<void> _change(WatchState Function(WatchState) change) =>
      storage.mutate<void>(key, (raw) {
        final next = change(WatchState.decode(raw));
        return LocalDataMutation(next.encode(), null);
      }, expectedEpoch: epoch);

  Future<void> follow(bool value) => _change(
    (s) => WatchState(
      following: value,
      observation: s.observation,
      observedAt: s.observedAt,
      reportAt: s.reportAt,
      read: s.read,
    ),
  );

  Future<void> observe(Observation value) => _change(
    (s) => s.observation == value
        ? s
        : WatchState(
            following: s.following,
            observation: value,
            observedAt: clock(),
            reportAt: s.reportAt,
            read: s.read,
          ),
  );

  // A repeated choice is a no-op. Only the separate, explicit action
  // refreshes the timestamp, and only for the observation still displayed.
  Future<void> reconfirm(DateTime expected) => _change(
    (s) => s.observation == null || s.observedAt != expected
        ? s
        : WatchState(
            following: s.following,
            observation: s.observation,
            observedAt: clock(),
            reportAt: s.reportAt,
            read: s.read,
          ),
  );

  Future<void> discardCorrupt() => storage.mutate<void>(key, (raw) {
    try {
      WatchState.decode(raw);
    } on LocalDataCorruptException {
      return const LocalDataMutation(null, null);
    }
    throw const LocalDataConflictException();
  }, expectedEpoch: epoch);

  Future<void> simulateReport() => _change(
    (s) => s.reportAt != null
        ? s
        : WatchState(
            following: s.following,
            observation: s.observation,
            observedAt: s.observedAt,
            reportAt: clock(),
            // A preview outside the watch list is already shown inline.
            // Never infer this on follow: an existing unread report may
            // have arrived while the case was followed in another tab.
            read: !s.following,
          ),
  );

  Future<void> markRead() => _change(
    (s) => !s.unread
        ? s
        : WatchState(
            following: s.following,
            observation: s.observation,
            observedAt: s.observedAt,
            reportAt: s.reportAt,
            read: true,
          ),
  );
}
