import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:flutter/material.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/core/theme/app_icons.dart';
import 'package:fanta_comune/core/theme/app_tokens.dart';
import 'package:fanta_comune/core/widgets/fc_widgets.dart';
import 'package:fanta_comune/features/civic_loop/data/watch_store.dart';
import 'package:fanta_comune/features/game/domain/problem.dart';

import '../domain/pulse.dart';
import 'pulse_page.dart';
import 'field_guide.dart';

class WatchPanel extends StatefulWidget {
  const WatchPanel({
    super.key,
    required this.prefs,
    required this.problems,
    this.initiallyExpanded = false,
  });
  final bool initiallyExpanded;
  final AppPrefs prefs;
  final List<Problem> problems;

  @override
  State<WatchPanel> createState() => _PanelState();
}

class _PanelState extends State<WatchPanel> {
  static final String _pulsePreview = () {
    final facts = archive.expand((s) => s.facts);
    String open(int month) {
      final snapshot = Month(facts, DateTime.utc(2026, month));
      return snapshot.total == 0
          ? 'n/d'
          : '${snapshot.opened} su ${snapshot.total}';
    }

    return 'Problemi aperti · Demo 2026\nFebbraio ${open(2)} · Marzo ${open(3)}';
  }();

  final missions = ExpansibleController();
  @override
  void dispose() {
    missions.dispose();
    super.dispose();
  }

  final anchors = <String, GlobalKey<_CaseTileState>>{};
  Object? scope;

