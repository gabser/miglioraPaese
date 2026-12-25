import 'package:fanta_comune/core/persistence/document_lock.dart';
import 'package:flutter/foundation.dart';

import 'dart:convert';

import 'package:fanta_comune/core/persistence/local_data_store.dart';
import 'package:fanta_comune/core/persistence/browser_namespace.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fanta_comune/features/profile/domain/perspective_role.dart';

/// Wrapper semplice attorno a [SharedPreferences] per le preferenze locali,
/// utilizzato anche per notificare i listener quando cambiano i dati.
class AppPrefs extends ChangeNotifier {
  /// Crea un'istanza usando le [SharedPreferences] già disponibili.
  AppPrefs(this._prefs, {LocalDataStore? dataStore}) {
    final key = kIsWeb ? _isolatedKey : _legacyKey;
    localData =
        dataStore ??
        LocalDataStore(
          backend: SharedPreferencesLocalBackend(
            _prefs,
            resetKeyPrefixes: {'fantasy_receipt_'},
            resetKeys: {
              // Never remove the cutover marker. Reset replaces the isolated
              // document with an empty generation under the same lock.
              _legacyKey,
              if (kIsWeb) 'user_id',
              _motionDemoKey,
              _municipalityKey,
              _cynicOnboardingKey,
              _warmWelcomeKey,
              _lastSuggestedAtKey,
              _userIdKey,
              _activePerspectiveKey,
              _perspectiveChangesKey,
              _lastSeenTurnIdKey,
              _insightSignaturesKey,
              _fantasyStateKey,
              _fantasyDemoArchiveKey,
              ..._prefs.getKeys().where(
                (key) => key.startsWith('fantasy_receipt_'),
              ),
            },
          ),
          key: key,
        );
  }

  final SharedPreferences _prefs;
  late final LocalDataStore localData;

  static const _motionDemoKey = 'motion_demo_enabled';
  static const _municipalityKey = 'municipality_id';
  static const _cynicOnboardingKey = 'has_seen_cynic_onboarding';
  static const _warmWelcomeKey = 'has_seen_warm_welcome';
  static const _lastSuggestedAtKey = 'last_suggested_at_millis';
  static const _userIdKey = kIsWeb ? 'sentinella_user_v3' : 'user_id';
  static String get _suffix =>
      base64Url.encode(utf8.encode(browserNamespace()));
  static String get _legacyKey => 'proposal_local_data_v1:$_suffix';
  static String get _isolatedKey => 'proposal_local_data_v3:$_suffix';
  static const _activePerspectiveKey = 'active_perspective';
  static const _perspectiveChangesKey = 'perspective_changes_count';
  static const _lastSeenTurnIdKey = 'last_seen_turn_id';
  static const _insightSignaturesKey = 'insight_signatures';
  static const _fantasyStateKey = 'fantasy_manager_state_v1';
  static const _fantasyDemoArchiveKey = 'fantasy_demo_archive_v1';

  /// Inizializza le preferenze condivise e restituisce il wrapper.
  static Future<AppPrefs> init() async {
    return kIsWeb ? withDocumentLock(_initialize) : _initialize();
  }

