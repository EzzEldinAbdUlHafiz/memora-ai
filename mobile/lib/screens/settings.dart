import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../queue.dart';
import '../theme.dart';
import 'welcome.dart';

class Settings extends StatefulWidget {
  const Settings({super.key, required this.api, required this.queue});
  final Api api;
  final UploadQueue queue;
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  List<Json> connections = [];
  @override
  void initState() { super.initState(); unawaited(load()); }
  Future<void> load() async {
    try { final r = await widget.api.list('/connections'); if (mounted) setState(() => connections = r); } on ApiError { /* the section stays empty */ }
  }
  Future<void> act(Future<void> Function() f) async {
    try { await f(); } on ApiError catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }
  Future<bool> confirm(String title, String body, String action) async => await showDialog<bool>(context: context, builder: (d) => AlertDialog(
    title: Text(title), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(d, true), child: Text(action))],
  )) ?? false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), api = widget.api, me = api.me;
    final mcp = '${api.base}/mcp';
    Widget heading(String x) => Padding(padding: const EdgeInsets.fromLTRB(16, 24, 16, 4), child: Text(x, style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary)));
    return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
      ListTile(leading: const Icon(Icons.person_outline), title: Text(me?['name'] as String? ?? ''), subtitle: Text(me?['email'] as String? ?? '')),
      heading('Summary language'),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: SegmentedButton<String>(
        segments: const [ButtonSegment(value: 'auto', label: Text('As spoken')), ButtonSegment(value: 'ar', label: Text('العربية')), ButtonSegment(value: 'en', label: Text('English'))],
        selected: {me?['summary_language'] as String? ?? 'auto'},
        onSelectionChanged: (s) => act(() async { await api.call('PATCH', '/me', body: {'summary_language': s.first}); await api.refreshMe(); }),
      )),
      heading('AI assistants'),
      ListTile(leading: const Icon(Icons.link), title: const Text('Connect an assistant'), subtitle: Text('Add this address in Claude or another assistant, then sign in.\n$mcp'), isThreeLine: true, trailing: IconButton(tooltip: 'Copy address', icon: const Icon(Icons.copy_rounded), onPressed: () async {
        await Clipboard.setData(ClipboardData(text: mcp));
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Address copied')));
      })),
      for (final c in connections) ListTile(leading: const Icon(Icons.smart_toy_outlined), title: Text(c['name'] as String), subtitle: Text('Can read all your workspaces · connected ${day(c['created_at'] as String)}'), trailing: TextButton(
        onPressed: () => act(() async { await api.call('DELETE', '/connections/${c['id']}'); await load(); }), child: const Text('Disconnect'),
      )),
      heading('Privacy'),
      ListTile(leading: const Icon(Icons.shield_outlined), title: const Text('Privacy policy'), onTap: () => openLegal(context, 'privacy')),
      ListTile(leading: const Icon(Icons.description_outlined), title: const Text('Terms of use'), onTap: () => openLegal(context, 'terms')),
      heading('Account'),
      ListTile(leading: const Icon(Icons.logout), title: const Text('Sign out'), onTap: () async {
        final n = widget.queue.items.length;
        if (n == 0 || await confirm('Sign out?', '$n recording${n == 1 ? ' has' : 's have'} not been uploaded. They stay on this phone until you sign in again.', 'Sign out')) await api.signOut();
      }),
      ListTile(leading: Icon(Icons.delete_forever_outlined, color: t.colorScheme.error), title: Text('Delete account', style: TextStyle(color: t.colorScheme.error)), onTap: () async {
        if (!await confirm('Delete your account?', 'This permanently deletes your account, both workspaces and every memory in them.', 'Delete everything')) return;
        await act(() async { await api.deleteAccount(); for (final i in [...widget.queue.items]) { await widget.queue.remove(i.audio); } });
      }),
    ]);
  }
}
