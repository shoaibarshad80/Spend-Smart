import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/supabase_config.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/sync_queue.dart';

/// Mirrors the user's preferences to the Supabase `user_settings` table:
/// one row per setting (key + JSON value), scoped to the signed-in user
/// by Row Level Security. That is what lets a new device restore the
/// savings plan, budget mode, theme, currency and the other settings
/// after a login.
class SettingsRepository {
  static const table = 'user_settings';

  /// Network calls must not hang a screen: a slow backend is treated
  /// like an unreachable one.
  static const _timeout = Duration(seconds: 8);

  SupabaseClient? get _client => SupabaseService.instance.client;

  /// The signed-in user's id (null until someone logs in).
  String? get _uid => _client?.auth.currentUser?.id;

  /// All of the signed-in user's settings as key → value, or null when
  /// they could not be read (offline, signed out, table missing).
  Future<Map<String, dynamic>?> loadAll() async {
    final client = _client;
    final uid = _uid;
    if (client == null || uid == null) return null;
    try {
      final rows = await client
          .from(table)
          .select('key, value')
          .eq('user_id', uid)
          .timeout(_timeout);
      return {for (final row in rows) row['key'] as String: row['value']};
    } catch (_) {
      return null;
    }
  }

  /// Stores one setting. Never throws: a write that cannot reach the
  /// backend is queued for replay.
  Future<void> set(String key, Object value) async {
    final client = _client;
    final uid = _uid;
    if (client == null) {
      // Backend not reachable yet — remember the write for later.
      if (SupabaseConfig.isConfigured) {
        SyncQueue.instance
            .enqueueUpsert(table, _row(key, value, uid), key: key);
      }
      return;
    }
    if (uid == null) return; // signed out — nothing to sync to
    final row = _row(key, value, uid);
    try {
      await client.from(table).upsert(row).timeout(_timeout);
    } catch (_) {
      SyncQueue.instance.enqueueUpsert(table, row, key: key);
    }
  }

  Map<String, dynamic> _row(String key, Object value, String? uid) => {
        if (uid != null) 'user_id': uid,
        'key': key,
        'value': value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}
