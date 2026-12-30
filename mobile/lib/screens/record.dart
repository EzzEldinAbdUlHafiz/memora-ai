import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../api.dart';
import '../queue.dart';
import '../theme.dart';

const _service = MethodChannel('memora/recording');

/// Asked before every recording and upload. Returns whether to keep the audio, or null if cancelled.
Future<bool?> askConsent(BuildContext context, {required String workspace, required String action}) {
  var agreed = false, keep = false;
  return showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true, builder: (context) => StatefulBuilder(builder: (context, set) => SafeArea(child: SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Has everyone agreed?', style: Theme.of(context).textTheme.headlineSmall)),
      Padding(padding: const EdgeInsets.fromLTRB(8, 6, 8, 12), child: Text('This will be saved to your $workspace workspace.')),
      CheckboxListTile(value: agreed, onChanged: (v) => set(() => agreed = v!), controlAffinity: ListTileControlAffinity.leading, title: const Text('Everyone in this conversation knows and has agreed to be recorded and transcribed.')),
      SwitchListTile(value: keep, onChanged: (v) => set(() => keep = v), title: const Text('Keep the audio'), subtitle: const Text('Off: it is deleted after transcription')),
      const SizedBox(height: 12),
      FilledButton(onPressed: agreed ? () => Navigator.pop(context, keep) : null, child: Text(action)),
    ]),
  ))));
}

class RecordScreen extends StatefulWidget {
  const RecordScreen({super.key, required this.api, required this.queue, required this.keepAudio});
  final Api api;
  final UploadQueue queue;
  final bool keepAudio;
  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final recorder = AudioRecorder();
  final watch = Stopwatch(), started = DateTime.now(), levels = List<double>.filled(40, 0, growable: true);
  late final String workspaceId = widget.api.workspaceId!;
  final subs = <StreamSubscription<Object?>>[];
  Timer? tick;
  String? path, error;
  bool paused = false, saving = false;

  @override
  void initState() { super.initState(); unawaited(begin()); }
  @override
  void dispose() {
    tick?.cancel();
    for (final s in subs) { unawaited(s.cancel()); }
    if (Platform.isAndroid) unawaited(_service.invokeMethod<void>('stop').catchError((_) {}));
    unawaited(recorder.dispose());
    super.dispose();
  }

  Future<void> begin() async {
    try {
      if (!await recorder.hasPermission()) { setState(() => error = 'MEMORA AI needs the microphone to record. Turn it on in your phone settings.'); return; }
      if (Platform.isAndroid) await _service.invokeMethod<void>('start');
      path = await widget.queue.newPath('.m4a');
      // Pauses for a phone call, then carries on by itself.
      await recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 16000, numChannels: 1, audioInterruption: AudioInterruptionMode.pauseResume, audioRouteChange: AudioRouteChangeMode.follow), path: path!);
      if (!mounted) return;
      watch.start();
      subs.add(recorder.onStateChanged().listen((s) {
        if (!mounted) return;
        s == RecordState.record ? watch.start() : watch.stop();
        setState(() => paused = s == RecordState.pause);
      }));
      subs.add(recorder.onStopped().listen((s) { if (s.reason != RecordStopReason.stop) unawaited(finish(alreadyStopped: true)); }));
      subs.add(recorder.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
        if (mounted) setState(() { levels..removeAt(0)..add(((a.current + 50) / 50).clamp(0.0, 1.0)); });
      }));
      tick = Timer.periodic(const Duration(milliseconds: 500), (_) { if (mounted) setState(() {}); });
    } on Exception { if (mounted) setState(() => error = "Recording couldn't start. Close other apps using the microphone and try again."); }
  }

  Future<void> finish({bool alreadyStopped = false}) async {
    if (saving) return;
    setState(() => saving = true);
    watch.stop();
    if (!alreadyStopped) await recorder.stop();
    final file = File(path!);
    if (await file.exists() && await file.length() > 0) {
      await widget.queue.add(file, title: '', source: 'recording', workspaceId: workspaceId, keepAudio: widget.keepAudio, at: started);
      unawaited(widget.queue.flush());
    }
    if (mounted) Navigator.pop(context);
  }
  Future<void> discard() async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Delete this recording?'), content: const Text("You can't get it back."),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Keep recording')), TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))],
    ));
    if (yes != true || saving) return;
    saving = true;
    await recorder.cancel();
    if (path != null && await File(path!).exists()) await File(path!).delete();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (error != null) return Scaffold(appBar: AppBar(), body: EmptyState(Icons.mic_off_outlined, 'Not recording', error!));
    return PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) unawaited(discard()); }, child: Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: Text('${widget.api.workspaceType == 'personal' ? 'Personal' : 'Business'} recording')),
      body: SafeArea(child: Column(children: [
        const Spacer(),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.circle, size: 12, color: paused ? t.colorScheme.outline : recordRed), const SizedBox(width: 8), Text(paused ? 'Paused' : 'Recording'),
        ]),
        const SizedBox(height: 8),
        Text(clock(watch.elapsed.inSeconds), style: t.textTheme.displayLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 36),
        ExcludeSemantics(child: SizedBox(height: 72, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final l in levels) Container(width: 4, height: 4 + 68 * (paused ? 0 : l), margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: t.colorScheme.primary, borderRadius: BorderRadius.circular(2))),
        ]))),
        const Spacer(),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: Text('You can lock your phone. Recording keeps going.', textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant))),
        Padding(padding: const EdgeInsets.all(28), child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          IconButton.outlined(tooltip: 'Delete recording', iconSize: 28, onPressed: saving ? null : discard, icon: const Icon(Icons.delete_outline)),
          IconButton.filled(tooltip: 'Stop and save', iconSize: 44, padding: const EdgeInsets.all(20), style: IconButton.styleFrom(backgroundColor: recordRed, foregroundColor: Colors.white), onPressed: saving ? null : finish, icon: const Icon(Icons.stop_rounded)),
          IconButton.outlined(tooltip: paused ? 'Resume' : 'Pause', iconSize: 28, onPressed: saving ? null : () => paused ? recorder.resume() : recorder.pause(), icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded)),
        ])),
      ])),
    ));
  }
}
