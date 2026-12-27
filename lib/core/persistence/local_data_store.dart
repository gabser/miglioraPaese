import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'document_lock.dart';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class LocalDataBackend {
  String? readString(String key);
  Future<bool> writeString(String key, String value);
  Future<bool> clear();
}

class SharedPreferencesLocalBackend implements LocalDataBackend {
  SharedPreferencesLocalBackend(
    this.prefs, {
    this.resetKeys,
    this.resetKeyPrefixes = const {},
  });
  final SharedPreferences prefs;
  final Set<String>? resetKeys;
  final Set<String> resetKeyPrefixes;
  @override
  String? readString(String key) => prefs.getString(key);
  @override
  Future<bool> writeString(String key, String value) async {
    try {
      final result = await prefs.setString(key, value);
      // SharedPreferences updates its cache before the platform confirms a write.
      if (!result) await prefs.reload();
      return result;
    } catch (_) {
      await prefs.reload();
      rethrow;
    }
  }

  @override
  Future<bool> clear() async {
    var result = true;
    if (resetKeys == null) {
      result = await prefs.clear();
    } else {
      for (final key in {
        ...resetKeys!,
        ...prefs.getKeys().where((key) => resetKeyPrefixes.any(key.startsWith)),
      }) {
        if (prefs.containsKey(key) && !await prefs.remove(key)) result = false;
      }
    }
    if (!result) await prefs.reload();
    return result;
  }
}

class LocalDataConflictException extends LocalDataWriteException {
  const LocalDataConflictException();
}

class LocalDataWriteException implements Exception {
  const LocalDataWriteException();
}

class LocalDataCorruptException implements Exception {
  const LocalDataCorruptException();
}

class LocalDataResetException implements Exception {
  const LocalDataResetException();
}

final _localRandom = Random.secure();
String newLocalId() => base64Url
    .encode(List<int>.generate(24, (_) => _localRandom.nextInt(256)))
    .replaceAll('=', '');

class LocalDataMutation<T> {
  const LocalDataMutation(this.value, this.result);
  final Object? value;
  final T result;
}

/// One atomic feature document and one queue shared with preference writes.
/// All mutations are committed before being published to consumers.
class LocalDataStore extends ChangeNotifier {
  LocalDataStore({
    required this.backend,
    this.key = 'proposal_local_data_v1',
    this.coordinated = kIsWeb,
  }) {
    try {
      final raw = backend.readString(key);
      if (raw != null) {
        final root = jsonDecode(raw);
        if (root is! Map<String, dynamic> ||
            !const [1, 2].contains(root['version']) ||
            root['epoch'] is! int ||
            (root['epoch'] as int) < 0 ||
            root['namespace'] is! String ||
            (root['namespace'] as String).isEmpty ||
            root['entries'] is! Map<String, dynamic> ||
            root.length != (root['version'] == 1 ? 4 : 5)) {
          throw const LocalDataCorruptException();
        }
        if (root['version'] == 2) {
          _versions = Map<String, int>.from(root['versions'] as Map);
          if (_versions.values.any((v) => v < 1)) {
            throw const LocalDataCorruptException();
          }
        }
        _epoch = root['epoch'] as int;
        _namespace = root['namespace'] as String;
        _entries = Map<String, Object?>.from(root['entries'] as Map);
      }
    } catch (_) {
      _corrupt = true;
    }
  }

  final bool coordinated;
  Map<String, int> _versions = {};
  final LocalDataBackend backend;

  String _encode(Map<String, Object?> entries, Map<String, int> versions) =>
      jsonEncode({
        'version': coordinated ? 2 : 1,
        'epoch': _epoch,
        'namespace': _namespace,
        'entries': entries,
        if (coordinated) 'versions': versions,
      });

  /// Called under the bootstrap lock so first visits agree on the scope.
  Future<void> initializeLocked() async {
    if (backend.readString(key) == null &&
        !await backend.writeString(key, _encode(_entries, _versions))) {
      throw const LocalDataWriteException();
    }
  }

  Future<LocalDataStore> _fresh({bool reset = false}) async {
    final source = backend;
    if (source is SharedPreferencesLocalBackend) await source.prefs.reload();
    final disk = LocalDataStore(backend: backend, key: key, coordinated: true);
    if (reset && _corrupt && disk._corrupt) return disk;
    disk._checkReadable();
    if (disk.namespace != _namespace || (!reset && disk.epoch != _epoch)) {
      throw const LocalDataResetException();
    }
    return disk;
  }

  final String key;
  Map<String, Object?> _entries = {};
  String _namespace = newLocalId();
  int _epoch = 0;
  int _revision = 0;
  bool _corrupt = false;
  bool _resetting = false;
  bool _resetFailed = false;
  bool _disposed = false;
  Future<void> _tail = Future.value();
  Future<void>? _resetFuture;
  final Map<String, int> _reservedRevisions = {};

  int get epoch => _epoch;
  int get revision => _revision;
  String get namespace => _namespace;
  bool get resetting => _resetting;

  int reserveRevision(String entryKey, int minimum) {
    _checkReadable();
    final prior = _reservedRevisions[entryKey] ?? 0;
    final stored = _entries[entryKey];
    final persisted = stored is Map && stored['revision'] is int
        ? stored['revision'] as int
        : 0;
    return _reservedRevisions[entryKey] =
        max(max(prior, persisted), minimum) + 1;
  }

