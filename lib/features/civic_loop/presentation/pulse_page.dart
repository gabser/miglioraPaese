import 'local_context_line.dart';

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
  const PulsePage(this.cases, {super.key, this.storage, this.municipalityId});
  final List<Problem> cases;
  final String? municipalityId;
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
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );
  static const blue = Color(0xff1f2de6), teal = Color(0xff006451);
  String ratio(int n, int d) => d == 0 ? 'n/d' : '$n su $d';

  Widget flow(List<Widget> children, double minWidth) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      if (c.maxWidth < minWidth * scale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: children,
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [for (final child in children) Expanded(child: child)],
      );
    },
  );

  Widget lead(List<Month> data, int end) {
    final m = data[end];
    Widget figure(
      String label,
      int n,
      int total,
      Color color,
      int Function(Month) value,
      int Function(Month) base,
    ) {
      final series = [
        for (final item in data.take(end + 1))
          base(item) == 0 ? 'n/d' : '${value(item)}',
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xff111827),
            ),
          ),
          Text(
            ratio(n, total),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 36,
              height: 1.25,
              color: color,
            ),
          ),
          if (end > 0)
            Text(
              [
                for (var i = 0; i < series.length; i++)
                  '${months[i].substring(0, 3)} ${series[i]}',
              ].join('   →   '),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xff344155),
              ),
            ),
        ],
      );
    }

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(width: 4, color: blue)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              [
                'Fine ${months[end].toLowerCase()} 2026',
                if (zone != 'Tutte') zone,
                if (category != 'Tutte') category,
              ].join(' · '),
              style: const TextStyle(
                color: Color(0xff344155),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            flow([
              figure(
                'Problemi aperti',
                m.opened,
                m.total,
                blue,
                (x) => x.opened,
                (x) => x.total,
              ),
              figure(
                'Bisogni soddisfatti',
                m.satisfied,
                m.needs,
                teal,
                (x) => x.satisfied,
                (x) => x.needs,
              ),
            ], 440),
          ],
        ),
      ),
    );
  }

  Widget comparison(List<Month> data, List<int> indices, bool needs) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final accent = Theme.of(context).brightness == Brightness.dark
        ? ink
        : needs
        ? teal
        : blue;
    Widget row(
      String name,
      String Function(Month) get, {
      int Function(Month)? count,
    }) {
      final values = [for (final i in indices) get(data[i])];
      return Semantics(
        label:
            '$name. ${[for (final i in indices) "${months[i]} ${get(data[i])}"].join(", ")}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name,
                style: TextStyle(color: ink, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              LayoutBuilder(
                builder: (context, box) => Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (var j = 0; j < indices.length; j++)
                      Builder(
                        builder: (context) {
                          final value = values[j];
                          final i = indices[j];
                          return SizedBox(
                            width: indices.length == 1
                                ? box.maxWidth
                                : ((box.maxWidth - 20) / 3).clamp(
                                    80 *
                                        MediaQuery.textScalerOf(context)
                                            .scale(14) /
                                        14,
                                    double.infinity,
                                  ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  months[i].substring(0, 3),
                                  style: TextStyle(color: ink, fontSize: 14),
                                ),
                                Text(
                                  value,
                                  style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18,
                                  ),
                                ),
                                if (count != null && value != 'n/d')
                                  LinearProgressIndicator(
                                    value:
                                        count(data[i]) /
                                        (needs ? data[i].needs : data[i].total),
                                    color: accent,
                                    backgroundColor: ink.withValues(
                                      alpha: 0.14,
                                    ),
                                    minHeight: 5,
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    String duration(double? n) => n == null
        ? 'n/d'
        : '${n.toStringAsFixed(n % 1 == 0 ? 0 : 1).replaceAll(".", ",")} g';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(needs ? 'Bisogni' : 'Problemi'),
        Text(
          needs
              ? 'Totali fino a fine mese. Le barre indicano la quota dei bisogni espressi.'
              : 'La barra indica quanti casi registrati restano aperti. Gli altri conteggi riguardano il singolo mese.',
        ),
        const Divider(),
        if (needs) ...[
          row(
            'Risposta dichiarata',
            (m) => ratio(m.replies, m.needs),
            count: (m) => m.replies,
          ),
          row(
            'Soddisfazione confermata',
            (m) => ratio(m.satisfied, m.needs),
            count: (m) => m.satisfied,
          ),
          row(
            'Senza conferma · esito incerto',
            (m) => m.needs == 0 ? 'n/d' : '${m.needs - m.satisfied}',
          ),
          row(
            'Attesa mediana della risposta in giorni',
            (m) => duration(m.responseMedian),
          ),
        ] else ...[
          row(
            'Aperti a fine mese',
            (m) => ratio(m.opened, m.total),
            count: (m) => m.opened,
          ),
          row('Nuovi problemi', (m) => '${m.added}'),
          row('Chiusure verificate', (m) => '${m.days.length}'),
          row('Riaperture', (m) => '${m.reopened}'),
          row(
            'Tempo mediano alla verifica in giorni',
            (m) => duration(m.median),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final series = selectSeries(zone, category);
    final facts = series.expand((s) => s.facts);
    final trend = [
      for (var i = 1; i <= 3; i++) Month(facts, DateTime.utc(2026, i)),
    ];
    final indices = [
      for (int i = 0; i < 3; i++)
        if (period == 'Trimestre' || period == months[i]) i,
    ];
    final filters = [
      filter('Periodo', period, ['Trimestre', ...months], (v) => period = v),
      filter('Zona', zone, [
        'Tutte',
        ...archive.map((s) => s.zone),
      ], (v) => zone = v),
      filter('Categoria', category, [
        'Tutte',
        ...archive.map((s) => s.category),
      ], (v) => category = v),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(0xff162965),
              borderRadius: BorderRadius.all(Radius.circular(6)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                'DEMO · Dati sintetici',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Il polso del paese',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.7,
                          ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LocalContextLine(widget.municipalityId),
                  if (series.isEmpty)
                    Semantics(
                      liveRegion: true,
                      child: const Text('Nessuna serie disponibile · n/d'),
                    )
                  else
                    lead(trend, indices.last),
                  const SizedBox(height: 12),
                  const Text(
                    'Più segnalazioni possono indicare più partecipazione. Il campione è piccolo e non rappresentativo.',
                  ),
                  const SizedBox(height: 14),
                  flow(filters, 630),
                  if (series.isNotEmpty) ...[
                    flow([
                      comparison(trend, indices, false),
                      comparison(trend, indices, true),
                    ], 680),
                    heading('Fonte e copertura'),
                    Text(
                      'Archivio sintetico al 31 marzo 2026 · ${series.length} serie su ${archive.length}. Le tue azioni non cambiano la serie storica.',
                    ),
                    for (final item in series)
                      Text('${item.category} · ${item.zone}'),
                    for (final i in indices)
                      if (trend[i].excluded > 0)
                        Text(
                          '${months[i]} · Copertura parziale · storie escluse per date mancanti o ambigue: ${trend[i].excluded}',
                        ),
                    const SizedBox(height: 10),
                    const Text(
                      'Le chiusure contano solo dopo la verifica. La serie non distingue chi ha verificato e non registra le sole dichiarazioni di chiusura. Per i bisogni, una risposta dichiarata non prova la soddisfazione.',
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Il tempo di chiusura parte dall’ultima apertura. L’attesa considera solo i bisogni con risposta. n/d indica una base assente.',
                    ),
                    heading('Missioni Sentinella'),
                    const Text(
                      'Casi simili, separati dalla serie storica. I riscontri sono simulati. Le osservazioni dei cittadini non sono dichiarazioni ufficiali.',
                    ),
                    const SizedBox(height: 12),
                    for (final p in widget.cases)
                      if (series.any((s) => s.related == p.id))
                        OutlinedButton(
                          style: pulseAction(context),
                          onPressed: () => Navigator.pop(context, p.id),
                          child: Text('Apri missione · ${p.title}'),
                        ),
                  ],
                  const SizedBox(height: 24),
                  const Divider(thickness: 2),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      heading('Previsione facoltativa'),
                      const Text(
                        'Esercizio indipendente · 1 aprile 2026, ora simulata. Nel Quartiere Nord, una verifica indipendente confermerà tutti e tre i lampioni accesi entro 30 giorni (prima del 1 maggio UTC)?',
                      ),
                      const Text(
                        'Scelta unica in questo browser prima della verifica del 28 aprile UTC. Esito dal 1 maggio. Demo offline senza punti o premi. Il reset cancella anche la scelta e consente di ripetere la simulazione. Nessuna protezione antifrode.',
                        style: TextStyle(fontSize: 15, height: 1.45),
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
                              : () => update(
                                  store!.resetInvalid(),
                                  writing: true,
                                ),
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
                                : () =>
                                      update(store!.choose(yes), writing: true),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
