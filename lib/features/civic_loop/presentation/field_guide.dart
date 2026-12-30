import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';

import 'guide_back.dart' if (dart.library.js_interop) 'guide_back_web.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class _Scene {
  const _Scene(
    this.key,
    this.name,
    this.where,
    this.fact,
    this.reply,
    this.check,
  );
  final String key, name, where, fact, reply, check;
  Widget picture(double width) => Center(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SvgPicture.asset(
        'assets/illustrations/guide-$key.svg',
        width: width,
        excludeFromSemantics: true,
      ),
    ),
  );
}

const _scenes = [
  _Scene(
    'lamp',
    'Lampione spento',
    'Parco, ingresso est · ore 21',
    'Il terzo lampione è spento. Osserva dal percorso illuminato.',
    '«Luci ripristinate»',
    'Di sera, dal percorso sicuro, il terzo lampione è acceso?',
  ),
  _Scene(
    'hole',
    'Buca in strada',
    'Piazza, lato fontana · ore 9',
    'Una buca interrompe la strada. Resta sul marciapiede.',
    '«Area delimitata»',
    'Da lontano, la buca sembra riparata o ci sono solo transenne?',
  ),
  _Scene(
    'ramp',
    'Marciapiede bloccato',
    'Biblioteca, rampa · ore 11',
    'Una barriera blocca lo scivolo. Non scendere in strada.',
    '«Passaggio liberato»',
    'La rampa è libera per chi usa una carrozzina?',
  ),
  _Scene(
    'waste',
    'Rifiuti abbandonati',
    'Giardino, uscita sud · ore 16',
    'Ci sono sacchi accanto ai bidoni. Non toccarli.',
    '«Cassonetti svuotati»',
    'Anche i sacchi a terra sono stati rimossi?',
  ),
  _Scene(
    'bus',
    'Corsa mancante',
    'Fermata Parco · ore 8.20',
    'La corsa delle 8 non è passata. Controlla orario e avvisi dalla fermata.',
    '«Servizio ripreso»',
    'La corsa delle 8 è tornata nei giorni previsti? Una sola attesa non basta per dirlo.',
  ),
];

/// Fictional walkthrough. No repository, storage or game state.
class FieldGuide extends StatefulWidget {
  const FieldGuide({super.key}) : route = null, depth = 0, outcome = null;
  FieldGuide.routed(Uri uri, Object? extra)
    : route = uri,
      depth = extra is Map && extra['depth'] is int
          ? (extra['depth'] as int).clamp(0, 5)
          : 0,
      outcome = extra is Map && extra['choice'] is int
          ? extra['choice'] as int
          : null,
      super(key: ValueKey(uri));
  final Uri? route;
  final int depth;
  final int? outcome;
  static const path = '/home/guide';
  static void open(BuildContext context) {
    if (kIsWeb) {
      context.go(path, extra: {'depth': 1});
    } else {
      Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => const FieldGuide()));
    }
  }

  @override
  State<FieldGuide> createState() => _GuideState();
}

class _GuideState extends State<FieldGuide> {
  final titleFocus = FocusNode(
    debugLabel: 'Guide heading',
    skipTraversal: true,
  );
  @override
  void dispose() {
    titleFocus.dispose();
    super.dispose();
  }

