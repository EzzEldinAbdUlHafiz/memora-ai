import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';
import 'session.dart';

class Ask extends StatefulWidget {
  const Ask({super.key, required this.api, required this.workspaceId});
  final Api api;
  final String workspaceId;
  @override
  State<Ask> createState() => _AskState();
}

class _AskState extends State<Ask> {
  final input = TextEditingController(), scroll = ScrollController();
  final turns = <({String q, Json? a, String? error})>[];
  bool busy = false;
  @override
  void dispose() { input.dispose(); scroll.dispose(); super.dispose(); }

  Future<void> send([String? text]) async {
    final q = (text ?? input.text).trim();
    if (q.isEmpty || busy) return;
    input.clear();
    setState(() { busy = true; turns.add((q: q, a: null, error: null)); });
    Json? a;
    String? error;
    try { a = await widget.api.call('POST', '/ask', body: {'q': q, 'workspace_id': widget.workspaceId}, timeout: const Duration(minutes: 3)) as Json; } on ApiError catch (e) { error = e.message; }
    if (!mounted) return;
    setState(() { busy = false; turns.last = (q: q, a: a, error: error); });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (scroll.hasClients) unawaited(scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut)); });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(children: [
      Expanded(child: turns.isEmpty
        ? EmptyState(Icons.forum_outlined, 'Ask your ${widget.api.workspaceType} memories', 'Answers come only from your recorded conversations, with the words that prove them.', action: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final q in const ['What did I agree to do?', 'What did we decide recently?', 'إيه المطلوب مني؟']) ActionChip(label: Text(q), onPressed: () => send(q)),
          ]))
        : ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [for (final x in turns) ...[
            Align(alignment: AlignmentDirectional.centerEnd, child: Container(margin: const EdgeInsetsDirectional.only(start: 48, bottom: 12), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), decoration: BoxDecoration(color: t.colorScheme.primary, borderRadius: BorderRadius.circular(18)), child: Text(x.q, textDirection: directionOf(x.q), style: TextStyle(color: t.colorScheme.onPrimary)))),
            if (x.error != null) Text(x.error!, style: TextStyle(color: t.colorScheme.error))
            else if (x.a == null) const Row(children: [SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 12), Text('Looking through your memories…')])
            else ...[
              Semantics(liveRegion: true, child: Spoken(x.a!['answer'] as String, style: t.textTheme.bodyLarge)),
              for (final h in (x.a!['sources'] as List).cast<Json>()) Padding(padding: const EdgeInsets.only(top: 8), child: Card(clipBehavior: Clip.antiAlias, child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SessionScreen(api: widget.api, id: h['session_id'] as String, segment: h['segment'] as int))),
                child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Spoken('“${h['text']}”', maxLines: 3), const SizedBox(height: 6),
                  Text('${h['title']} · ${day(h['recorded_at'] as String)} · ${clock(h['start_s'] as num)}', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                ])),
              ))),
            ],
            const SizedBox(height: 28),
          ]])),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 8, 12), child: Row(children: [
        Expanded(child: TextField(controller: input, minLines: 1, maxLines: 4, maxLength: 500, textInputAction: TextInputAction.send, onSubmitted: (_) => send(), decoration: const InputDecoration(hintText: 'Ask in Arabic or English', counterText: ''))),
        IconButton(tooltip: 'Send', onPressed: busy ? null : send, icon: const Icon(Icons.arrow_upward_rounded)),
      ]))),
    ]);
  }
}
