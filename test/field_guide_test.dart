import 'package:fanta_comune/features/civic_loop/presentation/field_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
