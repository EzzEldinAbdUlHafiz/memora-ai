import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../queue.dart';
import '../theme.dart';
import 'ask.dart';
import 'record.dart';
import 'session.dart';
import 'settings.dart';
import 'tasks.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.api, required this.queue});
  final Api api;
  final UploadQueue queue;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0;
  final memories = GlobalKey<MemoriesState>();
  @override
  void initState() {
    super.initState();
    widget.queue.onUploaded = () => memories.currentState?.load();
    unawaited(widget.queue.load().then((_) => widget.queue.flush()));
  }

  Future<void> record() async {
    final keep = await askConsent(context, workspace: widget.api.workspaceType, action: 'Start recording');
    if (keep == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => RecordScreen(api: widget.api, queue: widget.queue, keepAudio: keep)));
  }
  Future<void> upload() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['m4a', 'mp3', 'wav', 'aac', 'ogg', 'opus', 'flac', 'webm', 'mp4', '3gp', 'amr']);
    if (f?.path == null || !mounted) return;
    final keep = await askConsent(context, workspace: widget.api.workspaceType, action: 'Upload');
    if (keep == null) return;
    final dot = f!.name.lastIndexOf('.');
    final copy = await File(f.path!).copy(await widget.queue.newPath(dot < 0 ? '' : f.name.substring(dot)));
    await widget.queue.add(copy, title: dot < 0 ? f.name : f.name.substring(0, dot), source: 'upload', workspaceId: widget.api.workspaceId!, keepAudio: keep, at: DateTime.now());
    unawaited(widget.queue.flush());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.api, builder: (context, _) {
    final ws = widget.api.workspaceId;
    return Scaffold(
      appBar: AppBar(
        title: Text(const ['Memories', 'Ask', 'Tasks', 'Settings'][tab], style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (tab != 3) Padding(padding: const EdgeInsets.only(right: 12), child: SegmentedButton<String>(
            showSelectedIcon: false, style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [ButtonSegment(value: 'personal', label: Text('Personal')), ButtonSegment(value: 'business', label: Text('Business'))],
            selected: {widget.api.workspaceType}, onSelectionChanged: (s) => widget.api.setWorkspace(s.first),
          )),
        ],
      ),
      // Keys tie each screen to one workspace, so nothing carries over when you switch.
      body: ws == null && tab != 3 ? const Center(child: CircularProgressIndicator()) : switch (tab) {
        0 => KeyedSubtree(key: ValueKey('m$ws'), child: Memories(key: memories, api: widget.api, queue: widget.queue, workspaceId: ws!, onUpload: upload)),
        1 => Ask(key: ValueKey('a$ws'), api: widget.api, workspaceId: ws!),
        2 => Tasks(key: ValueKey('t$ws'), api: widget.api, workspaceId: ws!),
        _ => Settings(api: widget.api, queue: widget.queue),
      },
      floatingActionButton: tab != 0 || ws == null ? null : FloatingActionButton.extended(onPressed: record, backgroundColor: recordRed, foregroundColor: Colors.white, icon: const Icon(Icons.mic_rounded), label: const Text('Record')),
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: const [
        NavigationDestination(icon: Icon(Icons.graphic_eq_rounded), label: 'Memories'),
        NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum), label: 'Ask'),
        NavigationDestination(icon: Icon(Icons.check_circle_outline), selectedIcon: Icon(Icons.check_circle), label: 'Tasks'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
      ]),
    );
  });
}

class Memories extends StatefulWidget {
  const Memories({super.key, required this.api, required this.queue, required this.workspaceId, required this.onUpload});
  final Api api;
  final UploadQueue queue;
  final String workspaceId;
  final VoidCallback onUpload;
  @override
  State<Memories> createState() => MemoriesState();
}

class MemoriesState extends State<Memories> {
  List<Json>? sessions, hits;
  List<Json> tips = [];
  String? error;
  Timer? poll, debounce;
  final query = TextEditingController();
  @override
  void initState() {
    super.initState();
    unawaited(load());
    poll = Timer.periodic(const Duration(seconds: 4), (_) { if (sessions?.any((s) => s['status'] == 'queued' || s['status'] == 'processing') ?? false) unawaited(load()); });
  }
  @override
  void dispose() { poll?.cancel(); debounce?.cancel(); query.dispose(); super.dispose(); }

