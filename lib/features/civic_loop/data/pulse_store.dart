import '../../../core/persistence/local_data_store.dart';
import '../../game/domain/prediction_choice.dart';
import '../domain/pulse.dart';

class InvalidPulseRecord extends LocalDataCorruptException {
  const InvalidPulseRecord();
}

/// One public synthetic question per browser archive, independent of the
/// active town or profile. Dates and outcome are fixed by this version.
class PulseStore {
  PulseStore(this.storage) : epoch = storage.epoch;
  static const key = 'pulse.lights.2026-04.v1';
  static const _absent = Object();
  final LocalDataStore storage;
  final int epoch;

  Exercise _decode(Object? raw) {
    final exercise = Exercise();
    if (identical(raw, _absent) ||
        (raw is Map && raw.length == 1 && raw['reset'] == true)) {
      return exercise;
    }
    if (raw is! Map ||
        raw.length != 2 ||
        raw['yes'] is! bool ||
        raw['revealed'] is! bool) {
      throw const InvalidPulseRecord();
    }
    exercise.choose(raw['yes'] as bool, Exercise.start);
    if (raw['revealed'] == true) {
      exercise.resolve(Finding.verified, Exercise.deadline);
    }
    return exercise;
  }

  Future<Exercise> read() async => _decode(
    await storage.refreshEntry(
      key,
      expectedEpoch: epoch,
      neverWritten: _absent,
    ),
  );
  Future<Exercise> choose(bool yes) => _commit(yes);
  Future<Exercise> reveal() => _commit(null);

  Future<Exercise> resetInvalid() => _commit(null, repair: true);

  Future<Exercise> _commit(bool? yes, {bool repair = false}) async {
    try {
      return await storage.mutate(
        key,
        (raw) {
          // Revalidate under the lock. A stale repair must never clear a
          // valid pick. Keep a versioned marker to prevent stale writers.
          final Exercise exercise;
          try {
            exercise = _decode(raw);
          } on InvalidPulseRecord {
            if (!repair) rethrow;
            return LocalDataMutation({'reset': true}, Exercise());
          }
          if (repair) throw const _AlreadyCommitted();
          if (yes != null) {
            if (!exercise.choose(yes, Exercise.start)) {
              throw const _AlreadyCommitted();
            }
          } else {
            if (exercise.pick == null) throw const LocalDataWriteException();
            if (exercise.result != null) throw const _AlreadyCommitted();
            exercise.resolve(Finding.verified, Exercise.deadline);
          }
          return LocalDataMutation({
            'yes': exercise.pick!.choice == PredictionChoice.improve,
            'revealed': exercise.result != null,
          }, exercise);
        },
        expectedEpoch: epoch,
        neverWritten: _absent,
      );
    } on _AlreadyCommitted {
      return read();
    } on LocalDataConflictException {
      // Another tab won. Return its authoritative state without replaying.
      return read();
    }
  }
}

class _AlreadyCommitted implements Exception {
  const _AlreadyCommitted();
}
