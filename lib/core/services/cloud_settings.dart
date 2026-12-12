import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../../data/repositories/settings_repository.dart';
import 'supabase_service.dart';

/// One account setting: its key in the cloud `user_settings` table and
/// the SharedPreferences key that mirrors it on this device.
class SettingKey {
  const SettingKey(this.cloud, this.prefs);

  final String cloud;
  final String prefs;
}

/// Every preference that belongs to the account rather than to the
/// device. Each one is mirrored to the cloud, so a new device restores
/// it after a login.
class SettingKeys {
  SettingKeys._();

  static const themeMode = SettingKey('theme_mode', AppConstants.keyThemeMode);
  static const currency = SettingKey('currency', AppConstants.keyCurrency);
  static const language = SettingKey('language', AppConstants.keyLanguage);
  static const notifBudget =
      SettingKey('notif_budget', AppConstants.keyNotifBudget);
  static const notifLowBalance =
      SettingKey('notif_low_balance', AppConstants.keyNotifLowBalance);
  static const notifGoals =
      SettingKey('notif_goals', AppConstants.keyNotifGoals);
  static const notifSavings =
      SettingKey('notif_savings', AppConstants.keyNotifSavings);
  static const savingsEnabled =
      SettingKey('savings_enabled', AppConstants.keySavingsEnabled);
  static const savingsMonthly =
      SettingKey('savings_monthly', AppConstants.keySavingsMonthly);
  static const autoBudget =
      SettingKey('auto_budget', AppConstants.keyAutoBudget);
  static const setupDone = SettingKey('setup_done', AppConstants.keySetupDone);
  static const appLockPin =
      SettingKey('app_lock_pin_hash', AppConstants.keyAppLockPin);

  static const List<SettingKey> all = [
    themeMode,
    currency,
    language,
    notifBudget,
    notifLowBalance,
    notifGoals,
    notifSavings,
    savingsEnabled,
    savingsMonthly,
    autoBudget,
    setupDone,
    appLockPin,
  ];

  static SettingKey? byCloud(String cloud) {
    for (final key in all) {
      if (key.cloud == cloud) return key;
    }
    return null;
  }
}

/// Per-user settings that follow the account across devices.
///
/// Screens and providers keep reading plain values through [getBool],
/// [getDouble] and [getString]. Where a value comes from is decided
/// here:
///
/// - **Signed in, cloud reachable** — the account's cloud settings win
///   and are mirrored into SharedPreferences for the next offline start.
/// - **Signed in, cloud unreachable** — the mirror on this device is
///   used, so nothing is lost while offline.
/// - **No account** (demo mode / signed out) — the device copy is all
///   there is.
///
/// Writes go through [set], which updates the mirror first (instant,
/// works offline) and then the cloud; a write that cannot reach the
/// backend is queued by [SettingsRepository].
///
/// The mirror belongs to one account at a time (its user id is stored
/// under [AppConstants.keySettingsOwner]). When someone else signs in on
/// the same device, the previous account's copies are dropped first, so
/// one person's settings never leak into another's account.
class CloudSettings {
  CloudSettings._({
    SettingsRepository? repository,
    String? Function()? uid,
  })  : _repo = repository ?? SettingsRepository(),
        _debugUid = uid {
    _remoteSub = SupabaseService.instance.tableChanges
        .where((table) => table == SettingsRepository.table)
        .listen((_) => unawaited(reload()));
  }

  static CloudSettings _instance = CloudSettings._();

  static CloudSettings get instance => _instance;

  /// Test seam: swaps the session lookup and the backend so the merge
  /// rules can be exercised without a network.
  @visibleForTesting
  static void debugInstall({
    String? Function()? uid,
    SettingsRepository? repository,
  }) {
    _instance.disposeForTest();
    _instance = CloudSettings._(repository: repository, uid: uid);
  }

  @visibleForTesting
  static void debugUninstall() {
    _instance.disposeForTest();
    _instance = CloudSettings._();
  }

  /// How long a screen waits for the account's settings before it
  /// carries on with what is on the device.
  static const loadTimeout = Duration(seconds: 6);

  /// A failed read is not retried again for this long, so a screen that
  /// asks repeatedly while offline does not pile up requests.
  static const _retryAfter = Duration(seconds: 10);

  final SettingsRepository _repo;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Stands in for the Supabase session in tests (null in the app).
  final String? Function()? _debugUid;

  /// Emits whenever the account's settings may have changed: loaded
  /// from the cloud, changed on another device, or cleared on sign-out.
  /// Listeners re-read the values they care about.
  Stream<void> get changes => _changes.stream;

  Map<String, dynamic> _cloud = {};
  SharedPreferences? _prefs;
  String? _loadedUid;
  String? _attemptedUid;
  DateTime? _attemptedAt;
  final Set<String> _dirty = {};
  Future<bool>? _inFlight;
  String? _inFlightUid;
  StreamSubscription<String>? _remoteSub;

  String? get _uid => _debugUid != null
      ? _debugUid()
      : SupabaseService.instance.client?.auth.currentUser?.id;

  /// True when the settings in memory are the signed-in account's own:
  /// read from the cloud, or purely local because nobody is signed in
  /// (demo mode / signed out). False while the cloud has not answered.
  bool get isFresh {
    final uid = _uid;
    return uid == null || _loadedUid == uid;
  }

