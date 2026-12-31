import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.api, required this.id, this.segment, this.fact, this.onClosed});
  final Api api;
  final String id;
  final int? segment; // opens the transcript at these words
  final String? fact; // opens the notes with this task's proof showing
  final VoidCallback? onClosed; // set when shown beside the list instead of on top of it
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  Json? s;
  String? error;
  int? marked;
  int tab = 0;
  String? open, folder;
  Timer? poll;
  final keys = <int, GlobalKey>{};
  // Kept audio is fetched once into a temporary file, played from there, and removed on leaving.
  AudioPlayer? player;
  File? sound;
  bool fetching = false, playing = false;
  Duration at = Duration.zero, total = Duration.zero;
  Future<void> play([num? seconds]) async {
    if (fetching) return;
    try {
      if (player == null) {
        setState(() => fetching = true);
        sound = await widget.api.audio(widget.id);
        final p = AudioPlayer();
        p.onPositionChanged.listen((v) { if (mounted) setState(() => at = v); });
        p.onDurationChanged.listen((v) { if (mounted) setState(() => total = v); });
        p.onPlayerStateChanged.listen((v) { if (mounted) setState(() => playing = v == PlayerState.playing); });
        player = p;
        await p.play(DeviceFileSource(sound!.path), position: seconds == null ? null : Duration(milliseconds: (seconds * 1000).round()));
      } else if (seconds != null) {
        await player!.seek(Duration(milliseconds: (seconds * 1000).round()));
        await player!.resume();
      } else { playing ? await player!.pause() : await player!.resume(); }
    } on ApiError catch (e) { if (mounted) say(context, e.message); }
    on Exception { if (mounted) say(context, "This recording couldn't be played."); }
    finally { if (mounted) setState(() => fetching = false); }
  }
  Future<void> stopSound() async {
    final p = player, f = sound;
    player = null; sound = null;
    await p?.dispose();
    if (f != null && await f.exists()) await f.delete();
  }
  Future<void> deleteSound() async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Delete the audio?'), content: const Text('The transcript and notes are kept. The sound cannot be brought back.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), TextButton(style: TextButton.styleFrom(foregroundColor: d.color.error), onPressed: () => Navigator.pop(d, true), child: const Text('Delete audio'))],
    ));
    if (yes == true) await act(() async { await stopSound(); await widget.api.deleteAudio(widget.id); await load(); });
  }
  @override
  void initState() {
    super.initState();
    unawaited(load(first: true).then((_) { if (widget.segment != null) show(widget.segment!); }));
    // Keeps looking until the assistant's analysis has arrived too.
    poll = Timer.periodic(const Duration(seconds: 4), (_) { if (s != null && s!['status'] != 'failed' && (s!['status'] != 'ready' || s!['summary'] == null)) unawaited(load()); });
  }
  @override
  void dispose() { poll?.cancel(); unawaited(stopSound()); super.dispose(); }

  Future<void> load({bool first = false}) async {
    try {
      final r = await widget.api.call('GET', '/sessions/${widget.id}') as Json;
      if (r['folder_id'] != null && r['folder_id'] != s?['folder_id']) { try { folder = (await widget.api.folders(r['workspace_id'] as String)).where((f) => f['id'] == r['folder_id']).firstOrNull?['name'] as String?; } on ApiError { /* the name is only a label */ } }
      if (r['folder_id'] == null) folder = null;
      if (!mounted) return;
      setState(() {
        // The first note starts with its proof open, to show that every note has one.
        if (first || (s != null && (s!['status'] != 'ready' || s!['summary'] == null) && r['summary'] != null)) open = widget.fact ?? facts(r).firstOrNull?.id;
        s = r; error = null;
      });
    }
    on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  List<({String id, String kind, bool task, Json data})> facts(Json d) => [
    for (final k in const ['goals', 'decisions', 'tasks']) for (final x in ((d[k] as List?) ?? const []).cast<Json>()) (id: '${x['id'] ?? '$k${x['segment']}'}', kind: k, task: k == 'tasks', data: x),
  ];
  Future<void> rename() async {
    final name = await askName(context, 'Name this recording', start: s!['title'] as String, help: 'Use this name to tell your assistant which recording you mean.');
    if (name != null) await act(() async { await widget.api.rename(widget.id, name); await load(); });
  }
  /// Hands the recording to another app as a Markdown file: summary, goals, decisions, tasks, transcript.
  Future<void> share() => act(() async {
    final text = await widget.api.export(widget.id);
    final name = (s!['title'] as String).replaceAll(RegExp(r'[\\/:*?"<>|\n]'), ' ').trim();
    final file = File('${Directory.systemTemp.path}/${name.isEmpty ? 'recording' : name}.md');
    await file.writeAsString(text, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'text/markdown')], subject: s!['title'] as String));
  });
  /// Puts the recording in a folder, a new one if wanted, or takes it out.
  Future<void> move() async {
    final ws = s!['workspace_id'] as String;
    await act(() async {
      final all = await widget.api.folders(ws);
      if (!mounted) return;
      final pick = await showDialog<String>(context: context, builder: (d) => SimpleDialog(title: const Text('Folder'), children: [
        for (final f in all) SimpleDialogOption(onPressed: () => Navigator.pop(d, f['id'] as String), child: Row(children: [Icon(f['id'] == s!['folder_id'] ? Icons.folder_rounded : Icons.folder_outlined, color: d.color.primary), const SizedBox(width: 12), Expanded(child: Spoken(f['name'] as String))])),
        if (s!['folder_id'] != null) SimpleDialogOption(onPressed: () => Navigator.pop(d, 'none'), child: const Text('Take out of its folder')),
        SimpleDialogOption(onPressed: () => Navigator.pop(d, 'new'), child: const Text('New folder…')),
      ]));
      if (pick == null || !mounted) return;
      var id = pick == 'none' ? null : pick;
      if (pick == 'new') {
        final name = await askName(context, 'New folder', help: 'For example the name of a company or a project.');
        if (name == null) return;
        id = (await widget.api.newFolder(ws, name))['id'] as String;
      }
      await widget.api.moveTo(widget.id, id);
      await load();
    });
  }
  void show(int segment) {
    if (!mounted) return;
    setState(() { marked = segment; tab = 1; });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = keys[segment]?.currentContext;
      if (c != null) Scrollable.ensureVisible(c, alignment: .3, duration: context.motion(350), curve: easeOut);
    });
  }
  Future<void> act(Future<dynamic> Function() f) async {
    try { await f(); } on ApiError catch (e) { if (mounted) say(context, e.message); }
  }
  Future<void> delete() async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Delete this memory?'), content: const Text('Its transcript, summary, decisions and tasks will be permanently deleted.'),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), TextButton(style: TextButton.styleFrom(foregroundColor: d.color.error), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))],
    ));
    if (yes == true) await act(() async { await widget.api.call('DELETE', '/sessions/${widget.id}'); if (!mounted) return; widget.onClosed == null ? Navigator.pop(context) : widget.onClosed!(); });
  }

  Future<void> tick(Json x, bool v) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => x['status'] = v ? 'done' : 'open');
    try { await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': x['status']}); }
    on ApiError catch (e) { if (mounted) { setState(() => x['status'] = v ? 'open' : 'done'); say(context, e.message); } }
  }

  Widget fact(({String id, String kind, bool task, Json data}) f, Map<int, Json> said, bool divided) {
    final x = f.data, g = said[x['segment']], shown = open == f.id, done = x['status'] == 'done', text = context.text;
    final who = [x['assignee'], x['due_text']].nonNulls.map((v) => apart('$v')).join(', ');
    return Column(children: [
      Semantics(expanded: shown, child: Line(
        divided: divided, onTap: () => setState(() => open = shown ? null : f.id),
        leading: !f.task ? null : SizedBox(width: 56, child: Padding(padding: const EdgeInsets.only(left: 6), child: Tick(done, (v) => tick(x, v)))),
        trailing: g == null ? null : Padding(padding: const EdgeInsets.only(top: 12, left: 8, right: 20), child: Text(clock(g['start_s'] as num), semanticsLabel: 'Said at ${clock(g['start_s'] as num)}', style: text.labelMedium?.copyWith(color: context.color.primary, height: 22 / 13, fontFeatures: figures))),
        children: [
          Spoken(x['text'] as String, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500, color: done ? context.color.outline : null, decoration: done ? TextDecoration.lineThrough : null)),
          if (who.isNotEmpty) Text(who, style: text.bodySmall),
        ],
      )),
      Unfold(open: shown && g != null, child: g == null ? const SizedBox.shrink() : Padding(padding: EdgeInsets.fromLTRB(f.task ? 56 : 20, 0, 20, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Marked(g['text'] as String),
        TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero, textStyle: text.labelMedium), onPressed: () => show(g['segment'] as int), child: const Text('Open in transcript')),
      ]))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = s, text = context.text;
    if (d == null) return Scaffold(appBar: AppBar(automaticallyImplyLeading: widget.onClosed == null), body: error == null ? const Center(child: CircularProgressIndicator()) : EmptyState("Couldn't open this", error!, action: OutlinedButton(onPressed: () => load(first: true), child: const Text('Try again'))));
    final transcript = (d['transcript'] as List).cast<Json>(), said = {for (final g in transcript) g['segment'] as int: g}, all = facts(d), length = d['duration_s'] as num?;
    final goals = all.where((f) => f.kind == 'goals').toList(), decisions = all.where((f) => f.kind == 'decisions').toList(), tasks = all.where((f) => f.task).toList(), ready = d['status'] == 'ready';
    final heard = ready && d['keep_audio'] == true && d['audio_deleted_at'] == null;
    final placed = [for (final f in all) if (said[f.data['segment']] != null) (id: f.id, task: f.task, at: said[f.data['segment']]!['start_s'] as num)];
    String many(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: widget.onClosed == null, actions: [IconButton(tooltip: 'Rename', onPressed: rename, icon: const Icon(Icons.edit_outlined)), IconButton(tooltip: 'Move to a folder', onPressed: move, icon: const Icon(Icons.folder_outlined)), if (ready) IconButton(tooltip: 'Share or export', onPressed: share, icon: const Icon(Icons.ios_share_rounded)), IconButton(tooltip: 'Delete memory', onPressed: delete, icon: const Icon(Icons.delete_outline_rounded)), const SizedBox(width: 4)]),
      body: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 48), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Spoken(d['title'] as String, style: text.headlineSmall)),
          const SizedBox(height: 4),
          Text([if (folder != null) apart(folder!), '${day(d['recorded_at'] as String)} ${hour(context, d['recorded_at'] as String)}', if (length != null) lasted(length), if (d['audio_deleted_at'] != null) 'Audio deleted' else if (d['keep_audio'] == true) 'Audio kept'].join(' · '), style: text.bodySmall),
          if (d['status'] == 'failed') ...[
            const SizedBox(height: 16), Text(d['error'] as String? ?? 'Processing failed.', style: TextStyle(color: context.color.error)), const SizedBox(height: 12),
            OutlinedButton(onPressed: () => act(() async { await widget.api.call('POST', '/sessions/${widget.id}/retry'); await load(); }), child: const Text('Try again')),
          ] else if (!ready) ...[const SizedBox(height: 12), Steps(d), const SizedBox(height: 8), const Text('You can leave this screen. It carries on by itself.')],
        ])),
        if (heard) Padding(padding: const EdgeInsets.fromLTRB(8, 8, 8, 0), child: Row(children: [
          fetching ? const SizedBox(width: 48, height: 48, child: Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2.5))) : IconButton.filledTonal(tooltip: playing ? 'Pause' : 'Play the recording', onPressed: play, icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded)),
          Expanded(child: Slider(value: total.inMilliseconds == 0 ? 0 : at.inMilliseconds.clamp(0, total.inMilliseconds) / total.inMilliseconds, semanticFormatterCallback: (_) => clock(at.inSeconds), onChanged: player == null || total == Duration.zero ? null : (v) => player!.seek(total * v))),
          Text(clock(player == null ? (d['duration_s'] as num? ?? 0) : at.inSeconds), style: text.bodySmall?.copyWith(fontFeatures: figures)),
          IconButton(tooltip: 'Delete the audio', onPressed: deleteSound, icon: Icon(Icons.delete_sweep_outlined, color: context.color.outline)),
        ])),
        if (placed.isNotEmpty && length != null && length > 0) _Moments(placed, length, open, [if (goals.isNotEmpty) many(goals.length, 'goal'), if (decisions.isNotEmpty) many(decisions.length, 'decision'), if (tasks.isNotEmpty) many(tasks.length, 'task')].join(', '), (id) => setState(() { open = id; tab = 0; })),
        if (transcript.isNotEmpty) ...[const SizedBox(height: 12), Tabs(const ['Notes', 'Transcript'], tab, (i) => setState(() => tab = i))],
        if (tab == 0) ...[
          if (d['summary'] != null) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: SelectionArea(child: Spoken(d['summary'] as String, style: text.bodyLarge))),
          if (goals.isNotEmpty) const Heading('Goals'),
          for (final (i, f) in goals.indexed) fact(f, said, i > 0),
          if (decisions.isNotEmpty) const Heading('Decided'),
          for (final (i, f) in decisions.indexed) fact(f, said, i > 0),
          if (tasks.isNotEmpty) const Heading('To do'),
          for (final (i, f) in tasks.indexed) fact(f, said, i > 0),
          if (ready && d['summary'] == null) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: SelectionArea(child: Text('Not analysed yet. Ask your assistant: “Analyse my MEMORA recording ${d['title']}”. The summary, goals, tasks and decisions will appear here.', style: text.bodyMedium?.copyWith(color: context.color.onSurfaceVariant))))
          else if (ready && all.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: Text('No goals, decisions or tasks were found in this one.', style: text.bodySmall)),
        ] else ...[
          const SizedBox(height: 16),
          for (final g in transcript) Padding(key: keys.putIfAbsent(g['segment'] as int, GlobalKey.new), padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // With kept audio, a line's time plays the recording from that line.
            heard ? InkWell(borderRadius: BorderRadius.circular(6), onTap: () => play(g['start_s'] as num), child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow_rounded, size: 16, color: context.color.primary), Text(clock(g['start_s'] as num), semanticsLabel: 'Play from ${clock(g['start_s'] as num)}', style: text.bodySmall?.copyWith(color: context.color.primary, fontFeatures: figures))])))
              : Text(clock(g['start_s'] as num), style: text.bodySmall?.copyWith(fontFeatures: figures)),
            SelectionArea(child: marked == g['segment'] ? Marked(g['text'] as String) : Spoken(g['text'] as String)),
          ])),
        ],
      ])))),
    );
  }
}

