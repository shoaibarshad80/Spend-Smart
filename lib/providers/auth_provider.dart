import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/cloud_settings.dart';
import '../core/services/supabase_service.dart';
import '../core/utils/in_app_browser.dart';
import '../data/repositories/profile_repository.dart';
import '../models/user_profile.dart';

/// Account store for the login → register → dashboard flow.
///
/// Two modes:
/// - **Supabase mode** (project configured): real auth through Supabase
///   Auth — email + password sign-in/sign-up and "Continue with Google"
///   OAuth. Every signed-in account gets its own data, scoped server-side
///   by Row Level Security (see supabase/schema.sql).
/// - **Local demo mode** (no credentials configured): accounts live in
///   SharedPreferences (email → name + salted password hash) exactly as
///   before, so the app keeps working fully offline.
///
/// In BOTH modes the current session email is also mirrored into
/// SharedPreferences under [sessionKey], because the splash screen reads
/// that key directly (no provider) to decide whether to open the app.
/// Cloud sessions are published by the Supabase auth-state listener, so
/// an OAuth return (Continue with Google) logs the user in with no extra
/// wiring in the screens.
class AuthProvider extends ChangeNotifier {
  static const _kUsers = 'spendsmart.users';

  /// Public so the splash screen can read the session flag directly
  /// from SharedPreferences without depending on provider timing.
  static const sessionKey = 'spendsmart.session';

  /// One-time flag: has the user completed the first-run setup that
  /// asks for income / budget (the screen right after register)?
  static const setupDoneKey = 'spendsmart.setup_done';

  String? _sessionEmail;
  String _cachedName = '';
  String _avatarUrl = '';
  bool _setupDone = false;
  bool _ready = false;
  bool _cloudAccount = false;
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<void>? _settingsSub;

  AuthProvider() {
    _restore();
    _listenCloudAuth();
  }

  String? get sessionEmail => _sessionEmail;

  bool get isLoggedIn => _sessionEmail != null;

  bool get isSetupDone => _setupDone;

  bool get isReady => _ready;

  /// True when the signed-in account is a real Supabase Auth account
  /// (email/password or Google) rather than a local demo account.
  bool get isCloudAccount => _cloudAccount;

  /// Display name stored for the logged-in account (empty when
  /// unknown) — used to greet the user after a login without asking
  /// them to type their name again.
  String get accountName => _cachedName;