  void _checkReadable() {
    if (_resetting || _resetFailed) throw const LocalDataResetException();
    if (_corrupt) throw const LocalDataCorruptException();
  }

  Object? read(String entryKey) {
    _checkReadable();
    return _clone(_entries[entryKey]);
  }

  // Opt-in sentinel for a key with no value AND no version history.
  // Existing callers keep their null semantics, including draft deletions.
  Object? _snapshot(String key, Object? neverWritten) =>
      !_entries.containsKey(key) && !_versions.containsKey(key)
      ? neverWritten
      : _clone(_entries[key]);

  /// Explicitly adopt one record under the document lock. Never rebase
  /// unrelated drafts, which must retain their conflict checks.
  Future<Object?> refreshEntry(
    String entryKey, {
    required int expectedEpoch,
    Object? neverWritten,
  }) => run(() {
    _checkReadable();
    final disk = _locked;
    if (disk != null) {
      final version = disk._versions[entryKey];
      if (version == null) {
        _versions.remove(entryKey);
      } else {
        _versions[entryKey] = version;
      }
      if (disk._entries.containsKey(entryKey)) {
        _entries[entryKey] = disk.read(entryKey);
      } else {
        _entries.remove(entryKey);
      }
    }
    return _snapshot(entryKey, neverWritten);
  }, expectedEpoch: expectedEpoch);

  /// Captures the epoch when called, rather than when the queued task starts.
  Future<T> run<T>(FutureOr<T> Function() action, {int? expectedEpoch}) {
    final capturedEpoch = expectedEpoch ?? _epoch;
    if (_resetting || _resetFailed || capturedEpoch != _epoch) {
      return Future.error(const LocalDataResetException());
    }
    final result = _tail.then((_) async {
      if (capturedEpoch != _epoch) {
        throw const LocalDataResetException();
      }
      final value = coordinated
          ? await withDocumentLock(() async {
              if (capturedEpoch != _epoch) {
                throw const LocalDataResetException();
              }
              final disk = await _fresh();
              if (capturedEpoch != _epoch) {
                throw const LocalDataResetException();
              }
              _locked = disk;
              try {
                return await action();
              } finally {
                _locked = null;
                disk.dispose();
              }
            })
          : await action();
      if (capturedEpoch != _epoch) {
        throw const LocalDataResetException();
      }
      return value;
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  LocalDataStore? _locked;

  Future<T> mutate<T>(
    String entryKey,
    LocalDataMutation<T> Function(Object?) update, {
    int? expectedEpoch,
    Object? neverWritten,
  }) {
    final capturedEpoch = expectedEpoch ?? _epoch;
    return run(() async {
      _checkReadable();
      final disk = _locked ?? this;
      // Keep each editor's version, even after deletion. Saving another key
      // must not silently rebase an outdated editor.
      if (disk._versions[entryKey] != _versions[entryKey]) {
        throw const LocalDataConflictException();
      }
      final mutation = update(disk._snapshot(entryKey, neverWritten));
      final next = Map<String, Object?>.from(disk._entries);
      if (mutation.value == null) {
        next.remove(entryKey);
      } else {
        next[entryKey] = _clone(mutation.value);
      }
      final versions = Map<String, int>.from(disk._versions);
      if (coordinated) versions[entryKey] = (versions[entryKey] ?? 0) + 1;
      final encoded = _encode(next, versions);
      if (!await backend.writeString(key, encoded)) {
        throw const LocalDataWriteException();
      }
      if (capturedEpoch != _epoch) {
        throw const LocalDataResetException();
      }
      if (coordinated) {
        _versions[entryKey] = versions[entryKey]!;
        if (next.containsKey(entryKey)) {
          _entries[entryKey] = next[entryKey];
        } else {
          _entries.remove(entryKey);
        }
      } else {
        _entries = next;
      }
      _revision++;
      _notify();
      return mutation.result;
    }, expectedEpoch: capturedEpoch);
  }

  Future<void> flush() => _tail;

  void invalidateForReset() {
    _epoch++;
    _resetFailed = true;
    _notify();
  }

  /// Immediately invalidates old work, then clears after any in-flight write.
  /// A failed reset blocks new writes until reset is retried successfully.
  Future<void> reset({Future<void> Function()? afterClear}) {
    if (_resetting) return _resetFuture!;
    _epoch++;
    _resetting = true;
    _resetFailed = false;
    final result = _tail.then((_) async {
      try {
        Future<void> clear() async {
          if (coordinated) {
            final disk = await _fresh(reset: true);
            disk.dispose();
          }
          if (!await backend.clear()) throw const LocalDataWriteException();
          _entries = {};
          _versions.clear();
          _reservedRevisions.clear();
          _namespace = newLocalId();
          _corrupt = false;
          if (coordinated && !await backend.writeString(key, _encode({}, {}))) {
            throw const LocalDataWriteException();
          }
          await afterClear?.call();
        }

        if (coordinated) {
          await withDocumentLock(clear);
        } else {
          await clear();
        }
        _revision++;
      } catch (_) {
        _resetFailed = true;
        rethrow;
      } finally {
        _resetting = false;
        _notify();
      }
    });
    _resetFuture = result;
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _notify();
    return result;
  }

  static Object? _clone(Object? value) =>
      value == null ? null : jsonDecode(jsonEncode(value));

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