/// Where in the conversation each decision (diamond) and task (ring) was said.
class _Moments extends StatelessWidget {
  const _Moments(this.items, this.length, this.selected, this.label, this.onSelect);
  final List<({String id, bool task, num at})> items;
  final num length;
  final String? selected;
  final String label;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final c = context.color, small = context.text.bodySmall?.copyWith(fontFeatures: figures);
    return Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Column(children: [
      // The notes below say the same things in words, so a screen reader skips the drawing.
      ExcludeSemantics(child: LayoutBuilder(builder: (context, box) {
        double x(num at) => 8 + (box.maxWidth - 16) * (at / length).clamp(0, 1);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => onSelect(items.reduce((a, b) => (x(a.at) - d.localPosition.dx).abs() <= (x(b.at) - d.localPosition.dx).abs() ? a : b).id),
          child: SizedBox(height: 48, width: double.infinity, child: Stack(children: [
            Positioned(left: 0, right: 0, top: 22, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(2)))),
            for (final i in items) Positioned(left: x(i.at) - 6, top: 18, width: 12, height: 12, child: AnimatedScale(scale: i.id == selected ? 1.5 : 1, duration: context.motion(160), curve: easeOut, child: Transform.rotate(angle: i.task ? 0 : .7854, child: DecoratedBox(decoration: BoxDecoration(
              color: i.task ? c.surface : c.primary, borderRadius: BorderRadius.circular(i.task ? 6 : 2.5), border: Border.all(color: c.primary, width: 2.5),
            ))))),
          ])),
        );
      })),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [ExcludeSemantics(child: Text('0:00', style: small)), Flexible(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(label, textAlign: TextAlign.center, style: small))), Text(clock(length), semanticsLabel: '${clock(length)} long', style: small)]),
    ]));
  }
}
