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
  for (final following in [true, false]) {
    test(
      'Concurrent first simulation is idempotent, following $following',
      () async {
        await init();
        var calls = 0;
        final store = WatchStore(
          prefs.localData,
          prefs.userId,
          'demo',
          'problem-1',
          clock: () => DateTime.utc(2026, 1, 1, 0, 0, ++calls),
        );
        if (following) await store.follow(true);
        expect(store.state.reportAt, isNull);
        await Future.wait([store.simulateReport(), store.simulateReport()]);
        expect(calls, 1);
        expect(
          store.state.reportAt!.toUtc(),
          DateTime.utc(2026, 1, 1, 0, 0, 1),
        );
        expect(store.state.following, following);
        expect(store.state.unread, following);
        await store.follow(false);
        await store.follow(true);
        expect(store.state.unread, following);
        await store.markRead();
        await store.simulateReport();
        expect(calls, 1);
        expect(store.state.unread, isFalse);
      },
    );
  }

  test('A local observation never authorizes its own report', () async {
    await init();
    final store = WatchStore(
      prefs.localData,
      prefs.userId,
      'demo',
      'problem-1',
    );
    await store.observe(Observation.changed);
    expect(store.state.reportAt, isNull);
    await store.simulateReport();
    expect(store.state.reportAt, isNotNull);
    expect(store.state.following, isFalse);
    expect(store.state.unread, isFalse);
    await store.follow(true);
    expect(store.state.unread, isFalse);
    expect(store.state.read, isTrue);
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

  testWidgets(
    'Optional observation, local summary and independent simulation',
    (tester) async {
      await init();
      final request = MockGameRepository().listProblems('demo');
      await tester.pump(const Duration(seconds: 2));
      final problems = await request;
      Future<void> open() async {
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
      }

      Future<void> tap(String label) async {
        final target = find.text(label).first;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await open();
      await tap('Sentinella di zona');
      expect(find.textContaining('circa 2 minuti'), findsOneWidget);
      await tap('Centro · Buche in strada');
      expect(find.textContaining('Osservazione facoltativa'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Simula un riscontro')).dy,
        greaterThan(tester.getBottomLeft(find.text('Non verificabile')).dy),
      );
      await tap('Situazione cambiata');
      expect(find.textContaining('Dopo ·'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open();
      await tap('Sentinella di zona');
      expect(
        find.text('Osservazione locale · Situazione cambiata'),
        findsOneWidget,
      );
      await tap('Quartiere Nord · Illuminazione scarsa');
      await tap('Simula un riscontro');
      expect(find.text(demoReports['problem-2']!), findsOneWidget);
      expect(find.text('Segui'), findsOneWidget);
      expect(find.textContaining('Seguiti:'), findsNothing);
      expect(find.text('Riconferma adesso'), findsNothing);
      await tap('Segui');
      expect(find.text('Seguiti: 1 · Novità da leggere: 0'), findsOneWidget);
      expect(find.text('Segna come letto'), findsNothing);
    },
  );

  testWidgets('Home actions reflow and cases keep their insets', (
    tester,
  ) async {
    await init();
    final pending = MockGameRepository().listProblems('demo');
    await tester.pump(const Duration(seconds: 2));
    final problems = await pending;
    for (final scale in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(
                size: const Size(800, 600),
                textScaler: TextScaler.linear(scale),
              ),
              child: SingleChildScrollView(
                child: WatchPanel(prefs: prefs, problems: problems),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Rect button(String name) => tester.getRect(
        find.ancestor(
          of: find.text(name),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      final guide = button('Ho visto un problema');
      final pulse = button('Il polso del paese');
      expect(pulse.height, greaterThanOrEqualTo(48));
      expect(guide.height, greaterThanOrEqualTo(48));
      if (scale == 1) {
        expect(pulse.left - guide.right, greaterThanOrEqualTo(24));
        expect(pulse.top, guide.top);
      } else {
        expect(pulse.top, greaterThan(guide.bottom));
      }
      final title = find.text('Sentinella di zona');
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      final intro = find.textContaining('circa 2 minuti');
      expect(tester.getTopLeft(intro).dx, greaterThanOrEqualTo(guide.left + 8));
      expect(
        tester.getTopLeft(find.text('Centro · Buche in strada')).dy -
            tester.getBottomLeft(intro).dy,
        greaterThanOrEqualTo(20),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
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
    await tap('Sentinella di zona');
    await tap('Centro · Buche in strada');
    expect(find.textContaining('senza transenne'), findsOneWidget);
    expect(find.textContaining('Dopo ·'), findsNothing);
    await tap('Segui');
    expect(find.textContaining('Osserva la scena'), findsOneWidget);
    await tap('Ancora presente');
    expect(find.textContaining('Non verificata.'), findsOneWidget);
    expect(find.textContaining('Osservazione salvata'), findsOneWidget);
    await tap('Simula un riscontro');
    await tester.pumpWidget(const SizedBox());
    await open();
    await tap('Sentinella di zona');
    expect(find.text('Nuovo riscontro demo'), findsOneWidget);
    await tap('Centro · Buche in strada');
    expect(find.text(demoReports['problem-1']!), findsOneWidget);
    expect(find.text('Prima · Demo'), findsOneWidget);
    expect(find.textContaining('Dopo · Verifica simulata'), findsOneWidget);
    expect(find.textContaining('Non verificata.'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tap('Segna come letto');
    expect(find.textContaining('Rivedi il confronto'), findsOneWidget);
    expect(find.text('Seguiti: 1 · Novità da leggere: 0'), findsOneWidget);
    await tap('Non seguire più');
    expect(find.text('Segui'), findsOneWidget);
  });
}
