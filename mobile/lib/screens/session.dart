import 'dart:async';

import 'package:flutter/services.dart';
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
  String? open;
  Timer? poll;
  final keys = <int, GlobalKey>{};
  @override
  void initState() {
    super.initState();
    unawaited(load(first: true).then((_) { if (widget.segment != null) show(widget.segment!); }));
    poll = Timer.periodic(const Duration(seconds: 4), (_) { if (s != null && s!['status'] != 'ready' && s!['status'] != 'failed') unawaited(load()); });
  }
  @override
  void dispose() { poll?.cancel(); super.dispose(); }

  Future<void> load({bool first = false}) async {
    try {
      final r = await widget.api.call('GET', '/sessions/${widget.id}') as Json;
      if (!mounted) return;
      setState(() {
        // The first note starts with its proof open, to show that every note has one.
        if (first || (s != null && s!['status'] != 'ready')) open = widget.fact ?? facts(r).firstOrNull?.id;
        s = r; error = null;
      });
    }
    on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  List<({String id, bool task, Json data})> facts(Json d) => [
    for (final (k, task) in const [('decisions', false), ('tasks', true)]) for (final x in ((d[k] as List?) ?? const []).cast<Json>()) (id: '${x['id'] ?? '$k${x['segment']}'}', task: task, data: x),
  ];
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

  Widget fact(({String id, bool task, Json data}) f, Map<int, Json> said, bool divided) {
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
    final decisions = all.where((f) => !f.task).toList(), tasks = all.where((f) => f.task).toList(), ready = d['status'] == 'ready';
    final placed = [for (final f in all) if (said[f.data['segment']] != null) (id: f.id, task: f.task, at: said[f.data['segment']]!['start_s'] as num)];
    String many(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: widget.onClosed == null, actions: [IconButton(tooltip: 'Delete memory', onPressed: delete, icon: const Icon(Icons.delete_outline_rounded)), const SizedBox(width: 4)]),
      body: SingleChildScrollView(padding: const EdgeInsets.only(bottom: 48), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Spoken(d['title'] as String, style: text.headlineSmall)),
          const SizedBox(height: 4),
          Text(['${day(d['recorded_at'] as String)} ${hour(context, d['recorded_at'] as String)}', if (length != null) lasted(length), if (d['audio_deleted_at'] != null) 'Audio deleted' else if (d['keep_audio'] == true) 'Audio kept'].join(' · '), style: text.bodySmall),
          if (d['status'] == 'failed') ...[
            const SizedBox(height: 16), Text(d['error'] as String? ?? 'Processing failed.', style: TextStyle(color: context.color.error)), const SizedBox(height: 12),
            OutlinedButton(onPressed: () => act(() async { await widget.api.call('POST', '/sessions/${widget.id}/retry'); await load(); }), child: const Text('Try again')),
          ] else if (!ready) ...[const SizedBox(height: 12), Steps(d), const SizedBox(height: 8), const Text('You can leave this screen. It carries on by itself.')],
        ])),
        if (placed.isNotEmpty && length != null && length > 0) _Moments(placed, length, open, [if (decisions.isNotEmpty) many(decisions.length, 'decision'), if (tasks.isNotEmpty) many(tasks.length, 'task')].join(', '), (id) => setState(() { open = id; tab = 0; })),
        if (transcript.isNotEmpty) ...[const SizedBox(height: 12), Tabs(const ['Notes', 'Transcript'], tab, (i) => setState(() => tab = i))],
        if (tab == 0) ...[
          if (d['summary'] != null) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 0), child: SelectionArea(child: Spoken(d['summary'] as String, style: text.bodyLarge))),
          if (decisions.isNotEmpty) const Heading('Decided'),
          for (final (i, f) in decisions.indexed) fact(f, said, i > 0),
          if (tasks.isNotEmpty) const Heading('To do'),
          for (final (i, f) in tasks.indexed) fact(f, said, i > 0),
          if (ready && all.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 0), child: Text('No decisions or tasks were found in this one.', style: text.bodySmall)),
        ] else ...[
          const SizedBox(height: 16),
          for (final g in transcript) Padding(key: keys.putIfAbsent(g['segment'] as int, GlobalKey.new), padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(clock(g['start_s'] as num), style: text.bodySmall?.copyWith(fontFeatures: figures)),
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
