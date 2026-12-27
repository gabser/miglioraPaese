import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:fanta_comune/features/civic_loop/data/pulse_store.dart';
import 'package:fanta_comune/features/civic_loop/domain/pulse.dart';

class _Disk implements LocalDataBackend {
  String? value;
  int writes = 0;
  bool fail = false, failRead = false;
  @override
  String? readString(String key) {
    if (failRead) throw const FormatException('offline');
    return value;
  }

  @override
  Future<bool> writeString(String key, String data) async {
    await Future<void>.delayed(Duration.zero);
    if (fail) return false;
    value = data;
    writes++;
    return true;
  }

  @override
  Future<bool> clear() async {
    value = null;
    return true;
  }
}

void main() {
  late _Disk disk;
  late PulseStore a, b;
  PulseStore tab() =>
      PulseStore(LocalDataStore(backend: disk, coordinated: true));
  setUp(() async {
    disk = _Disk();
    a = tab();
    await a.storage.initializeLocked();
    b = tab();
  });
  void inject(Object? raw, {bool remove = false}) {
    final doc = jsonDecode(disk.value!);
    if (remove) {
      doc['entries'].remove(PulseStore.key);
    } else {
      doc['entries'][PulseStore.key] = raw;
    }
    disk.value = jsonEncode(doc);
  }

  test('first visit alone has a writable absence', () async {
    expect((await a.read()).pick, isNull);
    expect((await a.resetInvalid()).pick, isNull);
    expect(disk.writes, 1);
    inject(null);
    await expectLater(a.read(), throwsA(isA<InvalidPulseRecord>()));
    await expectLater(a.choose(false), throwsA(isA<InvalidPulseRecord>()));
    expect(disk.writes, 1);
  });
  test(
    'null after result blocks read, choice, reveal and stale writer',
    () async {
      await a.choose(true);
      await a.reveal();
      inject(null);
      final saved = disk.value;
      await expectLater(a.choose(false), throwsA(isA<InvalidPulseRecord>()));
      await expectLater(b.reveal(), throwsA(isA<InvalidPulseRecord>()));
      await expectLater(tab().read(), throwsA(isA<InvalidPulseRecord>()));
      expect(disk.value, saved);
      inject(null, remove: true);
      await expectLater(
        tab().choose(false),
        throwsA(isA<InvalidPulseRecord>()),
      );
    },
  );
  test('malformed shapes never open the lesson', () async {
    for (final raw in [
      false,
      42,
      [],
      {'reset': 1},
      {'reset': true, 'yes': false},
      {'yes': true, 'revealed': null},
    ]) {
      inject(raw);
      final saved = disk.value;
      await expectLater(a.read(), throwsA(isA<InvalidPulseRecord>()));
      await expectLater(a.choose(true), throwsA(isA<InvalidPulseRecord>()));
      expect(disk.value, saved);
    }
  });
  test('unreadable document must never be repaired as one record', () async {
    await a.choose(true);
    await a.reveal();
    final saved = disk.value;
    disk.failRead = true;
    await expectLater(a.read(), throwsA(isA<LocalDataCorruptException>()));
    await expectLater(
      a.resetInvalid(),
      throwsA(isA<LocalDataCorruptException>()),
    );
    expect(disk.value, saved);
    disk.failRead = false;
    expect((await tab().read()).match, isTrue);
  });
  test(
    'scoped reset is atomic, idempotent and cannot erase a later pick',
    () async {
      await a.storage.mutate(
        'other',
        (_) => const LocalDataMutation('saved', null),
      );
      await a.choose(true);
      await a.reveal();
      inject(null);
      final stale = tab();
      await expectLater(b.read(), throwsA(isA<InvalidPulseRecord>()));
      final count = disk.writes;
      await Future.wait([a.resetInvalid(), b.resetInvalid()]);
      expect(disk.writes, count + 1);
      expect((await tab().read()).pick, isNull);
      await a.choose(false);
      await a.reveal();
      final saved = disk.value;
      expect((await stale.resetInvalid()).match, isFalse);
      expect((await a.resetInvalid()).match, isFalse);
      expect(disk.value, saved);
      expect(tab().storage.read('other'), 'saved');
    },
  );
  test('failed repair preserves the damaged record', () async {
    inject(null);
    final saved = disk.value;
    disk.fail = true;
    await expectLater(
      a.resetInvalid(),
      throwsA(isA<LocalDataWriteException>()),
    );
    expect(disk.value, saved);
    await expectLater(tab().read(), throwsA(isA<InvalidPulseRecord>()));
  });
  test(
    'opposite choices serialize, reload and retries never overwrite',
    () async {
      final picks = await Future.wait([a.choose(false), b.choose(true)]);
      expect(picks.first.pick, picks.last.pick);
      expect(picks.first.pick, isNotNull);
      expect(disk.writes, 2);
      final results = await Future.wait([a.reveal(), b.reveal()]);
      expect(results.first.result, Finding.verified);
      expect(results.last.result, Finding.verified);
      expect((await tab().choose(true)).pick, picks.first.pick);
      expect((await tab().reveal()).result, Finding.verified);
      expect(disk.writes, 3);
    },
  );
  test('before evidence only, lock survives rollback', () {
    for (final at in [
      Exercise.evidence,
      DateTime.utc(2026, 4, 29),
      Exercise.deadline,
    ]) {
      final e = Exercise();
      expect(e.choose(true, at), isFalse);
      expect(e.choose(false, Exercise.start), isFalse);
    }
    expect(
      Exercise().choose(
        false,
        Exercise.evidence.subtract(const Duration(seconds: 1)),
      ),
      isTrue,
    );
  });
  test('reset rejects stale readers and writers', () async {
    await a.choose(true);
    await a.reveal();
    await b.storage.reset();
    await expectLater(a.read(), throwsA(isA<LocalDataResetException>()));
    await expectLater(a.choose(false), throwsA(isA<LocalDataResetException>()));
    expect((await tab().read()).pick, isNull);
  });
  test('no reveal without choice and failed commits do not leak', () async {
    await expectLater(a.reveal(), throwsA(isA<LocalDataWriteException>()));
    disk.fail = true;
    await expectLater(a.choose(false), throwsA(isA<LocalDataWriteException>()));
    expect((await b.read()).pick, isNull);
  });
  test('corrupt or newer records remain untouched', () async {
    await a.storage.mutate(
      PulseStore.key,
      (_) => const LocalDataMutation({
        'yes': true,
        'revealed': true,
        'future': 1,
      }, null),
    );
    final bytes = disk.value;
    await expectLater(b.read(), throwsA(isA<LocalDataCorruptException>()));
    await expectLater(
      b.choose(false),
      throwsA(isA<LocalDataCorruptException>()),
    );
    expect(disk.value, bytes);
  });
  test('refreshing choice does not rebase a draft', () async {
    await a.storage.mutate('draft', (_) => const LocalDataMutation(1, null));
    await a.choose(false);
    await b.read();
    await expectLater(
      b.storage.mutate('draft', (_) => const LocalDataMutation(2, null)),
      throwsA(isA<LocalDataConflictException>()),
    );
  });
  test('ties excluded, identical events count once, order independent', () {
    final first = fact('A', StepKind.opened, 1, 1);
    final other = fact('B', StepKind.opened, 1, 1);
    final facts = [
      first,
      first,
      other,
      other,
      fact('A', StepKind.verified, 1, 1),
    ];
    for (final order in [facts, facts.reversed]) {
      final m = Month(order, DateTime.utc(2026, 1));
      expect([m.added, m.opened, m.excluded, m.days.length], [1, 1, 1, 0]);
    }
  });
  test('undated event cannot manufacture an open history', () {
    final m = Month([
      fact('A', StepKind.opened, 1, 1),
      (id: 'A', kind: StepKind.verified, at: null),
    ], DateTime.utc(2026, 1));
    expect(m.excluded, 1);
    expect(m.total, 0);
    expect(m.median, isNull);
  });
}
