import 'package:fanta_comune/features/civic_loop/presentation/watch_panel.dart';
import 'package:fanta_comune/features/civic_loop/data/watch_store.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:fanta_comune/core/copy/venial_copy.dart';
import 'package:fanta_comune/core/config/app_config.dart';
import 'package:fanta_comune/core/widgets/municipality_sign.dart';
import 'package:fanta_comune/core/models/municipality_catalog.dart';
import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/core/theme/app_icons.dart';
import 'package:fanta_comune/core/theme/app_tokens.dart';
import 'package:fanta_comune/core/widgets/fc_widgets.dart';
import 'package:fanta_comune/features/civic_loop/presentation/pulse_page.dart';
import 'package:fanta_comune/core/widgets/game_banner.dart';
import 'package:fanta_comune/features/civic_loop/domain/civic_loop_summary.dart';
import 'package:fanta_comune/features/game/data/game_repository.dart';
import 'package:fanta_comune/features/game/domain/prediction.dart';
import 'package:fanta_comune/features/game/domain/problem.dart';
import 'package:fanta_comune/features/game/domain/problem_status.dart';
import 'package:fanta_comune/features/game/domain/reputation_score.dart';
import 'package:fanta_comune/features/game/domain/turn.dart';
import 'package:fanta_comune/features/leaderboard/domain/leaderboard_entry.dart';

/// Dashboard principale ispirata al mockup Fanta Comune.
class HomePage extends StatelessWidget {
  const HomePage({super.key, this.watchFirst = false});
  final bool watchFirst;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<GameRepository>();
    final prefs = context.watch<AppPrefs>();
    final municipalityId = prefs.municipalityId ?? 'demo';

