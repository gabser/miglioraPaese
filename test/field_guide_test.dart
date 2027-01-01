import 'package:fanta_comune/core/theme/app_theme.dart';
import 'package:fanta_comune/features/civic_loop/presentation/field_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Guide step contrast on the app scaffold meets WCAG AA', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const FieldGuide()),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Lampione spento'));
    await t.pumpAndSettle();
    final step = find.text('Passo 1 di 3 · Lampione spento');
    final context = t.element(step);
    final scaffold = Scaffold.of(context).widget;
    final bg =
        scaffold.backgroundColor ?? Theme.of(context).scaffoldBackgroundColor;
    final fg = t.widget<Text>(step).style!.color!;
    final ratio =
        (bg.computeLuminance() + 0.05) / (fg.computeLuminance() + 0.05);
    expect(ratio, greaterThanOrEqualTo(4.5), reason: '$fg on $bg');
  });

  test('An outcome requires a valid history choice, never a URL choice', () {
    final uri = Uri.parse('/home/guide?case=bus&step=4');
    for (final invalid in [null, -1, 3, '1', true]) {
      expect(
        FieldGuide.redirect(uri, {'choice': invalid}),
        '/home/guide?case=bus&step=3',
      );
    }
    for (final valid in [0, 1, 2]) {
      expect(FieldGuide.redirect(uri, {'choice': valid}), isNull);
    }
    expect(
      FieldGuide.redirect(Uri.parse('$uri&choice=1'), null),
      '/home/guide?case=bus&step=3',
    );
  });
  test('Incomplete or ambiguous links normalize once', () {
    for (final entry in {
      '?case=lamp&case=bus&step=1': '',
      '?case=ghost': '',
      '?step=4': '',
      '?case=lamp': '?case=lamp&step=1',
      '?case=lamp&step=2&step=4': '?case=lamp&step=1',
      '?case=lamp&step=-1': '?case=lamp&step=1',
      '?case=lamp&step=99': '?case=lamp&step=1',
      '?case=lamp&step=2&choice=0': '?case=lamp&step=2',
    }.entries) {
      final redirect = FieldGuide.redirect(
        Uri.parse('/home/guide${entry.key}'),
        null,
      );
      expect(redirect, '/home/guide${entry.value}');
      expect(FieldGuide.redirect(Uri.parse(redirect!), null), isNull);
    }
  });

  for (final scene in [
    'Lampione spento',
    'Buca in strada',
    'Marciapiede bloccato',
    'Rifiuti abbandonati',
    'Corsa mancante',
  ]) {
    testWidgets('Percorso facoltativo · $scene', (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: const TextScaler.linear(2)),
                      child: const FieldGuide(),
                    ),
                  ),
                ),
                child: const Text('Apri'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String name) async {
        final target = find.text(name);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await tap('Apri');
      await tap(scene);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Guide heading');
      expect(find.text('DEMO'), findsOneWidget);
      await tap('Controlla i casi esistenti');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Guide heading');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Osserva in sicurezza'), findsOneWidget);
      await tap('Controlla i casi esistenti');
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Guide heading');
      await tap('Simula la risposta');
      for (final outcome in [
        'Soluzione verificata',
        'Non posso verificare',
        'Il problema resta',
      ]) {
        await tap(outcome);
        expect(find.textContaining('Nessun invio al Comune'), findsOneWidget);
        expect(find.textContaining('non viene salvato'), findsOneWidget);
        expect(find.textContaining('Sentinella di zona'), findsOneWidget);
        expect(find.textContaining('altri casi inventati'), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
      }
      await tap('Esci');
      await tap('Apri');
      expect(find.text('Quale problema hai visto?'), findsOneWidget);
      expect(find.byType(EditableText), findsNothing);
    });
  }
}
