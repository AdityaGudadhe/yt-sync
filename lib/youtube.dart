import 'dart:convert';

import 'package:http/http.dart' as http;

/// The Cloud project's daily quota (shared by all your accounts) is used up.
class QuotaExhausted implements Exception {
  @override
  String toString() => 'Daily YouTube API quota used up';
}

class YtException implements Exception {
  final int status;
  final String reason;
  final String message;
  YtException(this.status, this.reason, this.message);

  factory YtException.from(http.Response r) {
    var reason = '';
    var msg = r.body;
    try {
      final e = (jsonDecode(r.body) as Map<String, dynamic>)['error']
          as Map<String, dynamic>;
      msg = (e['message'] ?? msg).toString();
      final errs = e['errors'] as List?;
      if (errs != null && errs.isNotEmpty) {
        reason = ((errs.first as Map)['reason'] ?? '').toString();
      }
    } catch (_) {}
    return YtException(r.statusCode, reason, msg);
  }

  @override
  String toString() => 'YouTube API $status $reason: $message';
}

class PlaylistItem {
  final String id; // playlist item id (needed to delete)
  final String videoId;
  final String title;
  PlaylistItem(this.id, this.videoId, this.title);

  bool get unavailable => title == 'Deleted video' || title == 'Private video';
}

/// Minimal YouTube Data API v3 client. Quota: reads cost 1 unit per page
/// of 50, every write costs 50 units, 10,000 units/day per Cloud project.
class YouTube {
  static const _base = 'https://www.googleapis.com/youtube/v3';
  final String token;
  final void Function(int units) onCost;
  YouTube(this.token, this.onCost);

  Future<Map<String, dynamic>> _call(
    String method,
    String path,
    Map<String, String> query,
    int cost, [
    Object? body,
  ]) async {
    final uri = Uri.parse('$_base/$path').replace(queryParameters: query);
    final headers = {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
    };
    for (var attempt = 0;; attempt++) {
      onCost(cost);
      final http.Response r;
      switch (method) {
        case 'POST':
          r = await http.post(uri, headers: headers, body: jsonEncode(body));
        case 'DELETE':
          r = await http.delete(uri, headers: headers);
        default:
          r = await http.get(uri, headers: headers);
      }
      if (r.statusCode >= 200 && r.statusCode < 300) {
        if (r.body.isEmpty) return <String, dynamic>{};
        return jsonDecode(r.body) as Map<String, dynamic>;
      }
      final e = YtException.from(r);
      if (e.reason == 'quotaExceeded' || e.reason == 'dailyLimitExceeded') {
        throw QuotaExhausted();
      }
      final retry = r.statusCode == 409 ||
          r.statusCode == 429 ||
          r.statusCode >= 500 ||
          e.reason == 'rateLimitExceeded';
      if (retry && attempt < 3) {
        await Future.delayed(Duration(seconds: 2 << attempt));
        continue;
      }
      throw e;
    }
  }

  Future<List<Map<String, dynamic>>> _all(
      String path, Map<String, String> query) async {
    final out = <Map<String, dynamic>>[];
    String? page;
    do {
      final q = <String, String>{...query, 'maxResults': '50'};
      if (page != null) q['pageToken'] = page;
      final res = await _call('GET', path, q, 1);
      out.addAll(((res['items'] as List?) ?? const [])
          .cast<Map<String, dynamic>>());
      page = res['nextPageToken'] as String?;
    } while (page != null);
    return out;
  }

  Future<Map<String, dynamic>> myChannel() async {
    final res = await _call('GET', 'channels',
        {'part': 'snippet,contentDetails', 'mine': 'true'}, 1);
    final items = (res['items'] as List?) ?? const [];
    if (items.isEmpty) {
      throw Exception(
          'This Google account has no YouTube channel. Create one in the YouTube app first.');
    }
    return items.first as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> myPlaylists() =>
      _all('playlists', {'part': 'snippet', 'mine': 'true'});

  Future<List<PlaylistItem>> playlistItems(String playlistId) async {
    final raw = await _all('playlistItems', {
      'part': 'snippet,contentDetails',
      'playlistId': playlistId,
      'fields': 'nextPageToken,items(id,snippet/title,contentDetails/videoId)',
    });
    return [
      for (final i in raw)
        PlaylistItem(
          i['id'] as String,
          (i['contentDetails']?['videoId'] ?? '') as String,
          (i['snippet']?['title'] ?? '') as String,
        ),
    ];
  }

  Future<String> createPlaylist(String title, String description) async {
    final res = await _call('POST', 'playlists', {'part': 'snippet,status'}, 50, {
      'snippet': {'title': title, 'description': description},
      'status': {'privacyStatus': 'private'},
    });
    return res['id'] as String;
  }

  Future<void> addVideo(String playlistId, String videoId) async {
    await _call('POST', 'playlistItems', {'part': 'snippet'}, 50, {
      'snippet': {
        'playlistId': playlistId,
        'resourceId': {'kind': 'youtube#video', 'videoId': videoId},
      },
    });
  }

  Future<void> removeItem(String itemId) async {
    await _call('DELETE', 'playlistItems', {'id': itemId}, 50);
  }
}
