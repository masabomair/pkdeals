import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One past notification, kept on the phone so the bell can list it.
class InboxItem {
  final String title, body;

  /// What tapping it opens: `deal:<id>` for a saved item, a brand id for a
  /// sale alert, or '' for nothing.
  final String open;
  final int time; // milliseconds since epoch

  const InboxItem(this.title, this.body, this.open, this.time);

  Map<String, dynamic> toJson() => {
    't': title,
    'b': body,
    'o': open,
    'at': time,
  };

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
    j['t'] as String? ?? '',
    j['b'] as String? ?? '',
    j['o'] as String? ?? '',
    j['at'] as int? ?? 0,
  );

  DateTime get at => DateTime.fromMillisecondsSinceEpoch(time);
}

/// Notification history. Written by the app, the hourly background check
/// and the push handler (each may run in its own isolate, so every write
/// reloads first and they don't overwrite each other).
class Inbox {
  static const _key = 'inbox';
  static const _seenKey = 'inboxSeen';
  static const max = 60;

  /// Number of items newer than the last time the inbox was opened.
  static final unread = ValueNotifier<int>(0);

  static Future<List<InboxItem>> items() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    return _read(p);
  }

  static List<InboxItem> _read(SharedPreferences p) => [
    for (final s in p.getStringList(_key) ?? const <String>[])
      InboxItem.fromJson(jsonDecode(s) as Map<String, dynamic>),
  ];

  static Future<void> add(String title, String body, String open) async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final list = p.getStringList(_key) ?? <String>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    // the same alert twice within a minute (push + local) is kept once
    if (list.isNotEmpty) {
      final last = InboxItem.fromJson(jsonDecode(list.first));
      if (last.title == title && now - last.time < 60000) return;
    }
    list.insert(0, jsonEncode(InboxItem(title, body, open, now).toJson()));
    await p.setStringList(_key, list.take(max).toList());
    await refreshUnread(p);
  }

  static Future<void> refreshUnread([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (prefs == null) await p.reload();
    final seen = p.getInt(_seenKey) ?? 0;
    unread.value = _read(p).where((i) => i.time > seen).length;
  }

  static Future<void> markAllRead() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_seenKey, DateTime.now().millisecondsSinceEpoch);
    unread.value = 0;
  }

  static Future<int> lastSeen() async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(_seenKey) ?? 0;
  }

  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
    unread.value = 0;
  }
}