  /// Makes sure the signed-in account's settings have been read from
  /// the cloud once. Resolves true when the values are known to be the
  /// account's own, false when the cloud could not be reached and only
  /// the device copy is available. Never throws.
  Future<bool> ensureLoaded({bool force = false}) {
    final uid = _uid;
    if (uid == null) return _localOnly();
    if (_inFlight != null && _inFlightUid == uid) return _inFlight!;
    if (!force && _loadedUid == uid) return Future.value(true);
    final last = _attemptedAt;
    final failedRecently = _attemptedUid == uid &&
        last != null &&
        DateTime.now().difference(last) < _retryAfter;
    if (!force && failedRecently) return Future.value(false);
    final run = _load(uid);
    _inFlight = run;
    _inFlightUid = uid;
    return run.whenComplete(() {
      if (identical(_inFlight, run)) {
        _inFlight = null;
        _inFlightUid = null;
      }
    });  }

  /// Reads the account's settings again now — another device changed
  /// them, or the user just signed in.
  Future<bool> reload() => ensureLoaded(force: true);

  Future<bool> _localOnly() async {
    _prefs ??= await SharedPreferences.getInstance();
    return true;
  }

  Future<bool> _load(String uid) async {
    _attemptedUid = uid;
    _attemptedAt = DateTime.now();
    final prefs = _prefs = await SharedPreferences.getInstance();

    Map<String, dynamic>? cloud;
    try {
      cloud = await _repo.loadAll().timeout(loadTimeout);
    } on TimeoutException {
      cloud = null;
    }
    if (cloud == null) return false;
    // Someone else signed in while the read was running: its result
    // belongs to the previous account and must not be applied.
    if (_uid != uid) return false;

    final owner = prefs.getString(AppConstants.keySettingsOwner);
    final mine = owner == null || owner == uid;
    if (!mine) {
      // Another account used this device last — drop its local copies
      // (and any pending local dirties from before sign-in) so nothing
      // of theirs is adopted into this account.
      _dirty.clear();
      for (final key in SettingKeys.all) {
        await prefs.remove(key.prefs);
      }
    }

    // Settings changed on this device while the read was in flight are
    // newer than the cloud copy: keep them and push them up.
    for (final cloudKey in _dirty) {
      final key = SettingKeys.byCloud(cloudKey);
      final local = key == null ? null : _readLocal(prefs, key);
      if (local != null) cloud[cloudKey] = local;
    }

    _cloud = cloud;
    _loadedUid = uid;
    await prefs.setString(AppConstants.keySettingsOwner, uid);

    for (final key in SettingKeys.all) {
      final dirtyVal = _dirty.contains(key.cloud) ? _cloud[key.cloud] : null;
      if (dirtyVal != null) {
        unawaited(_repo.set(key.cloud, dirtyVal));
        continue;
      }
      final value = _cloud[key.cloud];
      if (value != null) {
        await _writeLocal(prefs, key, value);
      } else if (mine) {
        // The account has no cloud value for this setting yet: seed it
        // from this device so the user's other devices receive it.
        final local = _readLocal(prefs, key);
        if (local != null) {
          _cloud[key.cloud] = local;
          unawaited(_repo.set(key.cloud, local));
        }
      }
    }
    _dirty.clear();
    _changes.add(null);
    return true;
  }

  /// Stores [value] for the signed-in account: on this device first
  /// (instant, works offline), then in the cloud.
  Future<void> set(SettingKey key, Object value) async {
    _cloud[key.cloud] = value;
    if (_uid != null) _dirty.add(key.cloud);
    final prefs = _prefs = await SharedPreferences.getInstance();
    await _writeLocal(prefs, key, value);
    await _repo.set(key.cloud, value);
  }

  /// The cloud value when the account has one, otherwise the mirror on
  /// this device. Null when neither exists. Call [ensureLoaded] first —
  /// before that, only the mirror can be read.
  bool? getBool(SettingKey key) {
    final value = _cloudValue(key);
    if (value is bool) return value;
    return _prefs?.getBool(key.prefs);
  }

  double? getDouble(SettingKey key) {
    final value = _cloudValue(key);
    if (value is num) return value.toDouble();
    return _prefs?.getDouble(key.prefs);
  }

  String? getString(SettingKey key) {
    final value = _cloudValue(key);
    if (value is String) return value;
    return _prefs?.getString(key.prefs);
  }

  /// The account's cloud value, or null when there is none — or when
  /// the cloud copy in memory belongs to a different account than the
  /// one now signed in (it is replaced as soon as the new account's
  /// settings arrive).
  Object? _cloudValue(SettingKey key) {
    final uid = _uid;
    if (uid != null && _loadedUid != uid) return null;
    return _cloud[key.cloud];
  }

  /// Forgets the account's settings on this device (sign-out). The
  /// cloud copy is untouched; the next account starts clean.
  Future<void> resetForSignOut() async {
    _cloud = {};
    _loadedUid = null;
    _attemptedUid = null;
    _attemptedAt = null;
    _dirty.clear();
    _inFlight = null;
    _inFlightUid = null;
    final prefs = _prefs = await SharedPreferences.getInstance();
    for (final key in SettingKeys.all) {
      await prefs.remove(key.prefs);
    }
    for (final cache in AppConstants.cacheKeys) {
      await prefs.remove(cache);
    }
    await prefs.remove(AppConstants.keySettingsOwner);
    _changes.add(null);
  }

  Object? _readLocal(SharedPreferences prefs, SettingKey key) =>
      prefs.get(key.prefs);

  Future<void> _writeLocal(
    SharedPreferences prefs,
    SettingKey key,
    Object value,
  ) {
    if (value is bool) return prefs.setBool(key.prefs, value);
    if (value is num) return prefs.setDouble(key.prefs, value.toDouble());
    return prefs.setString(key.prefs, '$value');
  }

  @visibleForTesting
  void disposeForTest() {
    _remoteSub?.cancel();
  }
}