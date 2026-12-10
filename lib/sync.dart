import 'auth.dart';
import 'config.dart';
import 'store.dart';
import 'youtube.dart';

class SyncStats {
  int added = 0, removed = 0, created = 0, skipped = 0;
}

class _Source {
  final String id;
  final String title;
  _Source(this.id, this.title);
}

/// For every account S and every other account T: each of S's playlists
/// (plus Liked videos) gets a private mirror on T named "S.label/Title",
/// and missing videos are added. Re-running is always safe: it diffs and
/// only writes what's missing, so a run cut short by quota just resumes.
class SyncEngine {
  final AppState st;
  final Future<void> Function() persist;
  final void Function(String) log;
  final stats = SyncStats();

  SyncEngine(this.st, this.persist, this.log);

  void _cost(int units) => st.quotaUsed += units;

  Future<SyncStats> run() async {
    st.rollQuotaDay();

    final clients = <String, YouTube>{};
    for (final a in st.accounts) {
      try {
        final token = await Auth.accessToken(a.refreshToken);
        a.needsLogin = false;
        clients[a.channelId] = YouTube(token, _cost);
      } catch (_) {
        a.needsLogin = true;
        log('⚠ ${a.label}: sign-in expired, skipped. Sign in again from its menu.');
      }
    }
    await persist();

    final active =
        st.accounts.where((a) => clients.containsKey(a.channelId)).toList();
    if (active.length < 2) {
      log('Need at least 2 signed-in accounts.');
      return stats;
    }

    final playlistCache = <String, List<Map<String, dynamic>>>{};
    try {
      for (final src in active) {
        final sy = clients[src.channelId]!;
        final sources = await _sources(src, sy);
        log('▶ ${src.label}: ${sources.length} playlists');
        for (final sp in sources) {
          final items = await sy.playlistItems(sp.id);
          for (final dst in active) {
            if (dst.channelId == src.channelId) continue;
            await _mirror(src, sp, items, dst, clients[dst.channelId]!,
                playlistCache);
          }
          await persist();
        }
      }
      log('✅ Done.');
    } on QuotaExhausted {
      log('⛔ Daily quota used up. Tap Sync again after 1:30 PM IST. '
          'It picks up where it stopped.');
    } finally {
      await persist();
    }
    return stats;
  }

  Future<List<_Source>> _sources(Account a, YouTube y) async {
    final out = <_Source>[];
    final likes = a.likesPlaylistId;
    if (st.includeLikes && likes != null && likes.isNotEmpty) {
      out.add(_Source(likes, 'Liked videos'));
    }
    for (final p in await y.myPlaylists()) {
      final sn = p['snippet'] as Map<String, dynamic>;
      final desc = (sn['description'] ?? '').toString();
      if (desc.contains(Config.mirrorMarker)) continue; // never mirror a mirror
      out.add(_Source(p['id'] as String, (sn['title'] ?? '').toString()));
    }
    return out;
  }

  Future<void> _mirror(
    Account src,
    _Source sp,
    List<PlaylistItem> srcItems,
    Account dst,
    YouTube dy,
    Map<String, List<Map<String, dynamic>>> cache,
  ) async {
    var title = '${src.label}/${sp.title}';
    if (title.length > 150) title = title.substring(0, 150);
    final key = '${dst.channelId}|${src.channelId}|${sp.id}';

    String? pid = st.mirrors[key];
    List<PlaylistItem> existing = [];

    if (pid != null) {
      try {
        existing = await dy.playlistItems(pid);
      } on YtException catch (e) {
        if (e.status != 404) rethrow;
        st.mirrors.remove(key); // mirror was deleted on YouTube; recreate
        pid = null;
      }
    }

    if (pid == null) {
      // Reuse a mirror with the same title (e.g. after reinstalling the app).
      final lists = cache[dst.channelId] ??= await dy.myPlaylists();
      String? found;
      for (final p in lists) {
        final sn = p['snippet'] as Map<String, dynamic>;
        if (sn['title'] == title &&
            (sn['description'] ?? '').toString().contains(Config.mirrorMarker)) {
          found = p['id'] as String;
          break;
        }
      }
      if (found != null) {
        pid = found;
        existing = await dy.playlistItems(found);
      } else {
        pid = await dy.createPlaylist(title,
            'Mirror of "${sp.title}" from ${src.label}. ${Config.mirrorMarker}');
        stats.created++;
        log('  + created "$title" on ${dst.label}');
      }
      st.mirrors[key] = pid;
      await persist();
    }
    final mirrorId = pid!;

    final have = existing.map((e) => e.videoId).toSet();
    var added = 0;
    for (final item in srcItems) {
      final v = item.videoId;
      if (v.isEmpty || item.unavailable || have.contains(v)) continue;
      final refusedKey = '${dst.channelId}|$v';
      if (st.refused.contains(refusedKey)) continue;
      try {
        await dy.addVideo(mirrorId, v);
        have.add(v);
        added++;
        stats.added++;
      } on YtException catch (e) {
        if (e.status == 400 || e.status == 403 || e.status == 404) {
          st.refused.add(refusedKey);
          stats.skipped++;
        } else {
          rethrow;
        }
      }
    }

    var removed = 0;
    if (st.deleteRemoved) {
      final want = srcItems.map((e) => e.videoId).toSet();
      for (final it in existing) {
        if (want.contains(it.videoId)) continue;
        try {
          await dy.removeItem(it.id);
          removed++;
          stats.removed++;
        } on YtException catch (e) {
          if (e.status != 404) rethrow;
        }
      }
    }

    if (added + removed > 0) {
      log('  ${dst.label} ← "$title": +$added −$removed');
    }
  }
}
