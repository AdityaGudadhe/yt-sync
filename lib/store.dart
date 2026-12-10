import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Account {
  String label; // short name used as the mirror prefix: label/Playlist
  final String channelId;
  String channelTitle;
  String refreshToken;
  String? likesPlaylistId;
  bool needsLogin;

  Account({
    required this.label,
    required this.channelId,
    required this.channelTitle,
    required this.refreshToken,
    this.likesPlaylistId,
    this.needsLogin = false,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'channelId': channelId,
        'channelTitle': channelTitle,
        'refreshToken': refreshToken,
        'likesPlaylistId': likesPlaylistId,
        'needsLogin': needsLogin,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        label: j['label'] as String,
        channelId: j['channelId'] as String,
        channelTitle: (j['channelTitle'] ?? '') as String,
        refreshToken: j['refreshToken'] as String,
        likesPlaylistId: j['likesPlaylistId'] as String?,
        needsLogin: (j['needsLogin'] ?? false) as bool,
      );
}

class AppState {
  List<Account> accounts = [];

  /// "targetChannel|sourceChannel|sourcePlaylistId" -> mirror playlist id.
  Map<String, String> mirrors = {};

  /// "targetChannel|videoId" YouTube refused to add (deleted, private,
  /// made-for-kids). Never retried, so they don't burn 50 units every sync.
  Set<String> refused = {};

  bool includeLikes = true;
  bool deleteRemoved = false;
  String quotaDay = '';
  int quotaUsed = 0;

  /// Quota resets at midnight Pacific; UTC-8 is close enough for a counter.
  void rollQuotaDay() {
    final pt = DateTime.now().toUtc().subtract(const Duration(hours: 8));
    final day = '${pt.year}-${pt.month}-${pt.day}';
    if (day != quotaDay) {
      quotaDay = day;
      quotaUsed = 0;
    }
  }

  Map<String, dynamic> toJson() => {
        'accounts': accounts.map((a) => a.toJson()).toList(),
        'mirrors': mirrors,
        'refused': refused.toList(),
        'includeLikes': includeLikes,
        'deleteRemoved': deleteRemoved,
        'quotaDay': quotaDay,
        'quotaUsed': quotaUsed,
      };

  static AppState fromJson(Map<String, dynamic> j) {
    final s = AppState();
    s.accounts = ((j['accounts'] as List?) ?? const [])
        .map((e) => Account.fromJson(e as Map<String, dynamic>))
        .toList();
    s.mirrors = Map<String, String>.from((j['mirrors'] as Map?) ?? const {});
    s.refused = ((j['refused'] as List?) ?? const []).cast<String>().toSet();
    s.includeLikes = (j['includeLikes'] ?? true) as bool;
    s.deleteRemoved = (j['deleteRemoved'] ?? false) as bool;
    s.quotaDay = (j['quotaDay'] ?? '') as String;
    s.quotaUsed = (j['quotaUsed'] ?? 0) as int;
    return s;
  }
}

/// Everything (including refresh tokens) lives in the phone's secure storage.
class Store {
  static const _key = 'yt_sync_state_v1';
  final _storage = const FlutterSecureStorage();
  Future<void> _last = Future.value();

  Future<AppState> load() async {
    final raw = await _storage.read(key: _key);
    final st = raw == null
        ? AppState()
        : AppState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    st.rollQuotaDay();
    return st;
  }

  /// Writes are chained so an older snapshot never overwrites a newer one.
  Future<void> save(AppState st) {
    final data = jsonEncode(st.toJson());
    _last = _last.then((_) => _storage.write(key: _key, value: data));
    return _last;
  }
}