  @override
  Widget build(BuildContext context) {
    final prefs = widget.prefs, problems = widget.problems;
    final cases = problems.where((p) => demoReports.containsKey(p.id)).toList();
    if (cases.isEmpty) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: prefs.localData,
      builder: (context, _) {
        if (prefs.localData.resetting) return const SizedBox.shrink();
        final stores = {
          for (final p in cases)
            p.id: WatchStore(
              prefs.localData,
              prefs.userId,
              prefs.municipalityId ?? 'demo',
              p.id,
            ),
        };
        final generation = (stores.values.first.key, stores.values.first.epoch);
        if (scope != generation) {
          anchors.clear();
          scope = generation;
        }
        final states = <String, WatchState>{};
        try {
          for (final entry in stores.entries) {
            final raw = prefs.localData.read(entry.value.key);
            try {
              states[entry.key] = WatchState.decode(raw);
            } on LocalDataCorruptException {
              // Only this record is unavailable. Root errors stay outside.
              continue;
            }
          }
        } on Exception {
          return const Text(
            'Dati sentinella non disponibili. Riprova dalla home.',
          );
        }
        final followed = states.values.where((s) => s.following).length;
        final unread = states.values.where((s) => s.unread).length;
        final theme = Theme.of(context);
        final hint = theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.45,
        );
        final wide = MediaQuery.sizeOf(context).width >= 600;
        Widget actionGroup(Widget button, String caption) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            button,
            const SizedBox(height: 8),
            Text(caption, style: hint),
          ],
        );
        final guide = actionGroup(
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 52),
              visualDensity: VisualDensity.standard,
              backgroundColor: const Color(0xff193c95),
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Ho visto un problema'),
            onPressed: () => FieldGuide.open(context),
          ),
          'In tre passi, distingui una risposta da una soluzione verificata.',
        );
        final pulse = actionGroup(
          OutlinedButton.icon(
            style: pulseAction(
              context,
            ).copyWith(minimumSize: const WidgetStatePropertyAll(Size(48, 52))),
            icon: const Icon(Icons.insights),
            label: const Text('Il polso del paese'),
            onPressed: () async {
              final id = await Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => PulsePage(
                    cases.where((p) => states.containsKey(p.id)).toList(),
                    storage: prefs.localData,
                    municipalityId: prefs.municipalityId,
                  ),
                ),
              );
              if (!mounted || id == null) return;
              if (scope != generation) return;
              missions.expand();
              final key = anchors[id];
              key?.currentState?.controller.expand();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                final anchor = key?.currentContext;
                if (anchor != null && anchor.mounted) {
                  Scrollable.ensureVisible(anchor, alignment: 0.12);
                }
              });
            },
          ),
          _pulsePreview,
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: AppTokens.s16),
          child: FcPanel(
            padding: EdgeInsets.all(wide ? 28 : 16),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Cosa vuoi fare?',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Demo · Esempi inventati, senza invio al Comune',
                    style: hint,
                  ),
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scale =
                          MediaQuery.textScalerOf(context).scale(16) / 16;
                      if (constraints.maxWidth >= 560 * scale.clamp(1, 2)) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: guide),
                            const SizedBox(width: 24),
                            Expanded(child: pulse),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [guide, const SizedBox(height: 20), pulse],
                      );
                    },
                  ),
                  const Divider(height: 32),
                  ExpansionTile(
                    controller: missions,
                    maintainState: true,
                    initiallyExpanded: widget.initiallyExpanded,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      'Sentinella di zona',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: followed == 0
                        ? null
                        : Semantics(
                            liveRegion: true,
                            child: Text(
                              'Seguiti: $followed · Novità da leggere: $unread',
                            ),
                          ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 20),
                        child: Text(
                          'Demo locale · Missione di circa 2 minuti. Confronta le scene di un caso inventato. Scegli «Segui» per ritrovarlo su questo dispositivo. Nessun punto in classifica.',
                          style: hint,
                        ),
                      ),
                      for (final p in cases) ...[
                        const Divider(height: 1),
                        if (!states.containsKey(p.id))
                          _Recovery(problem: p, store: stores[p.id]!)
                        else
                          _CaseTile(
                            key: anchors.putIfAbsent(
                              p.id,
                              () => GlobalKey<_CaseTileState>(),
                            ),
                            problem: p,
                            store: stores[p.id]!,
                            state: states[p.id]!,
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Recovery extends StatelessWidget {
  const _Recovery({required this.problem, required this.store});
  final Problem problem;
  final WatchStore store;

  @override
  Widget build(BuildContext context) {
    final name = '${problem.title} · ${problem.zoneName}';
    return Column(
      children: [
        Text(
          'Dati locali non leggibili per $name. Gli altri casi restano disponibili.',
        ),
        TextButton(
          onPressed: () async {
            final yes = await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: Text('Ripristinare $name?'),
                content: const Text(
                  'Eliminerai solo i dati locali danneggiati di questo caso, compresi osservazione e riscontro.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: const Text('Annulla'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: const Text('Elimina dati del caso'),
                  ),
                ],
              ),
            );
            if (yes != true || !context.mounted) return;
            try {
              await store.discardCorrupt();
            } on Exception {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Ripristino non riuscito. Ricarica la pagina.',
                    ),
                  ),
                );
              }
            }
          },
          child: Text('Ripristina $name'),
        ),
      ],
    );
  }
}

class _CaseTile extends StatefulWidget {
  const _CaseTile({
    super.key,
    required this.problem,
    required this.store,
    required this.state,
  });
  final Problem problem;
  final WatchStore store;
  final WatchState state;
  @override
  State<_CaseTile> createState() => _CaseTileState();
}

class _CaseTileState extends State<_CaseTile> {
  final controller = ExpansibleController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  bool busy = false;
  String? error;

