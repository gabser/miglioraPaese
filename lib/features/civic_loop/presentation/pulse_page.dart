import 'package:flutter/material.dart';

import '../../../core/persistence/local_data_store.dart';
import '../data/pulse_events.dart';
import '../data/pulse_store.dart';
import '../domain/pulse.dart';
import '../../game/domain/prediction_choice.dart';
import '../../game/domain/problem.dart';

ButtonStyle pulseAction(BuildContext context) =>
    OutlinedButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      minimumSize: const Size(48, 48),
      visualDensity: VisualDensity.standard,
    ).copyWith(
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(
                color: Theme.of(context).colorScheme.onSurface,
                width: 3,
              )
            : BorderSide(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );

class PulsePage extends StatefulWidget {
  const PulsePage(this.cases, {super.key, this.storage});
  final List<Problem> cases;
  final LocalDataStore? storage;
  @override
  State<PulsePage> createState() => _PulsePageState();
}

class _PulsePageState extends State<PulsePage> {
  String zone = 'Tutte', category = 'Tutte', period = 'Trimestre';
  static const months = ['Gennaio', 'Febbraio', 'Marzo'];
  Exercise exercise = Exercise();
  PulseStore? store;
  void Function()? stop;
  bool ready = false, busy = false, failed = false;
  bool invalidRecord = false;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    final storage = widget.storage;
    if (storage == null) {
      failed = true;
      return;
    }
    store = PulseStore(storage);
    storage.addListener(checkReset);
    stop = watchArchive(refresh);
    refresh();
  }

  void checkReset() {
    if (store!.storage.epoch != store!.epoch) invalidate();
  }

  void invalidate({bool invalid = false}) {
    generation++;
    setState(() {
      failed = true;
      invalidRecord = invalid;
      busy = false;
      ready = false;
      exercise = Exercise();
    });
  }

  void refresh() {
    if (!mounted || (failed && !invalidRecord)) return;
    update(store!.read());
  }

  Future<void> update(Future<Exercise> pending, {bool writing = false}) async {
    final ticket = ++generation;
    if (writing) setState(() => busy = true);
    try {
      final saved = await pending;
      if (!mounted || ticket != generation) return;
      setState(() {
        invalidRecord = false;
        failed = false;
        exercise = saved;
        ready = true;
        busy = false;
      });
    } on InvalidPulseRecord {
      if (mounted && ticket == generation) invalidate(invalid: true);
    } on Exception {
      if (mounted && ticket == generation) invalidate();
    }
  }

  @override
  void dispose() {
    stop?.call();
    widget.storage?.removeListener(checkReset);
    super.dispose();
  }

  Widget filter(
    String label,
    String value,
    List<String> items,
    ValueChanged<String> change,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.onSurface,
            width: 3,
          ),
        ),
      ),
      items: [
        for (final item in items)
          DropdownMenuItem(value: item, child: Text(item)),
      ],
      onChanged: (v) {
        if (v != null) setState(() => change(v));
      },
    ),
  );
  Widget heading(String text) => Semantics(
    container: true,
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
  String duration(double? value) => value == null
      ? 'n/d'
      : '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1).replaceAll(".", ",")} giorni';
  Widget summary(int month, Iterable<Fact> facts) {
    final m = Month(facts, DateTime.utc(2026, month));
    String ratio(int n, int d) => d == 0 ? 'n/d' : '$n su $d';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading(months[month - 1]),
            const Text('DEMO · Dati sintetici'),
            if (m.excluded > 0)
              Text(
                'Copertura parziale · storie escluse per date mancanti o ambigue: ${m.excluded}',
              ),
            Text('Nuovi problemi  ${m.added}'),
            Text(
              'Aperti a fine mese  ${ratio(m.opened, m.total)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Chiusure verificate  ${m.days.length}  ·  Riaperture  ${m.reopened}',
            ),
            Text(
              'Tempo mediano  ${m.median == null ? "n/d" : "${duration(m.median)} su ${m.days.length} ${m.days.length == 1 ? "verifica" : "verifiche"}"}',
            ),
            const Divider(),
            Text('Bisogni espressi fino a fine mese  ${m.needs}'),
            Text('Risposta dichiarata  ${ratio(m.replies, m.needs)}'),
            Text(
              'Attesa mediana della risposta  ${duration(m.responseMedian)}',
            ),
            Text('Soddisfazione confermata  ${ratio(m.satisfied, m.needs)}'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final series = selectSeries(zone, category);
    final facts = series.expand((s) => s.facts);
    final trend = [
      for (var i = 1; i <= 3; i++) Month(facts, DateTime.utc(2026, i)),
    ];
    String line(int Function(Month) metric) => trend.map(metric).join(' → ');
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('DEMO · Dati sintetici'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading('Il polso del paese'),
                  const Text(
                    'DEMO · Archivio sintetico al 31 marzo 2026',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const Text(
                    'Pochi casi, senza rappresentatività. Più segnalazioni possono indicare più partecipazione. I tuoi clic non cambiano questi numeri.',
                  ),
                  filter('Periodo', period, [
                    'Trimestre',
                    ...months,
                  ], (v) => period = v),
                  filter('Zona', zone, [
                    'Tutte',
                    ...archive.map((s) => s.zone),
                  ], (v) => zone = v),
                  filter('Categoria', category, [
                    'Tutte',
                    ...archive.map((s) => s.category),
                  ], (v) => category = v),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      series.isEmpty
                          ? 'Nessuna serie disponibile · n/d'
                          : period == 'Trimestre'
                          ? 'Da gennaio a marzo · $zone · $category\nAperti a fine mese  ${line((m) => m.opened)}\nBisogni con conferma  ${line((m) => m.satisfied)}'
                          : '$period · $zone · $category',
                    ),
                  ),
                  if (series.isNotEmpty) ...[
                    for (var i = 1; i <= 3; i++)
                      if (period == 'Trimestre' || period == months[i - 1])
                        summary(i, facts),
                    const Text(
                      'Aperti sul totale dei casi registrati fino a quel mese. Chiusure misurate dall’ultima apertura alla verifica. Attesa calcolata sui bisogni con risposta fino a quel mese. Un bisogno senza conferma resta incerto. n/d indica una base assente.',
                    ),
                    heading('Missioni Sentinella'),
                    const Text(
                      'Casi simili, separati dalla serie storica. I riscontri sono simulati. Le osservazioni dei cittadini non sono dichiarazioni ufficiali.',
                    ),
                    for (final p in widget.cases)
                      if (series.any((s) => s.related == p.id))
                        OutlinedButton(
                          style: pulseAction(context),
                          onPressed: () => Navigator.pop(context, p.id),
                          child: Text('Apri missione · ${p.title}'),
                        ),
                  ],
                  heading('Previsione facoltativa'),
                  const Text(
                    'Esercizio indipendente · 1 aprile 2026, ora simulata. Nel Quartiere Nord, una verifica indipendente confermerà tutti e tre i lampioni accesi entro 30 giorni (prima del 1 maggio UTC)?',
                  ),
                  const Text(
                    'Scelta unica in questo browser prima della verifica del 28 aprile UTC. Esito dal 1 maggio. Demo offline senza punti o premi. Il reset cancella anche la scelta e consente di ripetere la simulazione. Nessuna protezione antifrode.',
                  ),
                  if (invalidRecord) ...[
                    Semantics(
                      liveRegion: true,
                      child: const Text(
                        'Archivio non disponibile per questa previsione. La scelta salvata è illeggibile. Puoi azzerare solo questa prova e ripeterla. Gli altri dati restano invariati.',
                      ),
                    ),
                    OutlinedButton(
                      style: pulseAction(context),
                      onPressed: busy
                          ? null
                          : () => update(store!.resetInvalid(), writing: true),
                      child: const Text('Azzera solo questa previsione'),
                    ),
                  ] else if (failed)
                    const Text(
                      'Archivio non disponibile o azzerato. Ricarica la pagina.',
                    )
                  else if (!ready)
                    const Text('Lettura della scelta locale…')
                  else if (exercise.pick == null)
                    for (final yes in [true, false])
                      OutlinedButton(
                        style: pulseAction(context),
                        onPressed: busy
                            ? null
                            : () => update(store!.choose(yes), writing: true),
                        child: Text(yes ? 'Confermo sì' : 'Confermo no'),
                      )
                  else ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Scelta bloccata · ${exercise.pick!.choice == PredictionChoice.improve ? "Sì" : "No"}',
                      ),
                    ),
                    if (exercise.result == null)
                      OutlinedButton(
                        style: pulseAction(context),
                        onPressed: busy
                            ? null
                            : () => update(store!.reveal(), writing: true),
                        child: const Text('Simula il 1 maggio'),
                      )
                    else
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Verifica simulata del 28 aprile · tre lampioni accesi. ${exercise.match == true ? "Previsione corretta" : "Previsione errata"}',
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
