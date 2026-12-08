import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local-first account store for the login → register → dashboard flow.
///
/// Accounts live in SharedPreferences (email → name + salted password
/// hash) and a session key records who is currently logged in, so the
/// gate survives app restarts. This keeps the auth flow working fully
/// offline; when Supabase credentials are configured the auth can move
/// to Supabase Auth without touching the screens — this provider is
/// the only place that knows where accounts are stored.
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
  bool _setupDone = false;
  bool _ready = false;

  AuthProvider() {
    _restore();
  }

  String? get sessionEmail => _sessionEmail;

  bool get isLoggedIn => _sessionEmail != null;

  bool get isSetupDone => _setupDone;

  bool get isReady => _ready;

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _sessionEmail = prefs.getString(sessionKey);
      _setupDone = prefs.getBool(setupDoneKey) ?? false;
      if (_sessionEmail != null) {
        final account = _readUsers(prefs)[_sessionEmail];
        _cachedName = (account?['name'] ?? '') as String;
      }
    } catch (_) {
      _sessionEmail = null;
    }
    _ready = true;
    notifyListeners();
  }

  /// Marks the first-run income/budget setup as completed.
  Future<void> markSetupDone() async {
    if (_setupDone) return;
    _setupDone = true;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(setupDoneKey, true);
    } catch (_) {
      // Keep the in-memory flag even if persistence fails.
    }
  }

  /// Creates an account and signs the user in.
  /// Returns null on success, otherwise a user-facing error message.
  Future<String?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    try {
      final prefs = await SharedPreferences.getInstance();
      final users = _readUsers(prefs);
      if (users.containsKey(key)) {
        return 'An account with this email already exists';
      }
      users[key] = {'name': name.trim(), 'hash': _hash(password, key)};
      await prefs.setString(_kUsers, jsonEncode(users));
      await prefs.setString(sessionKey, key);
      _sessionEmail = key;
      _cachedName = name.trim();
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
      await prefs.setString(sessionKey, key);
      _sessionEmail = key;
      _cachedName = (account['name'] ?? '') as String;
      notifyListeners();
      return null;
    } catch (_) {
      return 'Could not log in (storage unavailable)';
    }
  }

  /// Display name stored for the logged-in account (empty when
  /// unknown) — used to greet the user after a login without asking
  /// them to type their name again.
  String get accountName => _cachedName;

  Future<void> logout() async {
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
  /// only avoids storing raw passwords in preferences. A production
  /// build would delegate all of this to Supabase Auth.
  String _hash(String password, String salt) {
    var h = 0x811c9dc5;
    for (final code in ('$salt:$password').codeUnits) {
      h ^= code;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h.toRadixString(16);
  }
}