  /// Avatar URL provided by OAuth (e.g. Google) when available.
  String get accountAvatarUrl => _avatarUrl;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _sessionEmail = prefs.getString(sessionKey);
      _setupDone = prefs.getBool(setupDoneKey) ?? false;
      if (_sessionEmail != null) {
        final account = _readUsers(prefs)[_sessionEmail];
        _cachedName = (account?['name'] ?? '') as String;
      }
      // The setup flag is an account setting: adopt the cloud value if
      // the account has one (e.g. setup finished on another device), so
      // a new device is not asked the setup questions again.
      final settings = CloudSettings.instance;
      await settings.ensureLoaded();
      final cloudFlag = settings.getBool(SettingKeys.setupDone);
      if (cloudFlag != null && cloudFlag != _setupDone) {
        _setupDone = cloudFlag;
        await prefs.setBool(setupDoneKey, cloudFlag);
      }
      _settingsSub = settings.changes.listen((_) async {
        final flag = settings.getBool(SettingKeys.setupDone);
        if (flag != null && flag != _setupDone) {
          _setupDone = flag;
          final p = await SharedPreferences.getInstance();
          await p.setBool(setupDoneKey, flag);
          notifyListeners();
        }
      });
    } catch (_) {
      _sessionEmail = null;
    }
    _ready = true;
    notifyListeners();
  }

  /// Mirrors the Supabase session into this provider: OAuth returns
  /// (Continue with Google) and restored cloud sessions log the user in
  /// automatically, without the screens having to know about Supabase.
  void _listenCloudAuth() {
    final client = SupabaseService.instance.client;
    if (client == null) return;
    _authSub = client.auth.onAuthStateChange.listen((state) {
      switch (state.event) {
        case AuthChangeEvent.initialSession:
        case AuthChangeEvent.signedIn:
          _adoptCloudUser(state.session?.user);
          break;
        case AuthChangeEvent.signedOut:
          // The cloud session ended — clear the gate (the local demo
          // account store is left untouched, so demo mode keeps working).
          if (_cloudAccount) {
            _cloudAccount = false;
            _sessionEmail = null;
            _cachedName = '';
            _avatarUrl = '';
            notifyListeners();
          }
          break;
        default:
          break;
      }
    });
  }

  Future<void> _adoptCloudUser(User? user) async {
    final email = user?.email?.trim().toLowerCase();
    if (email == null || email.isEmpty) return;
    final avatar = _avatarFromUser(user!);
    final changed =
        email != _sessionEmail ||
        !_cloudAccount ||
        (avatar.isNotEmpty && avatar != _avatarUrl);
    _cloudAccount = true;
    _sessionEmail = email;
    _cachedName = _displayName(user);
    if (avatar.isNotEmpty) _avatarUrl = avatar;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Splash reads [sessionKey] directly — keep it in sync so the
      // gate opens on the next launch without waiting for a provider.
      await prefs.setString(sessionKey, email);
    } catch (_) {
      // The in-memory session is still valid.
    }
    if (changed) {
      // Create the cloud profile or fill any missing Google details (name,
      // email, profile photo) without overwriting user-edited fields.
      unawaited(() async {
        final repo = ProfileRepository();
        final existing = await repo.load();
        if (existing == null) {
          await repo.save(
            UserProfile(
              fullName: _cachedName,
              email: email,
              avatarUrl: _avatarUrl,
            ),
          );
        } else {
          final nextName = existing.fullName.isEmpty
              ? _cachedName
              : existing.fullName;
          final nextEmail = existing.email.isEmpty ? email : existing.email;
          final nextAvatar = existing.avatarUrl.isEmpty
              ? _avatarUrl
              : existing.avatarUrl;
          if (nextName != existing.fullName ||
              nextEmail != existing.email ||
              nextAvatar != existing.avatarUrl) {
            await repo.save(
              existing.copyWith(
                fullName: nextName,
                email: nextEmail,
                avatarUrl: nextAvatar,
              ),
            );
          }
        }
      }());
      notifyListeners();
    }
  }

  /// Best-effort display name from the Supabase user record — the
  /// metadata set at sign-up (email/password) or provided by Google.
  String _displayName(User user) {
    final meta = user.userMetadata ?? const {};
    for (final key in const ['full_name', 'name', 'given_name']) {
      final value = meta[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return user.email ?? '';
  }

  /// Best-effort profile picture URL from OAuth metadata (Google sets
  /// `avatar_url` and/or `picture`).
  String _avatarFromUser(User user) {
    final meta = user.userMetadata ?? const {};
    for (final key in const ['avatar_url', 'picture']) {
      final value = meta[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return '';
  }

  /// Maps GoTrue errors to short, user-facing sentences.
  String _friendlyAuthError(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login credentials')) {
      return 'Incorrect email or password';
    }
    if (msg.contains('email not confirmed')) {
      return 'Please confirm your email first — check your inbox';
    }
    if (msg.contains('user already registered')) {
      return 'An account with this email already exists';
    }
    if (msg.contains('over_email_send_rate_limit') ||
        msg.contains('email rate limit')) {
      // Supabase's built-in email service allows only a couple of
      // messages per hour on the free plan — repeated sign-ups exhaust
      // it, and the window can be up to an hour, not a minute.
      return 'Email limit reached — the free plan sends only a few '
          'confirmation emails per hour. Use Continue with Google for '
          'now, or try again later.';
    }
    if (msg.contains('rate limit')) {
      return 'Too many attempts — please wait a minute and try again';
    }
    if (msg.contains('signups not allowed')) {
      return 'Sign-ups are disabled for this project';
    }
    return e.message;
  }

  /// Marks the first-run income/budget setup as completed — on this
  /// device and in the account's cloud settings, so other devices (and
  /// future logins) skip the setup instead of asking again.
  Future<void> markSetupDone() async {
    _setupDone = true;
    notifyListeners();
    unawaited(CloudSettings.instance.set(SettingKeys.setupDone, true));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(setupDoneKey, true);
    } catch (_) {
      // Keep the in-memory flag even if persistence fails.
    }
  }

  Future<void> _persistSession(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(sessionKey, key);
    } catch (_) {
      // The in-memory session is still valid for this run.
    }
  }

  /// Creates an account and signs the user in.
  /// Supabase mode first; falls back to the local store when no project
  /// is configured. Returns null on success, otherwise a user-facing
  /// error message.
  Future<String?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    final client = SupabaseService.instance.client;
    if (client != null) {
      try {
        final res = await client.auth.signUp(
          email: key,
          password: password,
          data: {'full_name': name.trim(), 'name': name.trim()},
        );
        final user = res.user;
        if (user == null) {
          return 'Could not create the account — please try again';
        }
        if (res.session == null) {
          // The project requires email confirmation — no session yet.
          return 'Account created! Please confirm your email (check your inbox), then log in.';
        }
        _cloudAccount = true;
        _sessionEmail = key;
        _cachedName = name.trim();
        // Create the profile row right away so the account shows up in
        // the database on first sign-up (fire-and-forget; the SyncQueue
        // retries if the network hiccups).
        unawaited(ProfileRepository().save(UserProfile(
          fullName: name.trim(),
          email: key,
        )));
        unawaited(_persistSession(key));
        notifyListeners();
        return null;
      } on AuthException catch (e) {
        return _friendlyAuthError(e);
      } catch (_) {
        return 'Could not reach the server — check your connection';
      }
    }
    // ---------- local demo mode ----------
    try {
      final prefs = await SharedPreferences.getInstance();
      final users = _readUsers(prefs);
      if (users.containsKey(key)) {
        return 'An account with this email already exists';
      }
      users[key] = {'name': name.trim(), 'hash': _hash(password, key)};
      await prefs.setString(_kUsers, jsonEncode(users));
      _cloudAccount = false;
      _sessionEmail = key;
      _cachedName = name.trim();
      await prefs.setString(sessionKey, key);
      notifyListeners();
      return null;
    } catch (_) {
      return 'Could not create the account (storage unavailable)';
    }
  }

  /// Verifies the credentials and opens a session.
  /// Returns null on success, otherwise a user-facing error message.
  Future<String?> login({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    final client = SupabaseService.instance.client;
    if (client != null) {
      try {
        final res = await client.auth.signInWithPassword(
          email: key,
          password: password,
        );
        final user = res.user;
        if (user == null) return 'Login failed — please try again';
        _cloudAccount = true;
        _sessionEmail = key;
        _cachedName = _displayName(user);
        unawaited(_persistSession(key));
        notifyListeners();
        return null;
      } on AuthException catch (e) {
        return _friendlyAuthError(e);
      } catch (_) {
        return 'Could not reach the server — check your connection';
      }
    }
    // ---------- local demo mode ----------
    try {
      final prefs = await SharedPreferences.getInstance();
      final users = _readUsers(prefs);
      final account = users[key];
      if (account == null) {
        return 'No account found for this email';
      }
      if (account['hash'] != _hash(password, key)) {
        return 'Incorrect password';
      }
      _cloudAccount = false;
      _sessionEmail = key;
      _cachedName = (account['name'] ?? '') as String;
      await prefs.setString(sessionKey, key);
      notifyListeners();
      return null;
    } catch (_) {
      return 'Could not log in (storage unavailable)';
    }
  }

  /// Starts the "Continue with Google" OAuth flow (Supabase Auth).
  ///
  /// - Web: the page redirects to the Google account chooser and back to
  ///   the app URL; Supabase picks the session up from the URL and the
  ///   auth-state listener completes the login.
  /// - Android/iOS: the browser opens and returns to the
  ///   `io.supabase.spendsmart://login-callback` deep link (intent
  ///   filter in AndroidManifest.xml).
  ///
  /// Returns null when the flow started, otherwise an error message.
  Future<String?> signInWithGoogle() async {
    final client = SupabaseService.instance.client;
    if (client == null) {
      return 'Google sign-in needs the Supabase project — see the README';
    }
    try {
      // Google rejects OAuth from embedded webviews (Instagram, WhatsApp,
      // TikTok, ...) with a cryptic generic "400 — request malformed"
      // page. Warn before launching instead of letting Google 400.
      if (kIsWeb && looksLikeInAppBrowser()) {
        return 'Google blocks sign-in inside in-app browsers — open this '
            'page in Chrome or Safari and tap Continue with Google again.';
      }
      final webRedirect = '${Uri.base.origin}${Uri.base.path}'
          .replaceFirst(RegExp(r'index\.html$'), '');
      await client.auth.signInWithOAuth(
        OAuthProvider.google,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
        redirectTo: kIsWeb
            ? webRedirect
            : 'io.supabase.spendsmart://login-callback',
      );
      return null;
    } on AuthException catch (e) {
      return _friendlyAuthError(e);
    } catch (_) {
      return 'Could not start Google sign-in';
    }
  }

  Future<void> logout() async {
    // End the cloud session too (no-op in local demo mode).
    final client = SupabaseService.instance.client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {
        // Still clear the local session below.
      }
    }
    _cloudAccount = false;
    // Drop this account's settings mirror + cached data from the device
    // (the cloud copies stay). The signedOut auth event triggers the
    // same reset — this covers demo mode, where no cloud session exists.
    await CloudSettings.instance.resetForSignOut();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(sessionKey);
    } catch (_) {
      // Even if persistence fails, clear the in-memory session.
    }
    _sessionEmail = null;
    _cachedName = '';
    notifyListeners();
  }

  Map<String, Map<String, dynamic>> _readUsers(SharedPreferences prefs) {
    final raw = prefs.getString(_kUsers);
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((k, v) => MapEntry(k, v as Map<String, dynamic>));
  }

  /// Demo-grade salted hash (FNV-1a). NOT cryptographic security — it
  /// only avoids storing raw passwords in preferences while no Supabase
  /// project is configured; with Supabase, real auth is used instead.
  String _hash(String password, String salt) {
    var h = 0x811c9dc5;
    for (final code in ('$salt:$password').codeUnits) {
      h ^= code;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _settingsSub?.cancel();
    super.dispose();
  }
}
