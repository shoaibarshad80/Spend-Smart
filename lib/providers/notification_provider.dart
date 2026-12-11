import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/app_notification.dart';
import '../core/services/supabase_service.dart';
import '../data/repositories/notification_repository.dart';

class NotificationProvider extends ChangeNotifier {
  NotificationProvider() {
    _loadFromSupabase();
    _listenRemote();
  }

  // No mock notifications — the inbox starts empty and fills from app
  // alerts (or the Supabase `notifications` table when configured).
  List<AppNotification> _items = <AppNotification>[];

  List<AppNotification> get items => List.unmodifiable(_items);

  // ---------- Supabase sync ----------
  final NotificationRepository _repo = NotificationRepository();

  /// Replaces the sample notifications with cloud rows once Supabase is
  /// ready. An empty cloud table keeps the built-in sample data.
  Future<void> _loadFromSupabase() async {
    if (!SupabaseService.instance.isReady) return;
    final rows = await _repo.loadAll();
    if (rows.isNotEmpty) {
      _items = rows;
      notifyListeners();
    }
  }

  // ---------- Live sync (Supabase Realtime) ----------
  StreamSubscription<String>? _remoteSub;
  Timer? _reloadDebounce;

  /// Refreshes this provider whenever its cloud table changes — edits
  /// made on another device show up here live.
  void _listenRemote() {
    if (!SupabaseService.instance.isReady) return;
    _remoteSub = SupabaseService.instance.tableChanges
        .where((table) => table == 'notifications')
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

  int get unreadCount => _items.where((n) => !n.isRead).length;

  /// Appends a LIVE notification at the top of the list (unread) and
  /// mirrors it to Supabase when configured. Used by SmartAlerts so the
  /// app now generates real notifications (budget thresholds, savings
  /// reminders, goal milestones) instead of only shipping sample rows.
  void push(
    NotificationType type, {
    required String title,
    required String body,
    required IconData icon,
    required Color color,
    String timeAgo = 'Just now',
  }) {
    final n = AppNotification(
      id: 'n${DateTime.now().millisecondsSinceEpoch}',
      type: type,
      title: title,
      body: body,
      timeAgo: timeAgo,
      icon: icon,
      color: color,
    );
    _items.insert(0, n);
    unawaited(_repo.upsert(n));
    notifyListeners();
  }

  void markAllRead() {
    _items = _items.map((n) => n.copyWith(isRead: true)).toList();
    unawaited(_repo.markAllRead());
    notifyListeners();
  }

  void markRead(String id) {
    final i = _items.indexWhere((n) => n.id == id);
    if (i >= 0 && !_items[i].isRead) {
      _items[i] = _items[i].copyWith(isRead: true);
      unawaited(_repo.markRead(id));
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _remoteSub?.cancel();
    _reloadDebounce?.cancel();
    super.dispose();
  }
}