  Future<void> save(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on LocalDataConflictException {
      error = 'Questo caso è cambiato in un’altra scheda. Ricarica la pagina prima di riprovare.';
    } on LocalDataResetException {
      error = 'Dati locali azzerati. Ricarica la pagina.';
    } on Exception {
      error = 'Salvataggio non riuscito. Riprova.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String stamp(DateTime value) {
    final locale = MaterialLocalizations.of(context);
    return '${locale.formatShortDate(value)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(value), alwaysUse24HourFormat: true)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final p = widget.problem;
    final store = widget.store;
    final theme = Theme.of(context);
    Text action(String label) =>
        Text(label, semanticsLabel: '$label, ${p.title}, ${p.zoneName}');
    final scene = switch (p.id) {
      'problem-1' => 'Nella scena la buca è aperta, senza transenne.',
      'problem-2' => 'Nella scena tre lampioni sono spenti.',
      'problem-3' =>
        'Nella scena i cassonetti sono pieni e ci sono sacchi a terra.',
      _ => p.title,
    };
    return ExpansionTile(
      controller: controller,
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(vertical: 12),
      minTileHeight: 56,
      childrenPadding: const EdgeInsets.only(top: 12, bottom: 20),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: Icon(
        AppIcons.forProblemKey(p.key),
        color: theme.colorScheme.primary,
      ),
      title: Text(
        '${p.zoneName} · ${p.title}',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        s.unread
            ? 'Nuovo riscontro demo'
            : s.following
            ? s.read
                  ? 'Riscontro letto · Rivedi il confronto'
                  : s.observation == null
                  ? 'Seguito · Osserva la scena demo'
                  : 'Osservazione salvata · Simula un riscontro'
            : s.observation != null
            ? 'Osservazione locale · ${s.observation!.label}'
            : s.reportAt != null
            ? 'Rivedi il confronto demo'
            : 'Apri la scheda',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
      children: [
        Text(
          s.reportAt == null ? 'Scena iniziale · Demo' : 'Prima · Demo',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(scene),
        const SizedBox(height: AppTokens.s8),
        Wrap(
          spacing: AppTokens.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                visualDensity: VisualDensity.standard,
              ),
              onPressed: busy
                  ? null
                  : () => save(() => store.follow(!s.following)),
              icon: Icon(s.following ? Icons.bookmark : Icons.bookmark_outline),
              label: action(s.following ? 'Non seguire più' : 'Segui'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.s8),
        const Divider(height: 32),
        Text(
          'La situazione è cambiata rispetto alla scena iniziale?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Osservazione facoltativa. Immagina un secondo passaggio sul posto. Se mancano indizi, scegli «Non verificabile». La scelta sostituisce la precedente su questo dispositivo.',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: AppTokens.s8,
          runSpacing: 8,
          children: [
            for (final value in Observation.values)
              Semantics(
                selected: s.observation == value,
                child: OutlinedButton.icon(
                  style: pulseAction(context),
                  icon: Icon(
                    s.observation == value
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                  ),
                  label: action(value.label),
                  onPressed: busy
                      ? null
                      : () => save(() => store.observe(value)),
                ),
              ),
          ],
        ),
        if (s.observation != null)
          Semantics(
            liveRegion: true,
            child: Text(
              'Osservazione locale · ${stamp(s.observedAt!)} · ${s.observation!.label}. Non verificata.',
            ),
          ),
        if (s.observedAt != null)
          TextButton(
            onPressed: busy
                ? null
                : () => save(() => store.reconfirm(s.observedAt!)),
            child: action('Riconferma adesso'),
          ),
        const Divider(height: 32),
        if (s.reportAt != null) ...[
          Text(
            'Dopo · Verifica simulata · ${stamp(s.reportAt!)}',
            style: theme.textTheme.titleMedium,
          ),
          Text(demoReports[p.id]!),
          const Text(
            'Fonte di esempio: sopralluogo del gruppo di zona. Nessuna conferma ufficiale.',
          ),
          if (s.unread)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy ? null : () => save(store.markRead),
                child: action('Segna come letto'),
              ),
            ),
        ] else ...[
          const Text(
            'Puoi saltare l’osservazione. Il riscontro demo è indipendente dalla tua scelta.',
          ),
          TextButton(
            onPressed: busy ? null : () => save(store.simulateReport),
            child: action('Simula un riscontro'),
          ),
        ],
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
