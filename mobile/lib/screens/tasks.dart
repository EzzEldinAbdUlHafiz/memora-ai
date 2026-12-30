import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';

class Tasks extends StatefulWidget {
  const Tasks({super.key, required this.api, required this.workspaceId, required this.onOpen});
  final Api api;
  final String workspaceId;
  final Future<void> Function(String id, {int? segment, String? fact}) onOpen;
  @override
  State<Tasks> createState() => TasksState();
}

class TasksState extends State<Tasks> {
  List<Json>? tasks;
  String? error;
  bool done = false;
  final leaving = <Object?>{}; // just ticked: stays a moment so you see it happen
  @override
  void initState() { super.initState(); unawaited(load()); }
  Future<void> load() async {
    try { final r = await widget.api.list('/tasks', {'workspace_id': widget.workspaceId}); if (mounted) setState(() { tasks = r; error = null; }); }
    on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  Future<void> set(Json x, bool v, {bool undoing = false}) async {
    final old = x['status'];
    unawaited(HapticFeedback.selectionClick());
    setState(() { x['status'] = v ? 'done' : 'open'; undoing ? leaving.remove(x['id']) : leaving.add(x['id']); });
    if (!undoing) {
      Timer(const Duration(milliseconds: 700), () { if (mounted) setState(() => leaving.remove(x['id'])); });
      say(context, v ? 'Marked as done' : 'Back in To do', undo: () { if (mounted) unawaited(set(x, !v, undoing: true)); });
    }
    try { await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': v ? 'done' : 'open'}); }
    on ApiError catch (e) { if (mounted) { setState(() { x['status'] = old; leaving.remove(x['id']); }); say(context, e.message); } }
  }
  @override
  Widget build(BuildContext context) {
    if (tasks == null) return error == null ? const Center(child: CircularProgressIndicator()) : EmptyState("Couldn't load your tasks", error!, action: OutlinedButton(onPressed: load, child: const Text('Try again')));
    final shown = tasks!.where((x) => leaving.contains(x['id']) ? (x['status'] == 'done') != done : (x['status'] == 'done') == done).toList();
    return Column(children: [
      Tabs(const ['To do', 'Done'], done ? 1 : 0, (i) => setState(() { done = i == 1; leaving.clear(); })),
      if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Text(error!, style: TextStyle(color: context.color.error))),
      Expanded(child: shown.isEmpty
        ? EmptyState(done ? 'Nothing finished yet' : 'Nothing to do', done ? 'Tasks you tick off will appear here.' : 'When someone commits to something in a conversation, it will appear here.')
        : RefreshIndicator(onRefresh: load, child: ListView.builder(padding: const EdgeInsets.only(bottom: 24), itemCount: shown.length, itemBuilder: (_, i) {
            final x = shown[i], ticked = x['status'] == 'done', first = i == 0 || shown[i - 1]['session_id'] != x['session_id'];
            final who = [x['assignee'], x['due_text']].nonNulls.join(directionOf('${x['assignee'] ?? x['due_text']}') == TextDirection.rtl ? '، ' : ', ');
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Grouped by conversation, so "tomorrow" sits next to the day it was said.
              if (first) Heading(x['session_title'] as String, note: onDay(x['recorded_at'] as String).replaceFirst('on ', ''), top: i == 0 ? 20 : 28),
              Line(divided: !first, onTap: () => widget.onOpen(x['session_id'] as String, fact: x['id'] as String),
                leading: SizedBox(width: 56, child: Padding(padding: const EdgeInsets.only(left: 6), child: Tick(ticked, (v) => set(x, v)))), children: [
                  AnimatedOpacity(opacity: ticked && !done ? .55 : 1, duration: context.motion(160), child: Spoken(x['text'] as String, style: context.text.bodyMedium?.copyWith(fontWeight: FontWeight.w500, decoration: ticked && !done ? TextDecoration.lineThrough : null))),
                  if (who.isNotEmpty) Spoken(who, style: context.text.bodySmall),
                ]),
            ]);
          }))),
    ]);
  }
}