    return FutureBuilder<_HomeSnapshot>(
      future: _loadHomeSnapshot(repository, municipalityId),
      builder: (context, snapshot) {
        final data = snapshot.data;
        final panel =
            data != null &&
                snapshot.connectionState == ConnectionState.done &&
                data.activationState == MunicipalityActivationState.active &&
                context.read<AppConfig?>()?.gameDataSource ==
                    GameDataSource.mock
            ? WatchPanel(
                prefs: prefs,
                problems: data.problems,
                initiallyExpanded: watchFirst,
              )
            : null;

        final guided =
            panel != null &&
            data != null &&
            data.problems.any((p) => demoReports.containsKey(p.id));
        return SingleChildScrollView(
          child: FcPageShell(
            maxWidth: guided ? 840 : AppTokens.maxContentWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MunicipalitySign(
                  name: MunicipalityCatalog.displayNameFromId(municipalityId),
                ),
                if (context.read<AppConfig?>()?.pilotMunicipalityId == null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        visualDensity: VisualDensity.standard,
                        foregroundColor: AppTokens.blueForeground,
                      ),
                      onPressed: () =>
                          context.push('/change-municipality?returnTo=/home'),
                      icon: const Icon(Icons.swap_horiz),
                      label: const Text('Cambia Comune'),
                    ),
                  ),
                const SizedBox(height: AppTokens.s8),
                if (guided)
                  panel
                else if (snapshot.connectionState == ConnectionState.done) ...[
                  if (watchFirst && panel != null) panel,
                  Text(
                    'Gioco delle previsioni',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: AppTokens.s12),
                  if (data != null &&
                      data.problems.isNotEmpty &&
                      data.activationState ==
                          MunicipalityActivationState.active)
                    GameBanner(
                      title: 'Fanta Comune',
                      subtitle: 'Fai una previsione sui problemi del Comune. Confronta gli esiti e i tuoi punti in classifica.',
                      stickerLabel: _turnLabel(data.turn),
                      shimmer: data.predictions.isNotEmpty,
                      cta: FilledButton.icon(
                        onPressed: () => context.go('/play'),
                        icon: const Icon(AppIcons.play),
                        label: const Text('Gioca il turno'),
                      ),
                    ),
                  const SizedBox(height: AppTokens.s20),
                  if (!watchFirst && panel != null) panel,
                ],
                if (snapshot.connectionState == ConnectionState.waiting &&
                    data == null)
                  const _HomeLoading()
                else if (snapshot.hasError)
                  FcPanel(
                    tint: AppTokens.danger,
                    child: Text(
                      'Non puoi caricare il riepilogo. Riprova.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  )
                else if (guided)
                  ExpansionTile(
                    title: const Text('Riepilogo del gioco'),
                    children: [_HomeDashboard(data: data)],
                  )
                else if (data != null &&
                    snapshot.connectionState == ConnectionState.done)
                  _HomeDashboard(data: data),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HomeDashboard extends StatelessWidget {
  const _HomeDashboard({required this.data});

  final _HomeSnapshot data;

  @override
  Widget build(BuildContext context) {
    if (data.activationState != MunicipalityActivationState.active ||
        data.problems.isEmpty) {
      return _MunicipalityActivationDashboard(data: data);
    }

    final topProblems = data.problems.take(5).toList(growable: false);
    final myRank = data.leaderboard.where(
      (entry) => entry.userId == data.currentUserId,
    );
    final rankLabel = myRank.isEmpty ? 'n/d' : '#${myRank.first.rank}';
    final accuracy = data.reputation.predictionsCount == 0
        ? '0%'
        : '${(data.reputation.accuracy * 100).round()}%';

    final metrics = [
      FcMetricCard(
        label: 'Problemi attivi',
        value: data.problems.length.toString(),
        icon: AppIcons.board,
        color: AppTokens.blue,
        caption: 'Turno aperto',
      ),
      FcMetricCard(
        label: 'Tue previsioni',
        value: data.predictions.length.toString(),
        icon: Icons.how_to_vote_outlined,
        color: AppTokens.success,
        caption: 'Su questo turno',
      ),
      FcMetricCard(
        label: 'Previsioni corrette',
        value: accuracy,
        icon: Icons.adjust,
        color: AppTokens.warning,
        caption: 'Previsioni concluse',
      ),
      FcMetricCard(
        label: 'Classifica',
        value: rankLabel,
        icon: AppIcons.leaderboard,
        color: AppTokens.navy,
        caption: '${data.reputation.totalPoints} pt',
      ),
    ];

    return LayoutBuilder(
      builder: (context, available) {
        final isWide = available.maxWidth >= AppTokens.wideBreakpoint;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final largeText =
                    MediaQuery.textScalerOf(context).scale(14) > 20;
                final columns = largeText || constraints.maxWidth < 420
                    ? 1
                    : constraints.maxWidth >= 900
                    ? 4
                    : 2;
                final width =
                    (constraints.maxWidth - AppTokens.s12 * (columns - 1)) /
                    columns;
                return Wrap(
                  spacing: AppTokens.s12,
                  runSpacing: AppTokens.s12,
                  children: [
                    for (final metric in metrics)
                      SizedBox(width: width, child: metric),
                  ],
                );
              },
            ),
            const SizedBox(height: AppTokens.s20),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _ProblemsPanel(problems: topProblems)),
                  const SizedBox(width: AppTokens.s16),
                  SizedBox(width: 330, child: _RightRail(data: data)),
                ],
              )
            else ...[
              _ProblemsPanel(problems: topProblems),
              const SizedBox(height: AppTokens.s16),
              _RightRail(data: data),
            ],
          ],
        );
      },
    );
  }
}

class _MunicipalityActivationDashboard extends StatelessWidget {
  const _MunicipalityActivationDashboard({required this.data});

