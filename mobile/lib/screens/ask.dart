import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../theme.dart';

class Turn {
  Turn(this.q);
  final String q;
  Json? a;
  String? error;
  bool get waiting => a == null && error == null;
}

class Ask extends StatefulWidget {
  const Ask({super.key, required this.api, required this.workspaceId, required this.turns, required this.onOpen});
  final Api api;
  final String workspaceId;
  final List<Turn> turns;
  final Future<void> Function(String id, {int? segment, String? fact}) onOpen;
  @override
  State<Ask> createState() => _AskState();
}

class _AskState extends State<Ask> {
  final input = TextEditingController(), scroll = ScrollController();
  bool get busy => widget.turns.lastOrNull?.waiting ?? false;
  Timer? check;
  @override
  void initState() {
    super.initState();
    down();
    // An answer can arrive while another tab is open; pick it up on the way back.
    if (busy) check = Timer.periodic(const Duration(seconds: 1), (t) { if (!busy) { t.cancel(); setState(() {}); down(); } });
  }
  @override
  void dispose() { check?.cancel(); input.dispose(); scroll.dispose(); super.dispose(); }

  void down() => WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && scroll.hasClients) unawaited(scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 220), curve: easeOut)); });
  Future<void> send([String? text]) async {
    final q = (text ?? input.text).trim();
    if (q.isEmpty || busy) return;
    input.clear();
    final turn = Turn(q);
    setState(() => widget.turns.add(turn));
    down();
    try { turn.a = await widget.api.call('POST', '/ask', body: {'q': q, 'workspace_id': widget.workspaceId}, timeout: const Duration(minutes: 3)) as Json; } on ApiError catch (e) { turn.error = e.message; }
    if (!mounted) return;
    setState(() {});
    down();
  }

  List<Widget> answer(Turn x) {
    final text = context.text, a = x.a, second = text.bodyMedium?.copyWith(color: context.color.onSurfaceVariant);
    return [
      Spoken(x.q, style: second),
      const SizedBox(height: 4),
      if (x.error != null) ...[Text(x.error!, style: TextStyle(color: context.color.error)), if (!busy) TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () { setState(() => widget.turns.remove(x)); send(x.q); }, child: const Text('Ask again'))]
      else if (a == null) Semantics(liveRegion: true, child: Row(children: [const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 12), Expanded(child: Text('Looking through your memories…', style: second))]))
      else if (a['found'] == false) Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Not in your ${widget.api.workspaceType} memories', style: text.titleMedium), const SizedBox(height: 4), Spoken(a['answer'] as String, style: second),
      ]))
      else ...[
        Semantics(liveRegion: true, child: Spoken(a['answer'] as String, style: text.titleMedium)),
        for (final h in (a['sources'] as List).cast<Json>()) ...[
          const SizedBox(height: 12), Marked(h['text'] as String),
          InkWell(borderRadius: BorderRadius.circular(8), onTap: () => widget.onOpen(h['session_id'] as String, segment: h['segment'] as int), child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text('${apart(h['title'] as String)}, ${onDay(h['recorded_at'] as String)} at ${clock(h['start_s'] as num)}', style: text.bodySmall)), Icon(Icons.chevron_right_rounded, size: 18, color: context.color.outline),
          ]))),
        ],
      ],
      const SizedBox(height: 32),
    ];
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    Expanded(child: widget.turns.isEmpty
      ? EmptyState('Ask about anything that was said', 'Each answer shows the exact words it came from. If nobody said it, you will be told.', action: Column(children: [
          for (final q in const ['What did I agree to do?', 'What did we decide recently?', 'إيه المطلوب مني؟']) ...[const Divider(), InkWell(onTap: () => send(q), child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 52), child: Row(textDirection: directionOf(q), children: [
            Expanded(child: Text(q, textDirection: directionOf(q))), Icon(Icons.arrow_upward_rounded, size: 18, color: context.color.outline),
          ])))],
        ]))
      : ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), children: [for (final x in widget.turns) ...answer(x)])),
    Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: TextField(controller: input, minLines: 1, maxLines: 4, maxLength: 500, style: context.text.bodyMedium, textInputAction: TextInputAction.send, onSubmitted: (_) => send(), decoration: InputDecoration(
      hintText: 'Ask in Arabic or English', counterText: '', contentPadding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      suffixIcon: Padding(padding: const EdgeInsets.all(4), child: IconButton(tooltip: 'Send', style: IconButton.styleFrom(backgroundColor: context.color.onSurface, foregroundColor: context.color.surface, disabledBackgroundColor: context.color.surfaceContainerHighest, minimumSize: const Size(44, 44)), onPressed: busy ? null : send, icon: const Icon(Icons.arrow_upward_rounded))),
    ))),
  ]);
}
