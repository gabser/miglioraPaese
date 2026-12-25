import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:flutter/material.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/core/theme/app_icons.dart';
import 'package:fanta_comune/core/theme/app_tokens.dart';
import 'package:fanta_comune/core/widgets/fc_widgets.dart';
import 'package:fanta_comune/features/civic_loop/data/watch_store.dart';
import 'package:fanta_comune/features/game/domain/problem.dart';

class WatchPanel extends StatelessWidget {
  const WatchPanel({super.key, required this.prefs, required this.problems});
  final AppPrefs prefs;
  final List<Problem> problems;

  @override
  Widget build(BuildContext context) {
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
        return Padding(
          padding: const EdgeInsets.only(bottom: AppTokens.s16),
          child: FcPanel(
            padding: const EdgeInsets.all(AppTokens.s16),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Sentinella di zona',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const SizedBox(height: AppTokens.s8),
                  const Text(
                    'Demo locale · Scegli una zona e segui i cambiamenti. Nessun invio al Comune o punto in classifica.',
                  ),
                  if (followed > 0)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Seguiti: $followed · Novità da leggere: $unread',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  for (final p in cases)
                    if (!states.containsKey(p.id))
                      _Recovery(problem: p, store: stores[p.id]!)
                    else
                      _CaseTile(
                        key: ValueKey((stores[p.id]!.key, stores[p.id]!.epoch)),
                        problem: p,
                        store: stores[p.id]!,
                        state: states[p.id]!,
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
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: AppTokens.s16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      leading: Icon(
        AppIcons.forProblemKey(p.key),
        color: theme.colorScheme.primary,
      ),
      title: Text('${p.zoneName} · ${p.title}'),
      subtitle: Text(
        s.unread
            ? 'Nuovo riscontro demo'
            : s.following
            ? 'Seguito · ${s.read ? "Riscontro letto" : "In attesa di riscontro"}'
            : 'Apri la scheda',
      ),
      children: [
        Wrap(
          spacing: AppTokens.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: busy
                  ? null
                  : () => save(() => store.follow(!s.following)),
              icon: Icon(s.following ? Icons.bookmark : Icons.bookmark_outline),
              label: action(s.following ? 'Non seguire più' : 'Segui'),
            ),
            if (s.following && s.reportAt == null)
              TextButton(
                onPressed: busy ? null : () => save(store.simulateReport),
                child: action('Simula un riscontro'),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.s8),
        if (s.reportAt != null) ...[
          Text(
            'Verifica simulata · ${stamp(s.reportAt!)}',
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
        ] else
          Text(
            s.following
                ? 'Torna qui per leggere le novità. In questa demo arrivano solo se le simuli.'
                : 'Nessun riscontro. Segui il caso per provare un aggiornamento.',
          ),
        const Divider(),
        Text('Cosa hai osservato adesso?', style: theme.textTheme.titleMedium),
        const Text(
          'Usa solo esempi. La scelta sostituisce la precedente su questo dispositivo.',
        ),
        Wrap(
          spacing: AppTokens.s8,
          children: [
            for (final value in Observation.values)
              Semantics(
                selected: s.observation == value,
                child: OutlinedButton.icon(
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
