import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.api, required this.id, this.segment});
  final Api api;
  final String id;
  final int? segment;
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  Json? s;
  String? error;
  int? marked;
  Timer? poll;
  final keys = <int, GlobalKey>{};
  @override
  void initState() {
    super.initState();
    unawaited(load().then((_) { if (widget.segment != null) show(widget.segment!); }));
    poll = Timer.periodic(const Duration(seconds: 4), (_) { if (s != null && s!['status'] != 'ready' && s!['status'] != 'failed') unawaited(load()); });
  }
  @override
  void dispose() { poll?.cancel(); super.dispose(); }

  Future<void> load() async {
    try { final r = await widget.api.call('GET', '/sessions/${widget.id}') as Json; if (mounted) setState(() { s = r; error = null; }); }
    on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  void show(int segment) {
    if (!mounted) return;
    setState(() => marked = segment);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = keys[segment]?.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .3, duration: const Duration(milliseconds: 350));
    });
  }
  Future<void> act(Future<dynamic> Function() f) async {
    try { await f(); } on ApiError catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }
  Future<void> delete() async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Delete this memory?'), content: const Text('Its transcript, summary, decisions and tasks will be permanently deleted.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))],
    ));
    if (yes == true) await act(() async { await widget.api.call('DELETE', '/sessions/${widget.id}'); if (mounted) Navigator.pop(context); });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), d = s;
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    Widget heading(String x) => Padding(padding: const EdgeInsets.only(top: 28, bottom: 8), child: Text(x, style: t.textTheme.titleLarge));
    List<Json> of(String k) => (d![k] as List).cast<Json>();
    return Scaffold(
      appBar: AppBar(actions: [if (d != null) IconButton(tooltip: 'Delete memory', onPressed: delete, icon: const Icon(Icons.delete_outline))]),
      body: d == null ? (error == null ? const Center(child: CircularProgressIndicator()) : EmptyState(Icons.cloud_off_outlined, "Couldn't open this", error!, action: OutlinedButton(onPressed: load, child: const Text('Try again'))))
        : SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 48), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Spoken(d['title'] as String, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text([day(d['recorded_at'] as String), if (d['duration_s'] != null) clock(d['duration_s'] as num), if (d['audio_deleted_at'] != null) 'Audio deleted' else if (d['keep_audio'] == true) 'Audio kept'].join(' · '), style: muted),
          if (d['status'] == 'failed') ...[
            const SizedBox(height: 20), Text(d['error'] as String? ?? 'Processing failed.', style: TextStyle(color: t.colorScheme.error)), const SizedBox(height: 12),
            OutlinedButton(onPressed: () => act(() async { await widget.api.call('POST', '/sessions/${widget.id}/retry'); await load(); }), child: const Text('Try again')),
          ] else if (d['status'] != 'ready') const Padding(padding: EdgeInsets.only(top: 24), child: Row(children: [SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 12), Expanded(child: Text('Still being processed. You can leave this screen.'))])),
          if (d['summary'] != null) ...[const SizedBox(height: 20), Spoken(d['summary'] as String, style: t.textTheme.bodyLarge)],
          if (of('decisions').isNotEmpty) heading('Decisions'),
          for (final x in of('decisions')) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.gavel_rounded, color: t.colorScheme.primary), title: Spoken(x['text'] as String), trailing: const Icon(Icons.format_quote_rounded, semanticLabel: 'Show in transcript'), onTap: () => show(x['segment'] as int)),
          if (of('tasks').isNotEmpty) heading('Tasks'),
          for (final x in of('tasks')) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Checkbox(value: x['status'] == 'done', onChanged: (v) => act(() async { await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': v! ? 'done' : 'open'}); if (mounted) setState(() => x['status'] = v ? 'done' : 'open'); })),
            title: Spoken(x['text'] as String), subtitle: x['assignee'] == null && x['due_text'] == null ? null : Spoken([x['assignee'], x['due_text']].nonNulls.join(' · ')),
            trailing: const Icon(Icons.format_quote_rounded, semanticLabel: 'Show in transcript'), onTap: () => show(x['segment'] as int),
          ),
          if (of('transcript').isNotEmpty) heading('Transcript'),
          for (final g in of('transcript')) AnimatedContainer(
            key: keys.putIfAbsent(g['segment'] as int, GlobalKey.new), duration: const Duration(milliseconds: 250), padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: marked == g['segment'] ? t.colorScheme.primary.withValues(alpha: .14) : Colors.transparent),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(clock(g['start_s'] as num), style: muted), const SizedBox(height: 2), SelectionArea(child: Spoken(g['text'] as String, style: t.textTheme.bodyLarge))]),
          ),
        ])),
    );
  }
}
