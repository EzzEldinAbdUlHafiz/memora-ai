import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';
import 'session.dart';

class Tasks extends StatefulWidget {
  const Tasks({super.key, required this.api, required this.workspaceId});
  final Api api;
  final String workspaceId;
  @override
  State<Tasks> createState() => _TasksState();
}

class _TasksState extends State<Tasks> {
  List<Json>? tasks;
  String? error;
  bool done = false;
  @override
  void initState() { super.initState(); unawaited(load()); }
  Future<void> load() async {
    try { final r = await widget.api.list('/tasks', {'workspace_id': widget.workspaceId}); if (mounted) setState(() { tasks = r; error = null; }); }
    on ApiError catch (e) { if (mounted) setState(() => error = e.message); }
  }
  Future<void> set(Json x, bool v) async {
    final old = x['status'];
    setState(() => x['status'] = v ? 'done' : 'open');
    try { await widget.api.call('PATCH', '/tasks/${x['id']}', body: {'status': x['status']}); }
    on ApiError catch (e) { if (mounted) { setState(() => x['status'] = old); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); } }
  }
  @override
  Widget build(BuildContext context) {
    if (tasks == null) return error == null ? const Center(child: CircularProgressIndicator()) : EmptyState(Icons.cloud_off_outlined, "Couldn't load your tasks", error!, action: OutlinedButton(onPressed: load, child: const Text('Try again')));
    final shown = tasks!.where((x) => (x['status'] == 'done') == done).toList();
    final t = Theme.of(context);
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Row(children: [
        ChoiceChip(label: const Text('To do'), selected: !done, onSelected: (_) => setState(() => done = false)), const SizedBox(width: 8),
        ChoiceChip(label: const Text('Done'), selected: done, onSelected: (_) => setState(() => done = true)),
      ])),
      Expanded(child: shown.isEmpty
        ? EmptyState(Icons.check_circle_outline, done ? 'Nothing finished yet' : 'Nothing to do', done ? 'Tasks you tick off will appear here.' : 'When someone commits to something in a conversation, it will appear here.')
        : RefreshIndicator(onRefresh: load, child: ListView.separated(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), itemCount: shown.length, separatorBuilder: (_, _) => const SizedBox(height: 8), itemBuilder: (_, i) {
            final x = shown[i];
            return Card(clipBehavior: Clip.antiAlias, child: ListTile(
              leading: Checkbox(value: x['status'] == 'done', onChanged: (v) => set(x, v!)),
              title: Spoken(x['text'] as String),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (x['assignee'] != null || x['due_text'] != null) Spoken([x['assignee'], x['due_text']].nonNulls.join(' · '), style: TextStyle(color: t.colorScheme.primary)),
                Text('${x['session_title']} · ${day(x['recorded_at'] as String)}', maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SessionScreen(api: widget.api, id: x['session_id'] as String))),
            ));
          }))),
    ]);
  }
}