  Future<void> load() async {
    try {
      final r = await widget.api.list('/sessions', {'workspace_id': widget.workspaceId});
      final n = await widget.api.list('/suggestions', {'workspace_id': widget.workspaceId});
      if (mounted) setState(() { sessions = r; tips = n; error = null; });
    } on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  Future<void> dismiss(Json x) async {
    setState(() => tips = [...tips]..remove(x));
    try { await widget.api.call('POST', '/suggestions/${x['kind']}/${x['id']}/dismiss'); } on ApiError { if (mounted) unawaited(load()); }
  }
  void search(String q) {
    debounce?.cancel();
    if (q.trim().isEmpty) { setState(() => hits = null); return; }
    debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await widget.api.list('/search', {'workspace_id': widget.workspaceId, 'q': q});
        if (mounted && query.text == q) setState(() { hits = r; error = null; });
      } on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
    });
  }
  Future<void> open(String id, [int? segment]) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SessionScreen(api: widget.api, id: id, segment: segment)));
    if (mounted) unawaited(load());
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final muted = t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant);
    return ListenableBuilder(listenable: widget.queue, builder: (context, _) {
      final waiting = widget.queue.items.where((i) => (i.meta['fields'] as Map)['workspace_id'] == widget.workspaceId).toList();
      final rows = <Widget>[
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error!, style: TextStyle(color: t.colorScheme.error))),
        if (hits != null) ...[
          if (hits!.isEmpty) const Padding(padding: EdgeInsets.only(top: 48), child: EmptyState(Icons.search_off_rounded, 'Nothing found', 'Try other words, in Arabic or English.')),
          for (final h in hits!) _Tile(onTap: () => open(h['session_id'] as String, h['segment'] as int), children: [
            Spoken(h['text'] as String, maxLines: 4),
            const SizedBox(height: 8),
            Text('${h['title']} · ${day(h['recorded_at'] as String)} · ${clock(h['start_s'] as num)}', style: muted),
          ]),
        ] else ...[
          if (tips.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Worth following up', style: t.textTheme.titleMedium)),
          for (final x in tips.take(3)) Card(color: t.colorScheme.primary.withValues(alpha: .08), clipBehavior: Clip.antiAlias, child: ListTile(
            leading: Icon(x['kind'] == 'task' ? Icons.schedule_rounded : Icons.help_outline_rounded, color: t.colorScheme.primary),
            title: Spoken(x['text'] as String, maxLines: 3),
            subtitle: Text([if (x['kind'] == 'task') 'Not done yet' else 'Still undecided', x['assignee'], x['due_text'], day(x['recorded_at'] as String)].nonNulls.join(' · ')),
            trailing: IconButton(tooltip: x['kind'] == 'task' ? 'Remind me in 3 days' : 'Dismiss', icon: const Icon(Icons.close_rounded), onPressed: () => dismiss(x)),
            onTap: () => open(x['session_id'] as String, x['segment'] as int),
          )),
          if (tips.isNotEmpty && (sessions?.isNotEmpty ?? false)) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Recent', style: t.textTheme.titleMedium)),
          for (final i in waiting) _Tile(onTap: widget.queue.flush, children: [
            Text(i.error == null ? 'Uploading…' : 'Waiting to upload', style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(i.error == null ? 'Saved on your phone' : '${i.error} Tap to try again.', style: muted),
          ]),
          for (final s in sessions ?? const <Json>[]) _Tile(onTap: () => open(s['id'] as String), children: [
            Spoken(s['title'] as String, style: t.textTheme.titleMedium, maxLines: 2),
            const SizedBox(height: 4),
            if (s['status'] == 'ready') Spoken(s['summary'] as String? ?? '', maxLines: 2)
            else if (s['status'] == 'failed') Text("Couldn't be processed. Tap for details.", style: TextStyle(color: t.colorScheme.error))
            else Text(const {'transcribe': 'Transcribing…', 'extract': 'Finding decisions and tasks…', 'embed': 'Making it searchable…'}[s['stage']] ?? 'Processing…', style: TextStyle(color: t.colorScheme.primary)),
            const SizedBox(height: 8),
            Text([day(s['recorded_at'] as String), if (s['duration_s'] != null) clock(s['duration_s'] as num)].join(' · '), style: muted),
          ]),
        ],
      ];
      final empty = hits == null && waiting.isEmpty && (sessions?.isEmpty ?? false);
      return Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 8, 12), child: Row(children: [
          Expanded(child: SearchBar(controller: query, onChanged: search, elevation: const WidgetStatePropertyAll(0), hintText: 'Search what was said', leading: const Icon(Icons.search), trailing: [if (hits != null) IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close), onPressed: () { query.clear(); search(''); })])),
          IconButton(tooltip: 'Upload a recording', onPressed: widget.onUpload, icon: const Icon(Icons.upload_file_outlined)),
        ])),
        Expanded(child: empty
          ? EmptyState(Icons.graphic_eq_rounded, 'No ${widget.api.workspaceType} memories yet', 'Record a conversation, or upload one you already have.', action: OutlinedButton(onPressed: widget.onUpload, child: const Text('Upload a recording')))
          : sessions == null && error == null ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: load, child: ListView.separated(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), itemCount: rows.length, separatorBuilder: (_, _) => const SizedBox(height: 10), itemBuilder: (_, i) => rows[i]))),
      ]);
    });
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.children, required this.onTap});
  final List<Widget> children;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(clipBehavior: Clip.antiAlias, child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children))));
}
