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
    try { await f(); } on ApiError catch (e) { if (mounted) say(context, e.message); }
  }
  Future<bool> confirm(String title, String body, String action) async => await showDialog<bool>(context: context, builder: (d) => AlertDialog(
    title: Text(title), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), TextButton(style: TextButton.styleFrom(foregroundColor: action == 'Sign out' ? null : d.color.error), onPressed: () => Navigator.pop(d, true), child: Text(action))],
  )) ?? false;

  Widget row(String label, VoidCallback onTap, {bool divided = false, bool opens = false, Color? color}) => Line(divided: divided, onTap: onTap,
    trailing: opens ? Padding(padding: const EdgeInsets.only(top: 12, right: 14), child: Icon(Icons.chevron_right_rounded, color: context.color.outline)) : null, children: [Text(label, style: TextStyle(color: color))]);

  @override
  Widget build(BuildContext context) {
    final text = context.text, c = context.color, api = widget.api;
    return Scaffold(appBar: AppBar(title: const Text('Settings')), body: SafeArea(top: false, child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: ListenableBuilder(listenable: api, builder: (context, _) {
      final me = api.me, mcp = '${api.base}/mcp', language = me?['summary_language'] as String? ?? 'auto';
      return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Line(children: [Text(me?['name'] as String? ?? '', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)), Text(me?['email'] as String? ?? '', style: text.bodySmall)]),
        const Heading('Write summaries in'),
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 0), child: DecoratedBox(decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)), child: Padding(padding: const EdgeInsets.all(3), child: Row(children: [
          for (final (value, name) in const [('auto', 'As spoken'), ('ar', 'العربية'), ('en', 'English')]) Expanded(child: Semantics(button: true, selected: language == value, child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: () => act(() async { await api.call('PATCH', '/me', body: {'summary_language': value}); await api.refreshMe(); }),
            child: AnimatedContainer(duration: context.motion(160), constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: language == value ? c.surfaceBright : c.surfaceBright.withValues(alpha: 0), borderRadius: BorderRadius.circular(9)),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: text.bodyMedium?.copyWith(fontWeight: language == value ? FontWeight.w600 : null, color: language == value ? null : c.onSurfaceVariant)))),
          ))),
        ])))),
        const Heading('AI assistants'),
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Add this address in Claude or another assistant, then sign in. It can read your memories, never change them.', style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 8),
          DecoratedBox(decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)), child: Row(children: [
            const SizedBox(width: 14), Expanded(child: Text(mcp, style: text.bodySmall?.copyWith(color: c.onSurface))),
            IconButton(tooltip: 'Copy address', icon: const Icon(Icons.copy_rounded, size: 20), onPressed: () async {
              await Clipboard.setData(ClipboardData(text: mcp));
              if (context.mounted) say(context, 'Address copied');
            }),
          ])),
        ])),
        for (final x in connections) Line(
          trailing: Padding(padding: const EdgeInsets.only(right: 8), child: TextButton(onPressed: () async {
            if (!await confirm('Disconnect ${x['name']}?', 'It will no longer be able to read your memories. You can connect it again later.', 'Disconnect')) return;
            await act(() async { await api.call('DELETE', '/connections/${x['id']}'); await load(); });
          }, child: const Text('Disconnect'))),
          children: [Text(x['name'] as String, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)), Text('Reads both workspaces, connected ${onDay(x['created_at'] as String)}', style: text.bodySmall)],
        ),
        const Heading('Privacy'),
        row('Privacy policy', () => openLegal(context, 'privacy'), opens: true),
        row('Terms of use', () => openLegal(context, 'terms'), opens: true, divided: true),
        row('Open-source licences', () => showLicensePage(context: context, applicationName: 'MEMORA AI'), opens: true, divided: true),
        const Heading('Account'),
        row('Sign out', () async {
          final n = widget.queue.items.length;
          if (n == 0 || await confirm('Sign out?', '$n recording${n == 1 ? ' has' : 's have'} not been uploaded. They stay on this phone until you sign in again.', 'Sign out')) await api.signOut();
        }),
        row('Delete account', () async {
          if (!await confirm('Delete your account?', 'This permanently deletes your account, both workspaces and every memory in them.', 'Delete everything')) return;
          await act(() async { await api.deleteAccount(); for (final i in [...widget.queue.items]) { await widget.queue.remove(i.audio); } });
        }, divided: true, color: c.error),
      ]);
    })))));
  }
}
