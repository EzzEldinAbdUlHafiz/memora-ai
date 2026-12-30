import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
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
  final tasks = GlobalKey<TasksState>();
  final asked = <String, List<Turn>>{}; // questions stay while you look at another tab
  ({String id, int? segment, String? fact})? shown;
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

  /// Beside the list on a wide screen, on top of it on a phone.
  Future<void> open(String id, {int? segment, String? fact}) async {
    if (wide) { setState(() { tab = 0; shown = (id: id, segment: segment, fact: fact); }); return; }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SessionScreen(api: widget.api, id: id, segment: segment, fact: fact)));
    if (mounted) { memories.currentState?.load(); tasks.currentState?.load(); }
  }
  void settings() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Settings(api: widget.api, queue: widget.queue)));
  bool get wide => MediaQuery.sizeOf(context).width >= 720;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.api, builder: (context, _) {
    final ws = widget.api.workspaceId, ready = ws != null;
    // Keys tie each screen to one workspace, so nothing carries over when you switch.
    final body = !ready ? const Center(child: CircularProgressIndicator()) : switch (tab) {
      0 => KeyedSubtree(key: ValueKey('m$ws'), child: Memories(key: memories, api: widget.api, queue: widget.queue, workspaceId: ws, onUpload: upload, onOpen: open)),
      1 => Ask(key: ValueKey('a$ws'), api: widget.api, workspaceId: ws, turns: asked.putIfAbsent(ws, () => []), onOpen: open),
      _ => KeyedSubtree(key: ValueKey('t$ws'), child: Tasks(key: tasks, api: widget.api, workspaceId: ws, onOpen: open)),
    };
    final page = Column(children: [
      _Top(api: widget.api, onSwitch: (type) { setState(() => shown = null); widget.api.setWorkspace(type); }, actions: [
        if (tab == 0) IconButton(tooltip: 'Upload a recording', onPressed: ready ? upload : null, icon: const Icon(Icons.upload_file_outlined)),
        if (!wide) IconButton(tooltip: 'Settings', onPressed: settings, icon: const Icon(Icons.settings_outlined)),
      ]),
      Expanded(child: body),
    ]);
    final go = _Go(tab, (i) => setState(() => tab = i), ready ? record : null, side: wide, onSettings: settings);
    if (!wide) return Scaffold(body: SafeArea(bottom: false, child: page), bottomNavigationBar: go);
    final x = shown;
    return Scaffold(body: SafeArea(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      go, const VerticalDivider(),
      if (tab == 0) ...[
        SizedBox(width: (MediaQuery.sizeOf(context).width * .4).clamp(300, 400), child: page), const VerticalDivider(),
        Expanded(child: x == null
          ? const EmptyState('No memory open', 'Choose one from the list to read its notes and transcript.')
          : SessionScreen(key: ValueKey(x), api: widget.api, id: x.id, segment: x.segment, fact: x.fact, onClosed: () { setState(() => shown = null); memories.currentState?.load(); })),
      ] else Expanded(child: Align(alignment: Alignment.topLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: page))),
    ])));
  });
}

/// The two workspaces are the page title, so it is always clear where you are.
class _Top extends StatelessWidget {
  const _Top({required this.api, required this.onSwitch, required this.actions});
  final Api api;
  final ValueChanged<String> onSwitch;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(10, 4, 4, 4), child: Row(children: [
    Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(children: [
      for (final (type, name) in const [('personal', 'Personal'), ('business', 'Business')]) Semantics(button: true, selected: api.workspaceType == type, hint: 'Workspace', child: InkWell(
        borderRadius: BorderRadius.circular(12), onTap: () => onSwitch(type),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9), child: AnimatedDefaultTextStyle(duration: context.motion(160), style: context.text.titleLarge!.copyWith(color: api.workspaceType == type ? context.color.onSurface : context.color.outline), child: Text(name))),
      )),
    ])))),
    ...actions,
  ]));
}

