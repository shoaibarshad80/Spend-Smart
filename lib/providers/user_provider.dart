import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_constants.dart';
import '../core/services/cloud_settings.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/profile_repository.dart';
import '../models/user_profile.dart';

/// Owns the signed-in user's profile. Cloud-first when Supabase is
/// configured: the `profiles` row is the truth, SharedPreferences is
/// the offline mirror. Falls back to prefs-only in demo mode.
class UserProvider extends ChangeNotifier {
  /// Blank starting profile — no mock user data anywhere.
  static const _blankProfile = UserProfile(fullName: '', email: '');

  UserProfile _user = _blankProfile;
  UserProfile get user => _user;

  /// True once the profile is known for the signed-in account: read
  /// from the cloud, or from this device when no account is signed in.
  bool _loaded = false;
  bool get isLoaded => _loaded;

  // ---------- Supabase sync ----------
  final ProfileRepository _repo = ProfileRepository();

  UserProvider() {
    if (SupabaseService.instance.isReady) {
      _loadFromSupabase();
    } else {
      _loadFromPrefs();
    }
    _listenRemote();
    _settingsSub = CloudSettings.instance.changes.listen((_) {
      // The account changed (sign-in/sign-out): start over.
      if (SupabaseService.instance.isReady) {
        _loadFromSupabase();
      } else {
        _user = _blankProfile;
        _loaded = false;
        notifyListeners();
      }
    });
  }

  /// Replaces the prefs-backed profile with the cloud row once Supabase
  /// is ready, backfilling missing name/email/avatar from OAuth metadata
  /// (e.g. Google sign-in).
  Future<void> _loadFromSupabase() async {
    final profile = await _repo.load();
    final authUser = SupabaseService.instance.client?.auth.currentUser;
    final meta = authUser?.userMetadata ?? const <String, dynamic>{};

    String metaStr(List<String> keys) {
      for (final k in keys) {
        final v = meta[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final authEmail = authUser?.email?.trim() ?? '';
    final authName = metaStr(const ['full_name', 'name', 'given_name']);
    final authAvatar = metaStr(const ['avatar_url', 'picture']);

    if (profile != null) {
      final filled = profile.copyWith(
        fullName: profile.fullName.isEmpty && authName.isNotEmpty
            ? authName
            : profile.fullName,
        email: profile.email.isEmpty && authEmail.isNotEmpty
            ? authEmail
            : profile.email,
        avatarUrl: profile.avatarUrl.isEmpty && authAvatar.isNotEmpty
            ? authAvatar
            : profile.avatarUrl,
      );
      _user = filled;
      _loaded = true;
      unawaited(_saveAvatarUrl(filled.avatarUrl));
      if (filled.fullName != profile.fullName ||
          filled.email != profile.email ||
          filled.avatarUrl != profile.avatarUrl) {
        unawaited(_repo.save(filled));
      }
      notifyListeners();
    } else if (authUser != null) {
      final seeded = UserProfile(
        fullName: authName.isNotEmpty ? authName : authEmail,
        email: authEmail,
        avatarUrl: authAvatar,
      );
      _user = seeded;
      _loaded = true;
      unawaited(_saveAvatarUrl(seeded.avatarUrl));
      unawaited(_repo.save(seeded));
      notifyListeners();
    }
  }

  /// Mirrors the current profile to Supabase (fire-and-forget).
  void _syncProfile() => unawaited(_repo.save(_user));

  // ---------- Live sync (Supabase Realtime) ----------
  StreamSubscription<String>? _remoteSub;
  StreamSubscription<void>? _settingsSub;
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

  // ---------- Avatar ----------

  /// Picks a photo (gallery or camera) and uploads it to Supabase
  /// Storage. Returns null on success, otherwise a user-facing error.
  Future<String?> updateAvatarFrom(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return null; // user cancelled
      final client = SupabaseService.instance.client;
      final uid = client?.auth.currentUser?.id;
      if (client == null || uid == null) {
        return 'Sign in to sync your profile picture';
      }
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        return 'Image is too large — pick one under 5 MB';
      }
      const bucket = 'avatars';
      final path = '$uid/avatar';
      await client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              cacheControl: '0',
              contentType: picked.mimeType ?? 'image/jpeg',
              upsert: true,
            ),
          );
      // Cache-bust so every device picks up the new picture.
      final url =
          '${client.storage.from(bucket).getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
      _user = _user.copyWith(avatarUrl: url);
      await _saveToPrefs();
      await _repo.save(_user);
      notifyListeners();
      return null;
    } on StorageException catch (e) {
      return e.message.contains('not found')
          ? 'Storage is not set up yet — run the avatar section of supabase/schema.sql'
          : 'Upload failed: ${e.message}';
    } catch (_) {
      return 'Could not upload the picture — check your connection';
    }
  }

  Future<void> _saveAvatarUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (url.isEmpty) {
        await prefs.remove(AppConstants.keyAvatar);
      } else {
        await prefs.setString(AppConstants.keyAvatar, url);
      }
    } catch (_) {}
  }

  // ---------- prefs mirror ----------

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString('user_fullName');
      if (name != null) {
        _user = UserProfile(
          fullName: name,
          email: prefs.getString('user_email') ?? _blankProfile.email,
          phone: prefs.getString('user_phone') ?? _blankProfile.phone,
          memberTier:
              prefs.getString('user_memberTier') ?? _blankProfile.memberTier,
          joinDate: prefs.getString('user_joinDate') ?? _blankProfile.joinDate,
          monthlyIncome:
              prefs.getDouble('user_monthlyIncome') ?? _blankProfile.monthlyIncome,
          occupation:
              prefs.getString('user_occupation') ?? _blankProfile.occupation,
          streakDays: prefs.getInt('user_streakDays') ?? _blankProfile.streakDays,
          healthScore: prefs.getInt('user_healthScore') ?? _blankProfile.healthScore,
          biometricsEnabled: prefs.getBool('user_biometricsEnabled') ?? false,
          appLockEnabled: prefs.getBool('user_appLockEnabled') ?? false,
          avatarUrl: prefs.getString(AppConstants.keyAvatar) ?? '',
        );
        _loaded = true;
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
      await _saveAvatarUrl(_user.avatarUrl);
    } catch (_) {}
  }

  void updateUser(UserProfile u) {
    _user = u;
    _loaded = true;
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
  /// This account's cached data (profile, income, ledger, avatar) is
  /// dropped from the device — the cloud copies stay for the next login.
  void logout() {
    _user = _blankProfile;
    _loaded = false;
    _saveToPrefs();
    notifyListeners();
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _reloadDebounce?.cancel();
    _settingsSub?.cancel();
    super.dispose();
  }
}
