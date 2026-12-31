import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/features/civic_loop/data/watch_store.dart';
import 'package:fanta_comune/features/civic_loop/presentation/watch_panel.dart';
import 'package:fanta_comune/features/game/data/mock_game_repository.dart';
import 'package:fanta_comune/features/next_problems/data/proposal_draft_store.dart';
import 'package:fanta_comune/features/next_problems/domain/proposal_draft.dart';
import 'package:fanta_comune/features/next_problems/domain/proposal_scope.dart';

class _Disk implements LocalDataBackend {
  String? raw;
  @override
  String? readString(String key) => raw;
  @override
  Future<bool> writeString(String key, String value) async {
    await Future<void>.delayed(Duration.zero);
    raw = value;
    return true;
  }

  @override
  Future<bool> clear() async {
    raw = null;
    return true;
  }
}

void main() {
  late _Disk disk;
  LocalDataStore tab() {
    final data = LocalDataStore(backend: disk, coordinated: true);
    addTearDown(data.dispose);
    return data;
  }

  WatchStore watch(LocalDataStore data, [int n = 1]) =>
      WatchStore(data, 'demo', 'town', 'problem-$n');
  setUp(() async {
    disk = _Disk();
    await tab().initializeLocked();
  });

  test(
    'Concurrent cases and draft survive reload, stale same-key writes fail',
    () async {
      final a = tab(), b = tab(), c = tab();
      final scope = ProposalScope(
        municipalityId: 'town',
        environment: 'demo',
        namespace: a.namespace,
      );
      const original = ProposalDraft(title: 'synthetic', revision: 1);
      await Future.wait<void>([
        watch(a).follow(true),
        watch(b, 2).follow(true),
        ProposalDraftStore(c)
            .save(scope, original, epoch: c.epoch)
            .then((_) {}),
      ]);
      await watch(a).simulateReport();
      await watch(b, 2).observe(Observation.present);
      await expectLater(
        ProposalDraftStore(b).save(
          scope,
          const ProposalDraft(title: 'stale', revision: 9),
          epoch: b.epoch,
        ),
        throwsA(isA<LocalDataConflictException>()),
      );
      await expectLater(
        watch(b).follow(false),
        throwsA(isA<LocalDataConflictException>()),
      );
      final fresh = tab();
      expect(watch(fresh).state.unread, isTrue);
      expect(watch(fresh, 2).state.observation, Observation.present);
      expect(ProposalDraftStore(fresh).load(scope)?.title, 'synthetic');
      await ProposalDraftStore(fresh)
          .deleteIfRevision(scope, 1, epoch: fresh.epoch);
      await expectLater(
        ProposalDraftStore(c).save(scope, original, epoch: c.epoch),
        throwsA(isA<LocalDataConflictException>()),
      );
      expect(ProposalDraftStore(tab()).load(scope), isNull);
    },
  );
  test('Old tabs cannot write or reset after profile rotation', () async {
    final old = tab(), current = tab();
    await current.reset();
    await watch(current).follow(true);
    await expectLater(
      watch(old, 2).follow(true),
      throwsA(isA<LocalDataResetException>()),
    );
    await expectLater(old.reset(), throwsA(isA<LocalDataResetException>()));
    expect(watch(tab()).state.following, isTrue);
    expect(watch(tab(), 2).state.following, isFalse);
  });
  test('Version 1 migrates without erasing entries', () async {
    disk.raw = jsonEncode({
      'version': 1,
      'epoch': 1,
      'namespace': 'legacy',
      'entries': {'x': 42},
    });
    await watch(tab()).follow(true);
    expect(tab().read('x'), 42);
    expect(tab().namespace, 'legacy');
    expect(jsonDecode(disk.raw!)['version'], 2);
  });
  test('Only explicit reconfirmation refreshes time', () async {
    var now = DateTime(2026, 1, 1);
    final s = WatchStore(tab(), 'demo', 'town', 'problem-1', clock: () => now);
    await s.observe(Observation.present);
    final first = now;
    now = now.add(const Duration(days: 1));
    await s.observe(Observation.present);
    expect(s.state.observedAt, first);
    await s.reconfirm(first);
    expect(s.state.observedAt, now);
    expect(s.state.reportAt, isNull);
    await expectLater(
      s.discardCorrupt(),
      throwsA(isA<LocalDataConflictException>()),
    );
  });
  testWidgets('Isolated damage, confirmation, contextual names', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = AppPrefs(await SharedPreferences.getInstance());
    addTearDown(prefs.dispose);
    final broken = WatchStore(
      prefs.localData,
      prefs.userId,
      'demo',
      'problem-1',
    );
    final valid = WatchStore(
      prefs.localData,
      prefs.userId,
      'demo',
      'problem-2',
    );
    await prefs.localData.mutate<void>(
      broken.key,
      (_) => const LocalDataMutation('broken', null),
    );
    await valid.follow(true);
    final response = MockGameRepository().listProblems('demo');
    await tester.pump(const Duration(seconds: 2));
    final problems = await response;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WatchPanel(prefs: prefs, problems: problems),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    const recover = 'Ripristina Buche in strada · Centro';
    await tap('Sentinella di zona');
    await tap(recover);
    await tap('Annulla');
    expect(find.text(recover), findsOneWidget);
    await tap(recover);
    await tap('Elimina dati del caso');
    expect(valid.state.following, isTrue);
    expect(broken.state.following, isFalse);
    await tap('Centro · Buche in strada');
    await tap('Quartiere Nord · Illuminazione scarsa');
    for (final name in [
      'Ancora presente, Buche in strada, Centro',
      'Ancora presente, Illuminazione scarsa, Quartiere Nord',
      'Segui, Buche in strada, Centro',
      'Simula un riscontro, Illuminazione scarsa, Quartiere Nord',
    ]) {
      expect(find.bySemanticsLabel(name), findsOneWidget);
    }
  });
}
