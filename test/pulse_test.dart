import 'package:flutter_test/flutter_test.dart';
import 'package:fanta_comune/features/civic_loop/domain/pulse.dart';
import 'package:fanta_comune/features/civic_loop/presentation/pulse_page.dart';
import 'package:flutter/material.dart';

void main() {
  final march = DateTime.utc(2026, 3);
  final facts = archive.expand((s) => s.facts);
  test('eventi duplicati e non ordinati', () {
    final m = Month([...facts, ...facts].reversed, march);
    expect(
      [m.total, m.added, m.opened, m.days.length, m.median],
      [6, 2, 3, 2, 16],
    );
  });
  test('riapertura e confine esclusivo', () {
    final m = Month(facts, DateTime.utc(2026, 2));
    expect([m.reopened, m.opened, m.total, m.days.length], [1, 3, 4, 1]);
  });
  test('filtro e arretrati', () {
    final m = Month(
      selectSeries('Centro', 'Strade').expand((s) => s.facts),
      march,
    );
    expect(
      [m.total, m.opened, m.needs, m.replies, m.satisfied],
      [3, 2, 1, 1, 0],
    );
    expect(selectSeries('Centro', 'Luci'), isEmpty);
  });
  test('nessuna data ricostruita', () {
    final m = Month([
      (id: 'X', kind: StepKind.opened, at: null),
      fact('X', StepKind.verified, 3, 4),
    ], march);
    expect(m.median, isNull);
    expect(m.total, 0);
  });
  test('conferme distinte dalle risposte', () {
    final m = Month(facts, march);
    expect([m.needs, m.replies, m.satisfied], [3, 2, 1]);
  });
  test('scelta bloccata anche dopo esito', () {
    final e = Exercise();
    expect(e.choose(true, Exercise.start), isTrue);
    expect(e.choose(false, Exercise.start), isFalse);
    e.resolve(Finding.verified, Exercise.start);
    expect(e.result, isNull);
    e.resolve(Finding.verified, Exercise.deadline);
    e.resolve(Finding.unchanged, Exercise.deadline);
    expect(e.match, isTrue);
    expect(e.choose(false, Exercise.start), isFalse);
  });
  test('scadenza e rollback', () {
    final e = Exercise();
    expect(e.choose(true, Exercise.deadline), isFalse);
    expect(e.choose(false, Exercise.start), isFalse);
  });
  test('attesa sulla prima risposta, senza duplicati', () {
    final m = Month([...facts, ...facts], march);
    expect(m.responseMedian, 12.5);
    expect(Month(facts, DateTime.utc(2026, 1)).responseMedian, isNull);
  });
  test('esiti esclusi', () {
    for (final value in [
      Finding.unknown,
      Finding.cancelled,
      Finding.disputed,
    ]) {
      final e = Exercise()
        ..choose(false, Exercise.start)
        ..resolve(value, Exercise.deadline);
      expect(e.match, isNull);
    }
  });
  testWidgets('320 px e denominatore assente', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PulsePage([])));
    await tester.tap(find.text('Tutte').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zona Mercato').last);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('Aperti a fine mese. Gennaio n/d')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Copertura, campione vuoto e avviso persistente', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PulsePage([])));
    expect(find.text('3 su 6'), findsWidgets);
    expect(find.text('1 su 3'), findsWidgets);
    expect(find.text('Senza conferma · esito incerto'), findsOneWidget);
    await tester.tap(find.text('Tutte').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Centro').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutte').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Luci').last);
    await tester.pumpAndSettle();
    expect(find.text('Nessuna serie disponibile · n/d'), findsOneWidget);
    expect(find.text('Problemi aperti'), findsNothing);
    await tester.ensureVisible(find.text('Previsione facoltativa'));
    expect(find.text('DEMO · Dati sintetici').hitTestable(), findsOneWidget);
  });
  testWidgets('320 px e testo al 200%', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: PulsePage([]),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