  final _HomeSnapshot data;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    final demo =
        context.read<AppConfig?>()?.nextProblemsDataSource !=
        NextProblemsDataSource.api;
    final secondaryStyle = OutlinedButton.styleFrom(
      foregroundColor: AppTokens.blueForeground,
    );
    final actions = Wrap(
      spacing: AppTokens.s12,
      runSpacing: AppTokens.s8,
      children: [
        FilledButton(
          onPressed: () => context.push('/suggest-problem'),
          child: const Text(VenialCopy.activationPrimaryCta),
        ),
        OutlinedButton(
          style: secondaryStyle,
          onPressed: () => context.push('/next-problems'),
          child: const Text(VenialCopy.activationSecondaryCta),
        ),
        if ((context.read<AppConfig?>()?.tuglieMapEnabled ?? false) &&
            MunicipalityCatalog.apiIdFor(
                  context.read<AppPrefs>().municipalityId ?? '',
                ) ==
                'tuglie')
          OutlinedButton.icon(
            style: secondaryStyle,
            onPressed: () => context.go('/map?municipality=tuglie'),
            icon: const Icon(Icons.map_outlined),
            label: const Text('Mappa / Elenco di Tuglie'),
          ),
        OutlinedButton.icon(
          style: secondaryStyle,
          onPressed: () => context.push('/board'),
          icon: const Icon(AppIcons.board),
          label: const Text('Tabellone'),
        ),
        if (context.read<AppConfig?>()?.gameDataSource == GameDataSource.mock &&
            MunicipalityCatalog.apiIdFor(
                  context.read<AppPrefs>().municipalityId ?? '',
                ) ==
                'tuglie')
          TextButton(
            style: pulseAction(context),
            onPressed: () {
              final prefs = context.read<AppPrefs>();
              Navigator.of(context).push<String>(
                MaterialPageRoute(
                  builder: (_) => PulsePage(
                    const [],
                    storage: prefs.localData,
                    municipalityId: prefs.municipalityId,
                  ),
                ),
              );
            },
            child: const Text('Il polso del paese · DEMO'),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppTokens.wideBreakpoint;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FcPanel(
              tint: AppTokens.blue,
              elevated: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FcStatusChip(
                    label: data.municipalityName,
                    color: AppTokens.blue,
                    icon: AppIcons.home,
                  ),
                  const SizedBox(height: AppTokens.s12),
                  Text(
                    data.activationState ==
                            MunicipalityActivationState.collectingSignals
                        ? 'Primi segnali raccolti'
                        : VenialCopy.activationTitle,
                    style: textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppTokens.s8),
                  Text(
                    data.activationState ==
                            MunicipalityActivationState.collectingSignals
                        ? '${data.civicSummary.proposedThemes} ${data.civicSummary.proposedThemes == 1 ? 'proposta locale' : 'proposte locali'}: puoi consultare la lista o aggiungere un problema.'
                        : demo
                        ? 'Qui non ci sono ancora carte.'
                        : VenialCopy.activationSubtitle,
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: AppTokens.s12),
                  if (demo) ...[
                    Text(
                      'Demo · Usa un esempio inventato per provare a proporre un tema nel gioco.',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppTokens.s8),
                  ],
                  Text(
                    VenialCopy.activationGoal,
                    style: textTheme.labelLarge?.copyWith(
                      color: AppTokens.blueForeground,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: AppTokens.s16),
                  actions,
                ],
              ),
            ),
            const SizedBox(height: AppTokens.s16),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Expanded(child: _ActivationMissionsPanel()),
                  SizedBox(width: AppTokens.s16),
                  SizedBox(width: 330, child: _ActivationTrustPanel()),
                ],
              )
            else ...[
              const _ActivationMissionsPanel(),
              const SizedBox(height: AppTokens.s16),
              const _ActivationTrustPanel(),
            ],
          ],
        );
      },
    );
  }
}

class _ActivationMissionsPanel extends StatelessWidget {
  const _ActivationMissionsPanel();

