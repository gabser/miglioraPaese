import 'package:fanta_comune/core/config/app_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:fanta_comune/core/models/problem_key.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/core/theme/app_theme.dart';
import 'package:fanta_comune/features/civic_loop/data/civic_loop_store.dart';
import 'package:fanta_comune/features/game/data/game_repository.dart';
import 'package:fanta_comune/features/game/data/mock_game_repository.dart';
import 'package:fanta_comune/features/home/presentation/home_page.dart';
import 'package:fanta_comune/features/next_problems/data/mock_next_problems_repository.dart';

import '../../../helpers/test_app.dart';

void main() {
  testWidgets('F1 demo notice and example precede proposal', (t) async {
    await _pumpHome(t, city: 'Tuglie');
    final notice = find.textContaining('Demo · Usa un esempio inventato');
    expect(notice, findsOneWidget);
    expect(
      t.getBottomLeft(notice).dy,
      lessThan(t.getTopLeft(find.text('Proponi il primo tema')).dy),
    );
    expect(find.textContaining('esempio inventato'), findsWidgets);
    expect(find.textContaining('tema reale'), findsNothing);
    expect(find.textContaining('viene ricevuta'), findsNothing);
  });
  for (final name in [
    'Vedi temi proposti',
    'Mappa / Elenco di Tuglie',
    'Tabellone',
  ]) {
    testWidgets('Tuglie secondary action meets AA: $name', (t) async {
      await _pumpHome(t, city: 'Tuglie', mapEnabled: true);
      final label = find.text(name);
      final fg = DefaultTextStyle.of(t.element(label)).style.color!;
      final votes = t.widget<Text>(find.textContaining('I voti sostengono'));
      expect(fg, votes.style!.color);
    });
  }
  testWidgets('F2 votes meet AA across both gradient endpoints', (t) async {
    await _pumpHome(t, city: 'Tuglie');
    final label = find.textContaining('I voti sostengono');
    final fg = t.widget<Text>(label).style!.color!;
    final surface = Theme.of(t.element(label)).colorScheme.surface;
    final boxes = t.widgetList<DecoratedBox>(
      find.ancestor(of: label, matching: find.byType(DecoratedBox)),
    );
    final gradient = boxes
        .map((w) => w.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>()
        .first;
    for (final tint in gradient.colors) {
      final bg = Color.alphaBlend(tint, surface);
      expect(
        (bg.computeLuminance() + 0.05) / (fg.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
      );
    }
  });
  testWidgets('F3 municipality selector visible in active and inactive Home', (
    t,
  ) async {
    for (final city in ['Bologna', 'Tuglie']) {
      await _pumpHome(t, city: city);
      expect(find.text('Cambia Comune'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  for (final city in ['Pincara', 'Bologna']) {
    for (final size in [
      const Size(320, 640),
      const Size(390, 844),
      const Size(1440, 900),
    ]) {
      testWidgets(
        '$city home uses real local state without overflow at ${size.width}',
        (tester) async {
          await _pumpHome(tester, city: city, size: size, scale: 2);
          expect(find.text(city.toUpperCase()), findsOneWidget);
          if (city == 'Pincara') {
            expect(find.text('Gioca il turno'), findsNothing);
            expect(find.text('Proponi il primo tema'), findsOneWidget);
          } else {
            expect(find.text('Gioca il turno'), findsOneWidget);
            expect(find.textContaining('andamento del tema'), findsWidgets);
            expect(
              find.text('Punti maturati nel gioco delle previsioni'),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('town with a pending proposal explains collected signals', (
    tester,
  ) async {
    await _pumpHome(tester, city: 'Pincara', pending: true);
    expect(find.text('Primi segnali raccolti'), findsOneWidget);
    expect(find.textContaining('1 proposta locale'), findsOneWidget);
    expect(find.text('Gioca il turno'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required String city,
  Size size = const Size(390, 844),
  double scale = 1,
  bool pending = false,
  bool mapEnabled = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final prefs = await createTestPrefs({
    'municipality_id': 'comune:$city',
    'user_id': 'user:test',
  });
  final store = CivicLoopStore(currentUserId: prefs.userId);
  if (pending) {
    await MockNextProblemsRepository(
      currentUserId: prefs.userId,
      store: store,
    ).submitSuggestedProblem(
      municipalityId: 'comune:$city',
      title: 'Alberi da potare',
      description: 'Rami sul percorso',
      category: ProblemKey.green,
    );
  }
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        if (mapEnabled)
          Provider<AppConfig>.value(
            value: AppConfig.fromValues(tuglieMapEnabled: true),
          ),
        ChangeNotifierProvider<AppPrefs>.value(value: prefs),
        Provider<GameRepository>.value(
          value: MockGameRepository(civicLoopStore: store),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: HomePage()),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
