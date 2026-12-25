import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/features/civic_loop/data/watch_store.dart';
import 'package:fanta_comune/features/civic_loop/presentation/watch_panel.dart';
import 'package:fanta_comune/features/game/data/mock_game_repository.dart';
import 'package:fanta_comune/core/persistence/local_data_store.dart';

void main() {
  late AppPrefs prefs;
  Future<void> init() async {
    SharedPreferences.setMockInitialValues({});
    prefs = AppPrefs(await SharedPreferences.getInstance());
  }

  tearDown(() => prefs.dispose());
  test('A local observation never authorizes its own report', () async {
    await init();
    final store = WatchStore(
      prefs.localData,
      prefs.userId,
      'demo',
      'problem-1',
    );
    await store.observe(Observation.changed);
    await store.simulateReport();
    expect(store.state.reportAt, isNull);
    await store.follow(true);
    await Future.wait([store.simulateReport(), store.simulateReport()]);
    expect(store.state.unread, isTrue);
    final stamp = store.state.reportAt;
    await store.markRead();
    await store.simulateReport();
    await store.observe(Observation.unsure);
    expect(store.state.reportAt, stamp);
    expect(store.state.unread, isFalse);
    final restored = AppPrefs(await SharedPreferences.getInstance());
    addTearDown(restored.dispose);
    WatchState read(String user, String town) =>
        WatchStore(restored.localData, user, town, 'problem-1').state;
    expect(read(prefs.userId, 'demo').read, isTrue);
    expect(read('other', 'demo').following, isFalse);
    expect(read(prefs.userId, 'another').following, isFalse);
    await prefs.localData.reset();
    expect(store.state.following, isFalse);
    await expectLater(
      store.follow(true),
      throwsA(isA<LocalDataResetException>()),
    );
  });

  testWidgets('Narrow screen: follow, contribute, return, read, unfollow', (
    tester,
  ) async {
    await init();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = MockGameRepository();
    final response = repo.listProblems('demo');
    await tester.pump(const Duration(seconds: 2));
    final problems = await response;
    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SingleChildScrollView(
                child: WatchPanel(prefs: prefs, problems: problems),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(String text) async {
      final target = find.text(text).first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open();
    await tap('Centro · Buche in strada');
    await tap('Segui');
    await tap('Ancora presente');
    expect(find.textContaining('Non verificata.'), findsOneWidget);
    await tap('Simula un riscontro');
    await tester.pumpWidget(const SizedBox());
    await open();
    expect(find.text('Nuovo riscontro demo'), findsOneWidget);
    await tap('Centro · Buche in strada');
    expect(find.text(demoReports['problem-1']!), findsOneWidget);
    await tap('Segna come letto');
    expect(find.text('Seguiti: 1 · Novità da leggere: 0'), findsOneWidget);
    await tap('Non seguire più');
    expect(find.text('Segui'), findsOneWidget);
  });
}
