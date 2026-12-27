import '../../game/domain/prediction.dart';
import '../../game/domain/prediction_choice.dart';

enum StepKind { opened, verified, reopened, requested, answered, confirmed }

typedef Fact = ({String id, StepKind kind, DateTime? at});
typedef Series = ({
  String zone,
  String category,
  String related,
  List<Fact> facts,
});

Fact fact(String id, StepKind kind, int month, int day) =>
    (id: id, kind: kind, at: DateTime.utc(2026, month, day));

final archive = [
  (
    zone: 'Centro',
    category: 'Strade',
    related: 'problem-1',
    facts: [
      fact('A', StepKind.opened, 1, 4),
      fact('A', StepKind.verified, 1, 14),
      fact('A', StepKind.reopened, 2, 3),
      fact('A', StepKind.verified, 3, 5),
      fact('B', StepKind.opened, 2, 9),
      fact('C', StepKind.opened, 3, 2),
      fact('D', StepKind.requested, 1, 9),
      fact('D', StepKind.answered, 2, 1),
    ],
  ),
  (
    zone: 'Quartiere Nord',
    category: 'Luci',
    related: 'problem-2',
    facts: [
      fact('E', StepKind.opened, 1, 20),
      fact('E', StepKind.verified, 2, 8),
      fact('F', StepKind.requested, 2, 5),
      fact('F', StepKind.answered, 2, 7),
      fact('F', StepKind.confirmed, 3, 1),
    ],
  ),
  (
    zone: 'Zona Mercato',
    category: 'Pulizia',
    related: 'problem-3',
    facts: [
      fact('G', StepKind.opened, 2, 11),
      fact('H', StepKind.requested, 3, 12),
      fact('I', StepKind.opened, 3, 15),
      fact('I', StepKind.verified, 3, 17),
    ],
  ),
];

Iterable<Series> selectSeries(String zone, String category) => archive.where(
  (s) =>
      (zone == 'Tutte' || zone == s.zone) &&
      (category == 'Tutte' || category == s.category),
);

class Month {
  int added = 0,
      opened = 0,
      total = 0,
      reopened = 0,
      needs = 0,
      replies = 0,
      satisfied = 0;
  int excluded = 0;
  final days = <int>[];
  final responseDays = <int>[];
  double? get median => _median(days);
  double? get responseMedian => _median(responseDays);
  static double? _median(List<int> days) {
    if (days.isEmpty) return null;
    final sorted = days.toList()..sort();
    return (sorted[(sorted.length - 1) ~/ 2] + sorted[sorted.length ~/ 2]) / 2;
  }

  // Each month replays all prior facts. Needs are cohorts to date.
  Month(Iterable<Fact> facts, DateTime start) {
    final end = DateTime.utc(start.year, start.month + 1);
    final cases = <String, DateTime?>{};
    final requestedAt = <String, DateTime>{};
    final requests = <String, StepKind>{};
    // Identical facts collapse. No evidence establishes a tie-break
    // within one history, so omit the affected ID from this snapshot.
    final seen = <(String, int), Fact>{};
    final uncertain = <String>{};
    for (final f in facts) {
      final at = f.at;
      if (at == null) {
        uncertain.add(f.id);
        continue;
      }
      if (!at.isBefore(end)) continue;
      final key = (f.id, at.microsecondsSinceEpoch);
      final prior = seen[key];
      if (prior != null && prior.kind != f.kind) uncertain.add(f.id);
      seen[key] = f;
    }
    excluded = uncertain.length;
    final ordered = seen.values.where((e) => !uncertain.contains(e.id)).toList()
      ..sort((a, b) {
        final date = a.at!.compareTo(b.at!);
        return date == 0 ? a.id.compareTo(b.id) : date;
      });
    for (final f in ordered) {
      final id = f.id, at = f.at!, current = !at.isBefore(start);
      switch (f.kind) {
        case StepKind.opened:
          if (!cases.containsKey(id)) {
            cases[id] = at;
            if (current) added++;
          }
        case StepKind.verified:
          final since = cases[id];
          if (since != null) {
            if (current) days.add(at.difference(since).inDays);
            cases[id] = null;
          }
        case StepKind.reopened:
          if (cases.containsKey(id) && cases[id] == null) {
            cases[id] = at;
            if (current) reopened++;
          }
        case StepKind.requested:
          requestedAt.putIfAbsent(id, () => at);
          requests.putIfAbsent(id, () => f.kind);
        case StepKind.answered:
          if (requests[id] == StepKind.requested) {
            requests[id] = f.kind;
            responseDays.add(at.difference(requestedAt[id]!).inDays);
          }
        case StepKind.confirmed:
          if (requests[id] == StepKind.answered) requests[id] = f.kind;
      }
    }
    total = cases.length;
    opened = cases.values.whereType<DateTime>().length;
    needs = requests.length;
    replies = requests.values.where((v) => v != StepKind.requested).length;
    satisfied = requests.values.where((v) => v == StepKind.confirmed).length;
  }
}

enum Finding { verified, unchanged, unknown, cancelled, disputed }

class Exercise {
  static final start = DateTime.utc(2026, 4);
  static final evidence = DateTime.utc(2026, 4, 28);
  static final deadline = start.add(const Duration(days: 30));
  Prediction? _pick;
  Prediction? get pick => _pick;
  Finding? _result;
  Finding? get result => _result;
  bool _locked = false;
  bool choose(bool yes, DateTime now) {
    if (!now.isBefore(evidence)) _locked = true;
    if (_locked || now.isBefore(start)) return false;
    _pick = Prediction(
      turnId: 'pulse-april',
      problemId: 'problem-2',
      choice: yes ? PredictionChoice.improve : PredictionChoice.stable,
      createdAt: now,
    );
    _locked = true;
    return true;
  }

  void resolve(Finding finding, DateTime now) {
    if (now.isBefore(deadline) || _result != null) return;
    _locked = true;
    _result = finding;
  }

  bool? get match =>
      _pick == null ||
          !const [Finding.verified, Finding.unchanged].contains(result)
      ? null
      : (pick!.choice == PredictionChoice.improve) ==
            (result == Finding.verified);
}
