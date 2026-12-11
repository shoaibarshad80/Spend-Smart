import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/profile_repository.dart';
import '../models/user_profile.dart';

class UserProvider extends ChangeNotifier {
  /// Blank starting profile — no mock user data anywhere. The real
  /// profile is what the user registers/edits (or the Supabase
  /// `profiles` row once configured).
  static const _blankProfile = UserProfile(fullName: '', email: '');

  UserProfile _user = _blankProfile;
  UserProfile get user => _user;

  // ---------- Supabase sync ----------
  final ProfileRepository _repo = ProfileRepository();

  UserProvider() {
    // Prefer cloud data when Supabase is configured; otherwise keep the
    // existing SharedPreferences behaviour.
    if (SupabaseService.instance.isReady) {
      _loadFromSupabase();
    } else {
      _loadFromPrefs();
    }
    _listenRemote();
  }

  /// Replaces the prefs-backed profile with the cloud row once Supabase
  /// is ready.
  Future<void> _loadFromSupabase() async {
    final profile = await _repo.load();
    if (profile != null) {
      _user = profile;
      notifyListeners();
    }
  }

  /// Mirrors the current profile to Supabase (fire-and-forget).
  void _syncProfile() => unawaited(_repo.save(_user));

  // ---------- Live sync (Supabase Realtime) ----------
  StreamSubscription<String>? _remoteSub;
  Timer? _reloadDebounce;

  /// Refreshes this provider whenever its cloud table changes — edits
  /// made on another device show up here live.
  void _listenRemote() {
    if (!SupabaseService.instance.isReady) return;
    _remoteSub = SupabaseService.instance.tableChanges
        .where((table) => table == 'profiles')
        .listen((_) => _scheduleRemoteReload());
  }

  /// Coalesces bursts of change events into a single reload so a run of
  /// cloud updates only triggers one refresh.
  void _scheduleRemoteReload() {
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_loadFromSupabase());
    });
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString('user_fullName');
      if (name != null) {
        _user = UserProfile(
          fullName: name,
          email: prefs.getString('user_email') ?? _blankProfile.email,
          phone: prefs.getString('user_phone') ?? _blankProfile.phone,
          memberTier: prefs.getString('user_memberTier') ?? _blankProfile.memberTier,
          joinDate: prefs.getString('user_joinDate') ?? _blankProfile.joinDate,
          monthlyIncome: prefs.getDouble('user_monthlyIncome') ?? _blankProfile.monthlyIncome,
          occupation: prefs.getString('user_occupation') ?? _blankProfile.occupation,
          streakDays: prefs.getInt('user_streakDays') ?? _blankProfile.streakDays,
          healthScore: prefs.getInt('user_healthScore') ?? _blankProfile.healthScore,
          biometricsEnabled: prefs.getBool('user_biometricsEnabled') ?? false,
          appLockEnabled: prefs.getBool('user_appLockEnabled') ?? false,
        );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_fullName', _user.fullName);
      await prefs.setString('user_email', _user.email);
      await prefs.setString('user_phone', _user.phone);
      await prefs.setString('user_memberTier', _user.memberTier);
      await prefs.setString('user_joinDate', _user.joinDate);
      await prefs.setDouble('user_monthlyIncome', _user.monthlyIncome);
      await prefs.setString('user_occupation', _user.occupation);
      await prefs.setInt('user_streakDays', _user.streakDays);
      await prefs.setInt('user_healthScore', _user.healthScore);
      await prefs.setBool('user_biometricsEnabled', _user.biometricsEnabled);
      await prefs.setBool('user_appLockEnabled', _user.appLockEnabled);
    } catch (_) {}
  }

  void updateUser(UserProfile u) {
    _user = u;
    _saveToPrefs();
    _syncProfile();
    notifyListeners();
  }

  void toggleBiometrics(bool value) {
    _user = _user.copyWith(biometricsEnabled: value);
    _saveToPrefs();
    _syncProfile();
    notifyListeners();
  }

  void toggleAppLock(bool value) {
    _user = _user.copyWith(appLockEnabled: value);
    _saveToPrefs();
    _syncProfile();
    notifyListeners();
  }

  /// Logs the user out by resetting to the default blank session.
  void logout() {
    _user = const UserProfile(
      fullName: '',
      email: '',
      biometricsEnabled: false,
      appLockEnabled: false,
    );
    _saveToPrefs();
    _syncProfile();
    notifyListeners();
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }
}
