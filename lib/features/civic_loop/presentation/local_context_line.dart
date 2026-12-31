import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/municipality_catalog.dart';

String? residentLabel(String raw, DateTime today) {
  try {
    final root = jsonDecode(raw) as Map<String, dynamic>;
    final r = root['075089'] as Map<String, dynamic>;
    final period = DateTime.parse(r['period'] as String);
    final year = period.year;
    final count = r['value'];
    final stamp = DateTime.parse(r['extracted_at'] as String);
    if (root.length != 2 ||
        root['schema'] != 1 ||
        r.length != 15 ||
        !r.containsKey('numerator') ||
        !r.containsKey('denominator') ||
        r['numerator'] != null ||
        r['denominator'] != null ||
        r['indicator'] != 'residents' ||
        r['source'] != 'ISTAT POSAS' ||
        r['url'] !=
            'https://demo.istat.it/data/posas/POSAS_${year}_it_075_Lecce.zip' ||
        r['license'] != 'https://creativecommons.org/licenses/by/4.0/' ||
        r['period'] != '$year-01-01' ||
        year < 2026 ||
        year > today.year ||
        !stamp.isUtc ||
        stamp.year < year ||
        r['stale_from'] != '${year + 1}-04-01' ||
        r['stale'] is! bool ||
        r['quality'] != 'total_checked' ||
        r['missing'] != false ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(r['csv_sha256'] as String) ||
        r['unit'] != 'persons' ||
        count is! int ||
        count <= 0 ||
        count >= 100000) {
      return null;
    }
    final stale = r['stale'] == true || !today.isBefore(DateTime(year + 1, 4));
    final n = count < 1000
        ? '$count'
        : '${count ~/ 1000}.${(count % 1000).toString().padLeft(3, '0')}';
    return 'Tuglie · $n residenti al 01/01/$year${stale ? ' · dato storico' : ''}';
  } catch (_) {
    return null;
  }
}

class LocalContextLine extends StatelessWidget {
  const LocalContextLine(this.municipalityId, {super.key});
  final String? municipalityId;

  @override
  Widget build(BuildContext context) {
    if (MunicipalityCatalog.apiIdFor(municipalityId ?? '') != 'tuglie') {
      return const SizedBox.shrink();
    }
    return const _Residents();
  }
}

class _Residents extends StatefulWidget {
  const _Residents();
  @override
  State<_Residents> createState() => _ResidentsState();
}

class _ResidentsState extends State<_Residents> {
  late final data = rootBundle.loadString('assets/context/posas.json');
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      final label = residentLabel(snapshot.data ?? '', DateTime.now());
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: Color(0xffe7f5ef),
            border: Border(
              left: BorderSide(width: 4, color: Color(0xff14604a)),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              label == null
                  ? 'Tuglie · Dato ISTAT non disponibile'
                  : 'Dato ufficiale · ISTAT POSAS\n$label\nFuori dalla demo · CC BY 4.0',
              style: const TextStyle(
                color: Color(0xff103d32),
                fontSize: 15,
                fontWeight: FontWeight.w500,
                height: 1.35,
              ),
            ),
          ),
        ),
      );
    },
  );
}