/// Moves between the three screens, with Record always in reach.
class _Go extends StatelessWidget {
  const _Go(this.tab, this.onTab, this.onRecord, {required this.side, required this.onSettings});
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback? onRecord;
  final VoidCallback onSettings;
  final bool side;
  @override
  Widget build(BuildContext context) {
    final c = context.color;
    final places = [for (final (i, (icon, on, name)) in const [(Icons.notes_rounded, Icons.notes_rounded, 'Memories'), (Icons.forum_outlined, Icons.forum_rounded, 'Ask'), (Icons.check_circle_outline_rounded, Icons.check_circle_rounded, 'Tasks')].indexed)
      Semantics(selected: tab == i, button: true, child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => onTab(i), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(tab == i ? on : icon, size: 24, color: tab == i ? c.onSurface : c.outline), const SizedBox(height: 2),
        FittedBox(fit: BoxFit.scaleDown, child: Text(name, maxLines: 1, style: context.text.labelMedium?.copyWith(color: tab == i ? c.onSurface : c.outline, fontWeight: tab == i ? FontWeight.w600 : null))),
      ]))))];
    final style = FilledButton.styleFrom(backgroundColor: c.tertiary, foregroundColor: Colors.white, minimumSize: const Size(52, 48), padding: side ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 0, 16, 0));
    return MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: ColoredBox(color: c.surfaceContainerLow, child: side
      ? SizedBox(width: 88, child: SingleChildScrollView(padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4), child: Column(children: [
          Press(child: FilledButton(style: style.copyWith(minimumSize: const WidgetStatePropertyAll(Size(56, 56))), onPressed: onRecord, child: const Icon(Icons.mic_none_rounded, size: 26, semanticLabel: 'Record'))),
          const SizedBox(height: 16), for (final p in places) SizedBox(width: double.infinity, child: p),
          const SizedBox(height: 16), IconButton(tooltip: 'Settings', onPressed: onSettings, icon: const Icon(Icons.settings_outlined)),
        ])))
      : DecoratedBox(decoration: BoxDecoration(border: Border(top: BorderSide(color: c.outlineVariant))), child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(4, 6, 12, 6), child: Row(children: [
          for (final p in places) Expanded(child: p), const SizedBox(width: 4),
          Press(child: FilledButton.icon(style: style, onPressed: onRecord, icon: const Icon(Icons.mic_none_rounded, size: 22), label: const Text('Record'))),
        ])))),
    ));
  }
}

class Memories extends StatefulWidget {
  const Memories({super.key, required this.api, required this.queue, required this.workspaceId, required this.onUpload, required this.onOpen});
  final Api api;
  final UploadQueue queue;
  final String workspaceId;
  final VoidCallback onUpload;
  final Future<void> Function(String id, {int? segment, String? fact}) onOpen;
  @override
  State<Memories> createState() => MemoriesState();
}