  static Future<AppPrefs> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (kIsWeb) {
      await prefs.reload();
    }
    final existingUserId = prefs.getString(_userIdKey);
    if (existingUserId == null || existingUserId.isEmpty) {
      final legacyId = kIsWeb && !prefs.containsKey(_isolatedKey)
          ? prefs.getString('user_id')
          : null;
      if (!await prefs.setString(
        _userIdKey,
        legacyId != null && legacyId.isNotEmpty
            ? legacyId
            : 'user_${newLocalId()}',
      )) {
        throw const LocalDataWriteException();
      }
    }
    if (kIsWeb) await adoptArchiveLocked(prefs, _legacyKey, _isolatedKey);
    final app = AppPrefs(prefs);
    if (kIsWeb) await app.localData.initializeLocked();
    return app;
  }

  /// One-way snapshot under the bootstrap Web Lock. The destination itself
  /// is the marker, including after reset. Never fall back on parse failure.
  /// Copy the original bytes so malformed entries remain recoverable.
  @visibleForTesting
  static Future<void> adoptArchiveLocked(
    SharedPreferences prefs,
    String legacy,
    String isolated,
  ) async {
    if (prefs.containsKey(isolated)) return;
    final snapshot = prefs.getString(legacy);
    if (snapshot != null && !await prefs.setString(isolated, snapshot)) {
      throw const LocalDataWriteException();
    }
  }

  /// Indica se l'utente ha attivato la demo di motion.
  bool get motionDemoEnabled => _prefs.getBool(_motionDemoKey) ?? false;

  /// Aggiorna la preferenza della demo di motion.
  Future<void> setMotionDemoEnabled(bool value) async {
    await _checkedWrite(() => _prefs.setBool(_motionDemoKey, value));
    notifyListeners();
  }

  /// Restituisce l'identificativo del Comune selezionato, se presente.
  String? get municipalityId => _prefs.getString(_municipalityKey);

  /// Imposta l'identificativo del Comune selezionato e notifica i listener.
  Future<void> setMunicipalityId(String municipalityId) async {
    await _checkedWrite(
      () => _prefs.setString(_municipalityKey, municipalityId),
    );
    notifyListeners();
  }

  /// Indica se l'utente ha completato l'onboarding "cinico".
  bool get hasSeenCynicOnboarding =>
      _prefs.getBool(_cynicOnboardingKey) ?? false;

  /// Aggiorna il flag di completamento dell'onboarding "cinico".
  Future<void> setHasSeenCynicOnboarding(bool value) async {
    await _checkedWrite(() => _prefs.setBool(_cynicOnboardingKey, value));
    notifyListeners();
  }

  /// Indica se l'utente ha completato il benvenuto "umano".
  bool get hasSeenWarmWelcome =>
      _prefs.getBool(_warmWelcomeKey) ?? hasSeenCynicOnboarding;

  /// Aggiorna il flag di completamento del benvenuto "umano".
  Future<void> setHasSeenWarmWelcome(bool value) async {
    await _checkedWrite(() => _prefs.setBool(_warmWelcomeKey, value));
    notifyListeners();
  }

  /// Identificativo stabile dell'utente locale.
  String get userId => _prefs.getString(_userIdKey) ?? 'user_local';

  /// Restituisce la lente attiva, se impostata.
  PerspectiveRole? getActivePerspective() {
    final raw = _prefs.getString(_activePerspectiveKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return PerspectiveRole.values.byName(raw);
    } catch (_) {
      return null;
    }
  }

  /// Aggiorna la lente attiva.
  Future<void> setActivePerspective(PerspectiveRole role) async {
    await _checkedWrite(
      () => _prefs.setString(_activePerspectiveKey, role.name),
    );
    notifyListeners();
  }

  /// Conta quante volte e' stata cambiata la lente.
  int get perspectiveChangesCount => _prefs.getInt(_perspectiveChangesKey) ?? 0;

  /// Incrementa il conteggio dei cambi di lente.
  Future<void> incrementPerspectiveChangesCount() async {
    final current = perspectiveChangesCount;
    await _checkedWrite(
      () => _prefs.setInt(_perspectiveChangesKey, current + 1),
    );
    notifyListeners();
  }

  /// Restituisce l'ultimo turno risolto che l'utente ha rivisitato.
  String? getLastSeenTurnId() => _prefs.getString(_lastSeenTurnIdKey);

  /// Salva l'ultimo turno risolto che l'utente ha rivisitato.
  Future<void> setLastSeenTurnId(String? value) async {
    if (value == null || value.isEmpty) {
      await _checkedWrite(() => _prefs.remove(_lastSeenTurnIdKey));
      notifyListeners();
      return;
    }
    await _checkedWrite(() => _prefs.setString(_lastSeenTurnIdKey, value));
    notifyListeners();
  }

  /// Recupera le firme degli insight viste dall'utente.
  Map<String, String> getInsightSignatures() {
    final raw = _prefs.getString(_insightSignaturesKey);
    if (raw == null || raw.isEmpty) return {};
    final entries = raw.split(';');
    final parsed = <String, String>{};
    for (final entry in entries) {
      final parts = entry.split('|');
      if (parts.length != 2) continue;
      parsed[parts[0]] = parts[1];
    }
    return parsed;
  }

  /// Salva le firme degli insight viste dall'utente.
  Future<void> setInsightSignatures(Map<String, String> signatures) async {
    if (signatures.isEmpty) {
      await _checkedWrite(() => _prefs.remove(_insightSignaturesKey));
      notifyListeners();
      return;
    }
    final encoded = signatures.entries
        .map((e) => '${e.key}|${e.value}')
        .join(';');
    await _checkedWrite(() => _prefs.setString(_insightSignaturesKey, encoded));
    notifyListeners();
  }

  /// Stato locale del prototipo Manager civico. Non contiene dati certificati.
  String? get fantasyStateJson => _prefs.getString(_fantasyStateKey);

  Future<void> setFantasyStateJson(String value) async {
    await _checkedWrite(() => _prefs.setString(_fantasyStateKey, value));
  }

  /// Previous demo games remain recoverable, independently of other local data.
  List<String>? _readFantasyDemoArchive() {
    final raw = _prefs.getString(_fantasyDemoArchiveKey);
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List).cast<String>().toList();
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  bool get fantasyDemoArchiveCorrupted => _readFantasyDemoArchive() == null;
  List<String> get fantasyDemoArchive => _readFantasyDemoArchive() ?? const [];

  Future<void> archiveFantasyDemo(String state) async {
    // Retain the original unreadable bytes as an opaque archive entry.
    final archive =
        _readFantasyDemoArchive() ??
        [_prefs.getString(_fantasyDemoArchiveKey)!];
    await _checkedWrite(
      () => _prefs.setString(
        _fantasyDemoArchiveKey,
        jsonEncode([...archive, state]),
      ),
    );
  }

  // Only an idempotent command receipt is stored remotely, never a draft or score.
  String? fantasyReceipt(String scope) =>
      _prefs.getString('fantasy_receipt_$scope');
  Future<void> setFantasyReceipt(String scope, String? value) async {
    await _checkedWrite(
      () => value == null
          ? _prefs.remove('fantasy_receipt_$scope')
          : _prefs.setString('fantasy_receipt_$scope', value),
    );
  }

  /// Data dell'ultima proposta inviata, se presente.
  DateTime? get lastSuggestedAt {
    final millis = _prefs.getInt(_lastSuggestedAtKey);
    if (millis == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  /// Aggiorna la data dell'ultima proposta inviata.
  Future<void> setLastSuggestedAt(DateTime value) async {
    await _checkedWrite(
      () => _prefs.setInt(_lastSuggestedAtKey, value.millisecondsSinceEpoch),
    );
    notifyListeners();
  }

  /// Verifica se e' possibile proporre un nuovo problema ora.
  bool canSuggestNow({Duration cooldown = const Duration(minutes: 5)}) {
    final last = lastSuggestedAt;
    if (last == null) return true;
    return DateTime.now().difference(last) > cooldown;
  }

  /// Cancella tutte le preferenze locali.
  void beginReset() => localData.invalidateForReset();

  Future<void> clearAll() async {
    beginReset();
    await _resetLocalData();
  }

  Future<void> _resetLocalData() async {
    await localData.reset(
      afterClear: () async {
        if (!await _prefs.setString(_userIdKey, 'user_${newLocalId()}')) {
          throw const LocalDataWriteException();
        }
      },
    );
    notifyListeners();
  }

  Future<void> _checkedWrite(Future<bool> Function() write) =>
      localData.run(() async {
        if (!await write()) {
          await _prefs.reload();
          throw const LocalDataWriteException();
        }
      });

  @override
  void dispose() {
    localData.dispose();
    super.dispose();
  }
}
