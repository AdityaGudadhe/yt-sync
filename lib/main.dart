import 'package:flutter/material.dart';

import 'auth.dart';
import 'store.dart';
import 'sync.dart';
import 'youtube.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'YT Sync',
        theme: ThemeData(colorSchemeSeed: Colors.red, useMaterial3: true),
        darkTheme: ThemeData(
            colorSchemeSeed: Colors.red,
            brightness: Brightness.dark,
            useMaterial3: true),
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _store = Store();
  AppState? _st;
  bool _syncing = false;
  final _logs = <String>[];

  @override
  void initState() {
    super.initState();
    _store.load().then((s) => setState(() => _st = s));
  }

  Future<void> _save() => _store.save(_st!);

  void _log(String m) {
    if (mounted) setState(() => _logs.add(m));
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String _defaultLabel(String title) {
    final first = title.trim().split(RegExp(r'\s+')).first.toLowerCase();
    return first.replaceAll('/', '-');
  }

  Future<String?> _askLabel(String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Short name for this account'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
              helperText: 'Its playlists show up as name/Playlist elsewhere'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, c.text.trim().replaceAll('/', '-')),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  /// Adds a new account, or refreshes the sign-in of one already added.
  Future<void> _signIn() async {
    final st = _st!;
    try {
      final r = await Auth.signIn();
      final ch = await YouTube(r.accessToken, (_) {}).myChannel();
      final id = ch['id'] as String;
      final title = (ch['snippet']?['title'] ?? '') as String;
      final likes = ch['contentDetails']?['relatedPlaylists']?['likes'] as String?;

      final known = st.accounts.where((a) => a.channelId == id).toList();
      if (known.isNotEmpty) {
        final a = known.first
          ..refreshToken = r.refreshToken
          ..needsLogin = false
          ..channelTitle = title
          ..likesPlaylistId = likes;
        _snack('${a.label} signed in again');
      } else {
        if (!mounted) return;
        var label = await _askLabel(_defaultLabel(title));
        if (label == null || label.isEmpty) label = _defaultLabel(title);
        st.accounts.add(Account(
          label: label,
          channelId: id,
          channelTitle: title,
          refreshToken: r.refreshToken,
          likesPlaylistId: likes,
        ));
      }
      await _save();
      if (mounted) setState(() {});
    } catch (e) {
      _snack('Sign-in failed: $e');
    }
  }

  Future<void> _accountAction(Account a, String action) async {
    final st = _st!;
    switch (action) {
      case 'rename':
        final l = await _askLabel(a.label);
        if (l != null && l.isNotEmpty) {
          setState(() => a.label = l);
          await _save();
          _snack('New mirrors will use "$l/". Existing ones keep their name.');
        }
      case 'relogin':
        await _signIn();
      case 'remove':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Remove ${a.label}?'),
            content: const Text(
                'Mirror playlists already on YouTube are left as they are.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Remove')),
            ],
          ),
        );
        if (ok == true) {
          setState(() {
            st.accounts.remove(a);
            st.mirrors.removeWhere(
                (k, _) => k.split('|').take(2).contains(a.channelId));
            st.refused.removeWhere((k) => k.startsWith('${a.channelId}|'));
          });
          await _save();
        }
    }
  }

  Future<void> _sync() async {
    final st = _st!;
    setState(() {
      _syncing = true;
      _logs.clear();
    });
    try {
      final s = await SyncEngine(st, _save, _log).run();
      _log('Added ${s.added} · removed ${s.removed} · '
          'new playlists ${s.created} · skipped ${s.skipped}');
    } catch (e) {
      _log('❌ $e');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _st;
    if (st == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('YT Sync')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Accounts', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final a in st.accounts)
            Card(
              child: ListTile(
                leading: Icon(
                  a.needsLogin ? Icons.error_outline : Icons.account_circle,
                  color: a.needsLogin ? Colors.orange : null,
                ),
                title: Text(a.label),
                subtitle: Text(a.needsLogin
                    ? '${a.channelTitle} · tap to sign in again'
                    : a.channelTitle),
                onTap: a.needsLogin && !_syncing ? _signIn : null,
                trailing: PopupMenuButton<String>(
                  enabled: !_syncing,
                  onSelected: (v) => _accountAction(a, v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'rename', child: Text('Rename')),
                    PopupMenuItem(value: 'relogin', child: Text('Sign in again')),
                    PopupMenuItem(value: 'remove', child: Text('Remove')),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _syncing ? null : _signIn,
            icon: const Icon(Icons.add),
            label: const Text('Add account'),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('Include liked videos'),
            subtitle: const Text('Big liked lists take days of quota at first'),
            value: st.includeLikes,
            onChanged: _syncing
                ? null
                : (v) {
                    setState(() => st.includeLikes = v);
                    _save();
                  },
          ),
          SwitchListTile(
            title: const Text('Remove videos removed at source'),
            subtitle: const Text('Off: mirrors only ever grow'),
            value: st.deleteRemoved,
            onChanged: _syncing
                ? null
                : (v) {
                    setState(() => st.deleteRemoved = v);
                    _save();
                  },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _syncing || st.accounts.length < 2 ? null : _sync,
            icon: _syncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
            label: Text(_syncing ? 'Syncing… keep the app open' : 'Sync'),
          ),
          const SizedBox(height: 6),
          Text(
            '≈ ${st.quotaUsed} / 10,000 quota units used today',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          if (_logs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(_logs.join('\n'),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
