import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fanta_comune/features/civic_loop/presentation/local_context_line.dart';
import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = File('assets/context/posas.json').readAsStringSync();
  final year = int.parse(jsonDecode(raw)['075089']['period'].substring(0, 4));
  test('Missing, wrong unit, source or corrupted archive never imply zero', () {
    for (final entry in {
      'missing': true,
      'value': 0,
      'source': 'demo',
      'unit': '%',
      'csv_sha256': '',
      'quality': 'unverified',
      'license': 'unknown',
    }.entries) {
      final data = jsonDecode(raw);
      data['075089'][entry.key] = entry.value;
      expect(residentLabel(jsonEncode(data), DateTime(year)), isNull);
    }
    expect(residentLabel('{', DateTime(year)), isNull);
    expect(residentLabel(raw, DateTime(year + 1, 4)), contains('storico'));
  });
  testWidgets('Only selected Tuglie, narrow screen and large text', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (message) async {
        if (utf8.decode(
              message!.buffer.asUint8List(
                message.offsetInBytes,
                message.lengthInBytes,
              ),
            ) ==
            'assets/context/posas.json') {
          return ByteData.sublistView(utf8.encode(raw));
        }
        return null;
      },
    );
    for (final id in [null, 'demo', 'comune:Roma', 'comune:Tuglie', 'tuglie']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: SingleChildScrollView(
                child: SizedBox(width: 270, child: LocalContextLine(id)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('ISTAT POSAS'),
        id == 'comune:Tuglie' || id == 'tuglie' ? findsOneWidget : findsNothing,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
