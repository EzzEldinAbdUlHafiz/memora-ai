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
  var agreed = false, keep = true; // kept unless switched off, so a recording can be heard again
  final recording = action == 'Start recording';
  return showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, builder: (context) => StatefulBuilder(builder: (context, set) {
    final text = context.text, c = context.color;
    return SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('Has everyone agreed?', style: text.headlineSmall),
      const SizedBox(height: 4),
      Text.rich(TextSpan(style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant), children: [const TextSpan(text: 'This saves to '), TextSpan(text: workspace == 'personal' ? 'Personal' : 'Business', style: text.labelLarge), const TextSpan(text: '.')])),
      const SizedBox(height: 16),
      MergeSemantics(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => set(() => agreed = !agreed), child: AnimatedContainer(
        duration: context.motion(160), padding: const EdgeInsets.fromLTRB(4, 8, 16, 14),
        decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(14), border: Border.all(width: agreed ? 2 : 1, strokeAlign: BorderSide.strokeAlignOutside, color: agreed ? c.primary : c.outlineVariant)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Transform.scale(scale: 1.25, child: Checkbox(value: agreed, onChanged: (v) => set(() => agreed = v!))), const Expanded(child: Padding(padding: EdgeInsets.only(top: 6), child: Text('Everyone in this conversation knows and has agreed to be recorded and transcribed.')))]),
      ))),
      const SizedBox(height: 12),
      MergeSemantics(child: InkWell(onTap: () => set(() => keep = !keep), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Keep the audio', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)), Text(keep ? 'On: it stays on the server until you delete the memory' : 'Off: it is deleted after transcription', style: text.bodySmall)])),
        Switch(value: keep, onChanged: (v) => set(() => keep = v)),
      ])))),
      const SizedBox(height: 16),
      Press(child: FilledButton(style: recording ? FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: c.tertiary, foregroundColor: Colors.white) : null, onPressed: agreed ? () => Navigator.pop(context, keep) : null, child: Text(action))),
      const SizedBox(height: 10),
      Text(!agreed ? 'Tick the box above to continue' : recording ? 'You can lock your phone while it records' : 'It is kept on your phone until the upload is done', textAlign: TextAlign.center, style: text.bodySmall),
    ])));
  }));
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
  final watch = Stopwatch(), started = DateTime.now(), levels = List<double>.filled(120, 0, growable: true);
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
      unawaited(HapticFeedback.mediumImpact());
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
    unawaited(HapticFeedback.mediumImpact());
    watch.stop();
    if (!alreadyStopped) await recorder.stop();
    final file = File(path!);
    if (await file.exists() && await file.length() > 0) {
      // Every recording gets a name: it is how the user tells their assistant which one they mean.
      String two(int n) => '$n'.padLeft(2, '0');
      final usual = 'Recording ${started.day}/${started.month} ${two(started.hour)}:${two(started.minute)}';
      final c = TextEditingController();
      final typed = !mounted ? null : await showDialog<String>(context: context, barrierDismissible: false, builder: (d) => AlertDialog(
        title: const Text('Name this recording'),
        content: TextField(controller: c, autofocus: true, maxLength: 80, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(hintText: usual, helperText: 'Use this name to tell your assistant which recording you mean.', helperMaxLines: 2), onSubmitted: (v) => Navigator.pop(d, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(d, ''), child: const Text('Skip')), FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
      ));
      final name = (typed ?? '').trim();
      await widget.queue.add(file, title: name.isEmpty ? usual : name, source: 'recording', workspaceId: workspaceId, keepAudio: widget.keepAudio, at: started);
      unawaited(widget.queue.flush());
    }
    if (mounted) Navigator.pop(context);
  }
  Future<void> discard() async {
    final yes = await showDialog<bool>(context: context, builder: (d) => AlertDialog(
      title: const Text('Delete this recording?'), content: const Text("You can't get it back."),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Keep recording')), TextButton(style: TextButton.styleFrom(foregroundColor: d.color.error), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))],
    ));
    if (yes != true || saving) return;
    saving = true;
    await recorder.cancel();
    if (path != null && await File(path!).exists()) await File(path!).delete();
    if (mounted) Navigator.pop(context);
  }

  Widget control(String label, IconData icon, VoidCallback? onTap, {bool main = false}) {
    final c = context.color;
    return Expanded(child: MergeSemantics(child: Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(height: 80, child: Center(child: Press(child: IconButton(
        onPressed: onTap, icon: Icon(icon, size: main ? 40 : 26),
        style: IconButton.styleFrom(fixedSize: Size.square(main ? 80 : 60), shape: const CircleBorder(), backgroundColor: main ? c.tertiary : c.surfaceContainerHighest, foregroundColor: main ? Colors.white : c.onSurface, disabledBackgroundColor: c.surfaceContainerHighest),
      )))),
      const SizedBox(height: 8), Text(label, textAlign: TextAlign.center, style: context.text.labelMedium?.copyWith(color: c.onSurfaceVariant)),
    ])));
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text, c = context.color;
    if (error != null) return Scaffold(appBar: AppBar(), body: EmptyState('Not recording', error!));
    final where = widget.api.workspaceType == 'personal' ? 'Personal' : 'Business';
    return PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) unawaited(discard()); }, child: Scaffold(body: SafeArea(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight), child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(24, 32, 24, 0), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(liveRegion: true, child: Row(children: [Icon(paused ? Icons.pause_rounded : Icons.circle, size: paused ? 16 : 10, color: paused ? c.outline : c.tertiary), const SizedBox(width: 10), Expanded(child: Text(paused ? 'Paused' : 'Recording to $where', style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w500)))])),
        FittedBox(fit: BoxFit.scaleDown, child: Text(clock(watch.elapsed.inSeconds), style: text.displayLarge?.copyWith(fontFeatures: figures, letterSpacing: -2))),
      ])),
      ExcludeSemantics(child: RepaintBoundary(child: AnimatedOpacity(opacity: paused ? .35 : 1, duration: context.motion(160), child: CustomPaint(size: Size(double.infinity, (box.maxHeight * .24).clamp(72, 180)), painter: _Voice([...levels], c.primary))))),
      Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: Column(children: [
        Text(widget.keepAudio ? 'Lock your phone if you like. Recording keeps going. You chose to keep the audio.' : 'Lock your phone if you like. Recording keeps going, and the audio is deleted once it is transcribed.', style: text.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
        const SizedBox(height: 24),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          control('Delete', Icons.delete_outline_rounded, saving ? null : discard),
          control(saving ? 'Saving…' : 'Stop and save', Icons.stop_rounded, saving ? null : finish, main: true),
          control(paused ? 'Resume' : 'Pause', paused ? Icons.play_arrow_rounded : Icons.pause_rounded, saving ? null : () => paused ? recorder.resume() : recorder.pause()),
        ]),
      ])),
    ])))))));
  }
}

/// The last few seconds of sound, newest at the right edge.
class _Voice extends CustomPainter {
  _Voice(this.levels, this.color);
  final List<double> levels;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final shown = (size.width / 7).floor().clamp(1, levels.length);
    for (var i = 0; i < shown; i++) {
      final h = 4 + (size.height - 4) * levels[levels.length - 1 - i];
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(size.width - 4 - i * 7, size.height / 2), width: 4, height: h), const Radius.circular(2)), Paint()..color = color.withValues(alpha: 1 - .65 * i / shown));
    }
  }
  @override
  bool shouldRepaint(_Voice old) => true;
}