  void focusHeading() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) titleFocus.requestFocus();
    });
  }

  int step = 0;
  _Scene? scene;
  String? result;
  static const outcomes = [
    'Chiuderesti il caso dopo la verifica.',
    'Chiederesti di riaprire il caso spiegando cosa resta da fare.',
    'Il caso rimarrebbe in attesa di verifica.',
  ];
  @override
  void initState() {
    super.initState();
    focusHeading();
    final query = widget.route?.queryParameters;
    if (query == null) return;
    scene = _scenes.where((s) => s.key == query['case']).firstOrNull;
    if (scene == null) return;
    step = (int.tryParse(query['step'] ?? '') ?? 1).clamp(1, 4);
    if (step == 4) {
      final choice = widget.outcome;
      if (choice == null || choice < 0 || choice >= outcomes.length) {
        step = 3;
      } else {
        result = outcomes[choice];
      }
    }
  }

  String location(int index, _Scene? current) => index == 0
      ? FieldGuide.path
      : '${FieldGuide.path}?case=${current!.key}&step=$index';
  void advance(_Scene current, [int? choice]) {
    if (widget.route != null) {
      context.go(
        location(step + 1, current),
        extra: {
          'depth': widget.depth + 1,
          if (choice != null) 'choice': choice,
        },
      );
      return;
    }
    setState(() {
      focusHeading();
      scene = current;
      result = choice == null ? null : outcomes[choice];
      step++;
    });
  }

  // Never infer how far to travel from user-editable URL parameters.
  // A direct link has no owned history, so replace just its current entry.
  void retreat(int target) {
    if (widget.route != null) {
      final distance = step - target;
      if (distance <= widget.depth) {
        moveInHistory(-distance);
      } else {
        Router.neglect(
          context,
          () => context.go(target < 0 ? '/home' : location(target, scene)),
        );
      }
      return;
    }
    if (target < 0) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      focusHeading();
      step = target;
      result = null;
    });
  }

  void back() => retreat(step - 1);

  Widget next(String label, [int? outcome]) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xff193c95),
      foregroundColor: Colors.white,
      visualDensity: VisualDensity.standard,
      minimumSize: const Size(48, 52),
    ),
    onPressed: () => advance(scene!, outcome),
    child: Text(label, textAlign: TextAlign.center),
  );

  List<Widget> walk(_Scene s, TextTheme theme) => [
    if (step < 4) ...[
      Text('Passo $step di 3 · ${s.name}', style: theme.titleMedium),
      s.picture(132),
    ],
    if (step == 1) ...[
      Text(s.where, style: theme.titleMedium),
      Text(s.fact),
      const Text('Basta descrivere ciò che vedi. Evita nomi, volti e targhe.'),
      next('Controlla i casi esistenti'),
    ] else if (step == 2) ...[
      Text('Caso aperto · ${s.name}\n${s.where}', style: theme.titleMedium),
      const Text(
        'Il problema e il luogo coincidono. Segui questo caso per vedere la risposta senza creare un duplicato.',
      ),
      next('Simula la risposta'),
    ] else if (step == 3) ...[
      Text(s.reply, style: theme.titleLarge),
      const Text('Una risposta non basta per chiudere il caso.'),
      Text(s.check),
      next('Soluzione verificata', 0),
      next('Il problema resta', 1),
      next('Non posso verificare', 2),
    ] else ...[
      Text(result!, style: theme.titleMedium),
      const Text(
        'Questa è un’esercitazione. Nessun invio al Comune. Nessun punto assegnato.',
      ),
      const Text(
        'Per un invio reale servirebbero un ufficio incaricato e un canale per ricevere risposte. Per ora consulta i canali ufficiali del tuo Comune.',
      ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          visualDensity: VisualDensity.standard,
          minimumSize: const Size(48, 52),
        ),
        onPressed: () => retreat(0),
        child: const Text('Prova un altro esempio'),
      ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final heading = const [
      'Quale problema hai visto?',
      'Osserva in sicurezza',
      'C’è già un caso?',
      'Verifica la risposta',
      'Fine esercitazione',
    ][step];
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            visualDensity: VisualDensity.standard,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: back,
            icon: const BackButtonIcon(),
          ),
          title:
              MediaQuery.textScalerOf(context).scale(16) > 20 ||
                  MediaQuery.sizeOf(context).width < 360
              ? const Text(
                  'DEMO',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                )
              : const FittedBox(child: Text('DEMO · Nessun invio')),
          actions: [
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.standard,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: () => retreat(-1),
              child: const Text('Esci'),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            key: ValueKey(step),
            primary: false,
            padding: const EdgeInsets.all(18),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Focus(
                      focusNode: titleFocus,
                      child: Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          heading,
                          style: theme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    if (step == 0) ...[
                      const Text(
                        'Scegli un esempio inventato. Non servono foto, indirizzi o dati personali.',
                      ),
                      for (final s in _scenes)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface,
                            visualDensity: VisualDensity.standard,
                            padding: const EdgeInsets.all(8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => advance(s),
                          child: Row(
                            children: [
                              s.picture(72),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                    ] else
                      ...walk(scene!, theme),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