  static const _missions = [
    (Icons.car_repair, VenialCopy.activationMissionPotholes),
    (Icons.lightbulb_outline, VenialCopy.activationMissionLighting),
    (Icons.delete_outline, VenialCopy.activationMissionWaste),
    (Icons.park_outlined, VenialCopy.activationMissionGreen),
    (Icons.shield_outlined, VenialCopy.activationMissionSafety),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return FcPanel(
      padding: const EdgeInsets.all(AppTokens.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FcSectionHeader(
            title: VenialCopy.activationMissionsTitle,
            subtitle: 'Scegli una categoria per il tuo esempio.',
          ),
          const SizedBox(height: AppTokens.s16),
          ..._missions.map(
            (mission) => Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.s8),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(
                        AppTokens.radiusSmall,
                      ),
                    ),
                    child: Icon(mission.$1, color: scheme.primary, size: 20),
                  ),
                  const SizedBox(width: AppTokens.s12),
                  Expanded(
                    child: Text(
                      mission.$2,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivationTrustPanel extends StatelessWidget {
  const _ActivationTrustPanel();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return FcPanel(
      tint: AppTokens.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cosa succede dopo',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: AppTokens.s8),
          Text(
            'Apri «Vedi temi proposti» per consultare le proposte e i voti nel gioco.',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.42,
            ),
          ),
          const SizedBox(height: AppTokens.s12),
          Text(
            VenialCopy.activationOfficialHint,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemsPanel extends StatelessWidget {
  const _ProblemsPanel({required this.problems});

  final List<Problem> problems;

  @override
  Widget build(BuildContext context) {
    return FcPanel(
      padding: const EdgeInsets.all(AppTokens.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FcSectionHeader(
            title: 'Problemi prioritari',
            subtitle: 'Le situazioni su cui il turno sta raccogliendo segnali.',
            action: TextButton.icon(
              onPressed: () => context.go('/board'),
              icon: const Icon(AppIcons.board),
              label: const Text('Tabellone'),
            ),
          ),
          const SizedBox(height: AppTokens.s16),
          ...problems.map(
            (problem) => Padding(
              padding: const EdgeInsets.only(bottom: AppTokens.s12),
              child: _ProblemRow(problem: problem),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemRow extends StatelessWidget {
  const _ProblemRow({required this.problem});

  final Problem problem;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final status = _statusMeta(problem.status);
    final trend = problem.trendPercent;

    return Container(
      padding: const EdgeInsets.all(AppTokens.s14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppTokens.radius),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: status.color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(AppTokens.radiusSmall),
            ),
            child: Icon(
              AppIcons.forProblemKey(problem.key),
              color: status.color,
            ),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(problem.title, style: textTheme.titleMedium),
                const SizedBox(height: AppTokens.s8),
                FcStatusChip(
                  label: status.label,
                  color: status.color,
                  icon: status.icon,
                ),
                const SizedBox(height: AppTokens.s4),
                Text(
                  problem.zoneName ?? AppIcons.labelForProblemKey(problem.key),
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppTokens.s12),
                Text(
                  '${trend >= 0 ? '+' : ''}$trend% andamento del tema',
                  style: textTheme.labelSmall?.copyWith(
                    color: AppTokens.foregroundFor(status.color),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RightRail extends StatelessWidget {
  const _RightRail({required this.data});

  final _HomeSnapshot data;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accuracy = data.reputation.predictionsCount == 0
        ? '0%'
        : '${(data.reputation.accuracy * 100).round()}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppTokens.s20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppTokens.navy, AppTokens.navyDark],
            ),
            borderRadius: BorderRadius.circular(AppTokens.radius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'La tua reputazione',
                style: textTheme.labelLarge?.copyWith(
                  color: Colors.white.withOpacity(0.7),
                ),
              ),
              const SizedBox(height: AppTokens.s8),
              Text(
                data.reputation.totalPoints.toString(),
                style: textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: AppTokens.s4),
              Text(
                '$accuracy previsioni corrette · ${data.reputation.predictionsCount} previsioni',
                style: textTheme.bodySmall?.copyWith(
                  color: AppTokens.successSoft,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppTokens.s16),
              Text(
                'Punti maturati nel gioco delle previsioni',
                style: textTheme.bodySmall?.copyWith(color: Colors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.s16),
        FcPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FcSectionHeader(
                title: 'Classifica',
                action: TextButton(
                  onPressed: () => context.go('/leaderboard'),
                  child: const Text('Vedi'),
                ),
              ),
              const SizedBox(height: AppTokens.s12),
              ...data.leaderboard
                  .take(4)
                  .map(
                    (entry) => _LeaderboardLine(
                      entry: entry,
                      isMe: entry.userId == data.currentUserId,
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.s16),
        FcSummaryPanel(child: Text(_summaryLine(data.civicSummary))),
      ],
    );
  }
}

class _LeaderboardLine extends StatelessWidget {
  const _LeaderboardLine({required this.entry, required this.isMe});

  final LeaderboardEntry entry;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.only(bottom: AppTokens.s8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.s8,
        vertical: AppTokens.s8,
      ),
      decoration: BoxDecoration(
        color: isMe ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(AppTokens.radiusSmall),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              entry.rank.toString(),
              style: textTheme.labelLarge?.copyWith(
                color: isMe ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          CircleAvatar(
            radius: 16,
            backgroundColor: isMe ? AppTokens.blue : scheme.surfaceVariant,
            foregroundColor: isMe ? Colors.white : scheme.onSurfaceVariant,
            child: Text(entry.displayName.characters.first),
          ),
          const SizedBox(width: AppTokens.s12),
          Expanded(
            child: Text(
              isMe ? 'Tu' : entry.displayName,
              style: textTheme.labelLarge?.copyWith(
                fontWeight: isMe ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
          Text(
            entry.points.toString(),
            style: textTheme.labelLarge?.copyWith(
              color: isMe ? scheme.primary : scheme.onSurface,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    return const FcPanel(
      child: Padding(
        padding: EdgeInsets.all(AppTokens.s24),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _StatusMeta {
  const _StatusMeta({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;
}

_StatusMeta _statusMeta(ProblemStatus status) {
  return switch (status) {
    ProblemStatus.improving => const _StatusMeta(
      label: 'Migliora',
      color: AppTokens.success,
      icon: Icons.trending_up,
    ),
    ProblemStatus.stable => const _StatusMeta(
      label: 'Stabile',
      color: AppTokens.warning,
      icon: Icons.drag_handle,
    ),
    ProblemStatus.worsening => const _StatusMeta(
      label: 'Peggiora',
      color: AppTokens.danger,
      icon: Icons.trending_down,
    ),
  };
}

String _turnLabel(Turn turn) {
  final remaining = turn.endAt.difference(DateTime.now());
  if (remaining.inHours <= 0) return 'Turno in chiusura';
  if (remaining.inDays > 0) {
    return 'Turno di oggi · ${remaining.inDays}g rimasti';
  }
  return 'Turno di oggi · ${remaining.inHours}h rimaste';
}

class _HomeSnapshot {
  const _HomeSnapshot({
    required this.turn,
    required this.activationState,
    required this.municipalityName,
    required this.problems,
    required this.predictions,
    required this.reputation,
    required this.leaderboard,
    required this.currentUserId,
    required this.civicSummary,
  });

  final Turn turn;
  final MunicipalityActivationState activationState;
  final String municipalityName;
  final List<Problem> problems;
  final Map<String, Prediction> predictions;
  final ReputationScore reputation;
  final List<LeaderboardEntry> leaderboard;
  final String currentUserId;
  final CivicLoopSummary civicSummary;
}

Future<_HomeSnapshot> _loadHomeSnapshot(
  GameRepository repository,
  String municipalityId,
) async {
  final turn = await repository.getCurrentTurn(municipalityId);
  final activationState = await repository.getMunicipalityActivationState(
    municipalityId,
  );
  final problems = await repository.listProblems(municipalityId);
  final predictions = await repository.getMyPredictions(turn.id);
  final reputation = await repository.getReputationScore(turn.id);
  final civicSummary = await repository.getCivicLoopSummary(municipalityId);
  final leaderboard = await repository.getLeaderboard(
    municipalityId: municipalityId,
  );

  return _HomeSnapshot(
    turn: turn,
    activationState: activationState,
    municipalityName: MunicipalityCatalog.displayNameFromId(municipalityId),
    problems: problems,
    predictions: predictions,
    reputation: reputation,
    leaderboard: leaderboard,
    currentUserId: repository.currentUserId,
    civicSummary: civicSummary,
  );
}

String _summaryLine(CivicLoopSummary summary) {
  final topTheme = summary.topThemeTitle ?? 'nessuna carta promossa';
  return 'Riepilogo Comune: ${summary.proposedThemes} proposte, '
      '${summary.confirmedThemes} nel gioco, ${summary.cardsInTurn} carte del turno. '
      'Tema principale: $topTheme. Reputazione: ${summary.reputationPoints} pt.';
}
