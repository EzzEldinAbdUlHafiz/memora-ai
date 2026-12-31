import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';

/// Recordings wait here until the server has them, so nothing is lost offline.
/// Each one is an audio file with a .json file beside it.
class UploadQueue extends ChangeNotifier {
  UploadQueue(this.api, {this.directory});
  final Api api;
  final Directory? directory;
  List<({File audio, Json meta, String? error})> items = [];
  bool _busy = false;
  VoidCallback? onUploaded;

  Future<Directory> _dir() async => (directory ?? Directory('${(await getApplicationSupportDirectory()).path}/queue')).create(recursive: true);
  Future<String> newPath(String ext) async => '${(await _dir()).path}/${DateTime.now().microsecondsSinceEpoch}$ext';
  File _metaFile(File audio) => File('${audio.path}.json');

  Future<void> load() async {
    final found = <({File audio, Json meta, String? error})>[];
    await for (final f in (await _dir()).list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      final audio = File(f.path.substring(0, f.path.length - 5));
      if (await audio.exists()) { found.add((audio: audio, meta: jsonDecode(await f.readAsString()) as Json, error: null)); } else { await f.delete(); }
    }
    // Only this account's recordings are ever shown or sent.
    items = found.where((i) => i.meta['user'] == api.me?['id']).toList()..sort((a, b) => a.audio.path.compareTo(b.audio.path));
    notifyListeners();
  }

  Future<void> add(File audio, {required String title, required String source, required String workspaceId, required bool keepAudio, required DateTime at}) async {
    final meta = <String, dynamic>{'user': api.me!['id'], 'fields': {'id': newId(), 'workspace_id': workspaceId, 'source': source, 'title': title, 'consent': 'true', 'consent_version': consentVersion, 'keep_audio': '$keepAudio', 'recorded_at': at.toUtc().toIso8601String()}};
    await _metaFile(audio).writeAsString(jsonEncode(meta), flush: true);
    items = [...items, (audio: audio, meta: meta, error: null)];
    notifyListeners();
  }

  Future<void> remove(File audio) async {
    for (final f in [audio, _metaFile(audio)]) { if (await f.exists()) await f.delete(); }
    items = items.where((i) => i.audio.path != audio.path).toList();
    notifyListeners();
  }

  Future<void> flush() async {
    if (_busy || !api.signedIn) return;
    _busy = true;
    try {
      for (final i in [...items]) {
        try {
          await api.upload(i.audio, (i.meta['fields'] as Map).cast<String, String>());
          await remove(i.audio);
          onUploaded?.call();
        } on ApiError catch (e) {
          items = [for (final x in items) x.audio.path == i.audio.path ? (audio: x.audio, meta: x.meta, error: e.message) : x];
          notifyListeners();
          if (e.status == 0 || e.status == 401) return;
        }
      }
    } finally { _busy = false; }
  }
}
