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
  Json? link; // the address and one-time code for linking an assistant
  Future<void> connect() => act(() async { final r = await widget.api.assistantCode(); if (mounted) setState(() => link = r); });
  Widget copyable(String value, String name, {bool big = false}) => DecoratedBox(decoration: BoxDecoration(color: context.color.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)), child: Row(children: [
    const SizedBox(width: 14), Expanded(child: SelectableText(value, style: big ? context.text.titleLarge?.copyWith(letterSpacing: 2, fontFeatures: figures) : context.text.bodySmall?.copyWith(color: context.color.onSurface))),
    IconButton(tooltip: 'Copy ${name.toLowerCase()}', icon: const Icon(Icons.copy_rounded, size: 20), onPressed: () async {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) say(context, '$name copied');
    }),
  ]));
  // The user's own Business workspace is the one they can share and wire to a webhook.
  List<Json> people = [];
  Json? hook;
  String? invite, hookSecret;
  @override
  void initState() { super.initState(); unawaited(loadTeam()); }
  Future<void> loadTeam() async {
    final ws = widget.api.ownBusiness?['id'] as String?;
    if (ws == null) return;
    try { final p = await widget.api.members(ws), h = await widget.api.webhook(ws); if (mounted) setState(() { people = p; hook = h; }); } on ApiError { /* the sections stay empty */ }
  }
  Future<void> newInvite() => act(() async { final r = await widget.api.invite(widget.api.ownBusiness!['id'] as String); if (mounted) setState(() => invite = r['code'] as String); });
  Future<void> joinTeam() async {
    final code = await askName(context, 'Join a team', help: 'Type the code your teammate got from Settings, Invite a teammate.');
    if (code == null) return;
    await act(() async { await widget.api.join(code); if (mounted) say(context, 'Joined. The team is now beside Personal and Business.'); });
  }
  Future<void> setHook() async {
    final url = await askName(context, 'Webhook address', start: hook?['url'] as String? ?? 'https://', help: 'It is sent each new transcript and analysis of your Business workspace.');
    if (url == null) return;
    await act(() async { final r = await widget.api.setWebhook(widget.api.ownBusiness!['id'] as String, url); if (mounted) setState(() { hook = r; hookSecret = r['secret'] as String?; }); });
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
      final me = api.me;
      return ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Line(children: [Text(me?['name'] as String? ?? '', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)), Text(me?['email'] as String? ?? '', style: text.bodySmall)]),
        const Heading('AI assistants'),
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Connect Claude or another assistant. It can read your transcripts and send back a summary, goals, tasks and decisions for each recording. It cannot change anything else.', style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (link == null) OutlinedButton(onPressed: connect, child: const Text('Connect an assistant'))
          else ...[
            if (link!['url'] == null) Text('This server has no public address yet, so only an assistant on the same computer can connect.', style: text.bodySmall)
            else ...[Text('1. Add this address in your assistant as a custom connector.', style: text.bodySmall), const SizedBox(height: 4), copyable(link!['url'] as String, 'Address'), const SizedBox(height: 12)],
            Text('${link!['url'] == null ? '' : '2. '}When its sign-in page asks, type this code. It works once, for ${link!['minutes']} minutes.', style: text.bodySmall), const SizedBox(height: 4),
            copyable(link!['code'] as String, 'Code', big: true),
            TextButton(onPressed: connect, child: const Text('Get a new code')),
          ],
        ])),
        if (api.ownBusiness != null) ...[
          const Heading('Team'),
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text('Teammates you invite see and add to everything in your Business workspace. Personal is never shared.', style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant))),
          for (final (i, p) in people.indexed) Line(divided: i > 0,
            trailing: p['role'] == 'owner' ? null : Padding(padding: const EdgeInsets.only(right: 8), child: TextButton(onPressed: () async {
              if (!await confirm('Remove ${p['email']}?', 'They will no longer see this workspace. What they recorded stays.', 'Remove')) return;
              await act(() async { await api.removeMember(api.ownBusiness!['id'] as String, p['user_id'] as String); await loadTeam(); });
            }, child: const Text('Remove'))),
            children: [Text(p['email'] as String? ?? '', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)), Text(p['role'] == 'owner' ? 'Owner' : 'Member', style: text.bodySmall)]),
          if (invite != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Give this code to one teammate. They enter it under Settings, Join a team. It works once, for 48 hours.', style: text.bodySmall), const SizedBox(height: 4), copyable(invite!, 'Code', big: true),
          ])),
          row(invite == null ? 'Invite a teammate' : 'Get another code', newInvite, divided: people.isNotEmpty),
        ],
        row('Join a team', joinTeam, divided: api.ownBusiness != null),
        for (final w in api.workspaces.where((w) => w['role'] == 'member')) row('Leave ${Api.label(w)}', () async {
          if (!await confirm('Leave ${Api.label(w)}?', 'You will no longer see its recordings. What you recorded there stays.', 'Leave')) return;
          await act(() async { await api.removeMember(w['id'] as String, me?['id'] as String); });
        }, divided: true, color: c.error),
        if (api.ownBusiness != null) ...[
          const Heading('Webhook'),
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Send each new transcript and analysis of your Business workspace to another tool, such as an automation service.', style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
            if (hook != null) ...[const SizedBox(height: 8), copyable(hook!['url'] as String, 'Address'), if (hook!['last_status'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Last delivery: ${hook!['last_status']}', style: text.bodySmall))],
            if (hookSecret != null) ...[const SizedBox(height: 8), Text('Signing secret, shown only now. Each delivery carries an X-Memora-Signature made with it.', style: text.bodySmall), const SizedBox(height: 4), copyable(hookSecret!, 'Secret')],
          ])),
          row(hook == null ? 'Set a webhook address' : 'Change the address', setHook),
          if (hook != null) row('Remove the webhook', () => act(() async { await api.deleteWebhook(api.ownBusiness!['id'] as String); if (mounted) setState(() { hook = null; hookSecret = null; }); }), divided: true, color: c.error),
        ],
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
