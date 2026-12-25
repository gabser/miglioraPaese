import 'dart:convert';

import 'package:fanta_comune/core/preferences/app_prefs.dart';
import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const old = 'legacy', current = 'isolated';
  for (final version in [1, 2]) {
    test(
      'v$version snapshot is lossless, one-way and survives reset',
      () async {
        final raw = jsonEncode({
          'version': version,
          'epoch': 7,
          'namespace': 'original',
          'entries': {
            'draft': {'revision': 5},
            'watch': 'demo',
            'unknown': [1, 2],
          },
          if (version == 2) 'versions': {'draft': 5, 'watch': 1},
        });
        SharedPreferences.setMockInitialValues({old: raw});
        final prefs = await SharedPreferences.getInstance();
        Future<void> migrate() =>
            AppPrefs.adoptArchiveLocked(prefs, old, current);
        await migrate();
        expect(prefs.getString(old), raw);
        expect(prefs.getString(current), raw);
        final data = LocalDataStore(
          backend: SharedPreferencesLocalBackend(prefs, resetKeys: {old}),
          key: current,
          coordinated: true,
        );
        addTearDown(data.dispose);
        expect(data.read('unknown'), [1, 2]);
        await data.mutate<void>(
          'watch',
          (_) => const LocalDataMutation('updated', null),
        );
        await prefs.setString(old, 'stale');
        await migrate();
        expect(
          jsonDecode(prefs.getString(current)!)['entries']['watch'],
          'updated',
        );
        await data.reset();
        final empty = prefs.getString(current)!;
        expect(jsonDecode(empty)['entries'], isEmpty);
        await prefs.setString(old, raw);
        await migrate();
        expect(prefs.getString(current), empty);
      },
    );
  }
  test('Damaged new archive never falls back to old records', () async {
    SharedPreferences.setMockInitialValues({old: 'old', current: 'broken'});
    final prefs = await SharedPreferences.getInstance();
    await AppPrefs.adoptArchiveLocked(prefs, old, current);
    expect(prefs.getString(current), 'broken');
  });
}