class MemoriesState extends State<Memories> {
  List<Json>? sessions, hits;
  List<Json> tips = [];
  String? error;
  bool all = false, searching = false;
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
  Future<void> finish(Json x) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => tips = [...tips]..remove(x));
    try {
      await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': 'done'});
      if (mounted) say(context, 'Marked as done', undo: () async { try { await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': 'open'}); } on ApiError { /* the list below shows what is true */ } await load(); });
    } on ApiError catch (e) { if (mounted) { say(context, e.message); unawaited(load()); } }
  }
  void search(String q) {
    debounce?.cancel();
    if (q.trim().isEmpty) { setState(() { hits = null; searching = false; }); return; }
    setState(() => searching = true);
    debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await widget.api.list('/search', {'workspace_id': widget.workspaceId, 'q': q});
        if (mounted && query.text == q) setState(() { hits = r; error = null; searching = false; });
      } on ApiError catch (e) { if (mounted) setState(() { error = e.message; searching = false; }); }
    });
  }

  Widget follow(Json x, bool divided) {
    final task = x['kind'] == 'task', when = onDay(x['recorded_at'] as String);
    final who = [x['assignee'], x['due_text']].nonNulls.map((v) => apart('$v')).join(', ');
    return Line(
      divided: divided,
      onTap: () => widget.onOpen(x['session_id'] as String, segment: task ? null : x['segment'] as int, fact: task ? x['id'] as String : null),
      leading: SizedBox(width: 56, child: task ? Padding(padding: const EdgeInsets.only(left: 6), child: Tick(false, (_) => finish(x), label: 'Mark as done')) : Padding(padding: const EdgeInsets.only(top: 11, left: 7), child: Icon(Icons.help_outline_rounded, size: 24, color: context.color.outline))),
      trailing: IconButton(color: context.color.outline, tooltip: task ? 'Remind me in 3 days' : 'Dismiss', icon: Icon(task ? Icons.snooze_rounded : Icons.close_rounded), onPressed: () { unawaited(dismiss(x)); say(context, task ? 'Hidden for 3 days' : 'Dismissed'); }),
      children: [
        Spoken(x['text'] as String, maxLines: 3, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        // "Tomorrow" only makes sense next to the day it was said.
        Text(!task ? 'Left open $when' : who.isEmpty ? 'Said $when' : '$who (said $when)', style: context.text.bodySmall),
      ],
    );
  }
  Widget memory(Json s, bool divided) {
    final text = context.text, muted = text.bodySmall, time = hour(context, s['recorded_at'] as String).split(' ');
    return Line(
      divided: divided, onTap: () => widget.onOpen(s['id'] as String),
      leading: Padding(padding: const EdgeInsets.only(left: 20, top: 12, right: 8), child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 44), child: Text(time.join('\n'), style: muted?.copyWith(fontFeatures: figures))))),
      children: [
        Spoken(s['title'] as String, maxLines: 2, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
        if (s['status'] == 'ready') ...[
          if ((s['summary'] as String? ?? '').isNotEmpty) Spoken(s['summary'] as String, maxLines: 2, style: text.bodyMedium?.copyWith(color: context.color.onSurfaceVariant)),
          if (s['duration_s'] != null) Text(lasted(s['duration_s'] as num), style: muted),
        ] else if (s['status'] == 'failed') Text("Couldn't be processed. Open it to try again.", style: muted?.copyWith(color: context.color.error))
        else Steps(s),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.queue, builder: (context, _) {
    final text = context.text, list = sessions ?? const <Json>[];
    final waiting = widget.queue.items.where((i) => (i.meta['fields'] as Map)['workspace_id'] == widget.workspaceId).toList();
    final shown = all ? tips : tips.take(2).toList();
    final rows = <Widget>[
      if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: context.color.error)))),
      if (hits != null) ...[
        if (hits!.isEmpty) const EmptyState('Nothing found', 'Try other words, in Arabic or English.'),
        for (final (i, h) in hits!.indexed) Line(divided: i > 0, onTap: () => widget.onOpen(h['session_id'] as String, segment: h['segment'] as int), children: [
          Spoken(h['text'] as String, maxLines: 4), const SizedBox(height: 4),
          Text('${apart(h['title'] as String)}, ${onDay(h['recorded_at'] as String)} at ${clock(h['start_s'] as num)}', style: text.bodySmall),
        ]),
      ] else ...[
        for (final (i, x) in waiting.indexed) Line(divided: i > 0, onTap: widget.queue.flush,
          leading: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 12, 0), child: Icon(x.error == null ? Icons.cloud_upload_outlined : Icons.cloud_off_outlined, size: 24, color: context.color.outline)), children: [
            Text(x.error == null ? 'Uploading…' : 'Waiting to upload', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
            Text(x.error == null ? 'Safe on your phone until it is done' : '${x.error} Tap to try again.', style: text.bodySmall),
          ]),
        if (tips.isNotEmpty) Heading('Follow up', top: 4, trailing: tips.length < 3 ? null : TextButton(onPressed: () => setState(() => all = !all), child: Text(all ? 'Show less' : '${tips.length - 2} more'))),
        for (final (i, x) in shown.indexed) follow(x, i > 0),
        for (final (i, s) in list.indexed) ...[
          if (i == 0 || day(list[i - 1]['recorded_at'] as String) != day(s['recorded_at'] as String)) Heading(day(s['recorded_at'] as String), top: i == 0 && tips.isEmpty ? 4 : 24),
          memory(s, i > 0 && day(list[i - 1]['recorded_at'] as String) == day(s['recorded_at'] as String)),
        ],
      ],
    ];
    final empty = hits == null && error == null && waiting.isEmpty && (sessions?.isEmpty ?? false);
    final here = widget.api.workspaceType == 'personal' ? 'Personal' : 'Business', other = here == 'Personal' ? 'Business' : 'Personal';
    if (empty) return EmptyState('Nothing in $here yet', 'Record a conversation, or upload one you already have. It stays separate from $other.', action: OutlinedButton(onPressed: widget.onUpload, child: const Text('Upload a recording')));
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 8), child: TextField(controller: query, onChanged: search, textInputAction: TextInputAction.search, style: text.bodyMedium, decoration: InputDecoration(
        hintText: 'Search what was said', isDense: true, fillColor: context.color.surfaceContainerHighest, border: none, enabledBorder: none, contentPadding: const EdgeInsets.symmetric(vertical: 11),
        prefixIcon: Icon(Icons.search_rounded, size: 22, color: context.color.outline), suffixIcon: query.text.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close_rounded), onPressed: () { query.clear(); search(''); }),
      ))),
      SizedBox(height: 2, child: searching ? const LinearProgressIndicator(semanticsLabel: 'Searching') : null),
      Expanded(child: sessions == null && error == null ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(onRefresh: load, child: ListView.builder(padding: const EdgeInsets.only(top: 6, bottom: 24), itemCount: rows.length, itemBuilder: (_, i) => rows[i]))),
    ]);
  });
}
