import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

typedef Json = Map<String, dynamic>;
const consentVersion = '2026-12-30';

/// A random ID the phone picks for a recording, so repeating an upload never makes a second copy.
String newId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class ApiError implements Exception {
  ApiError(this.message, [this.status = 0]);
  final String message;
  final int status; // 0 means the server could not be reached
  @override
  String toString() => message;
}

class Api extends ChangeNotifier {
  Api({http.Client? client, this.store = const FlutterSecureStorage()}) : _http = client ?? http.Client();
  final http.Client _http;
  final FlutterSecureStorage store;
  static const builtFor = String.fromEnvironment('API_URL', defaultValue: 'http://127.0.0.1:8000');
  String base = builtFor;
  String? _token;
  Json? me;
  bool onboarded = false;
  String _picked = 'personal'; // a workspace id, or 'personal' / 'business' for the user's own

  bool get signedIn => _token != null;
  List<Json> get workspaces => ((me?['workspaces'] as List?) ?? []).cast<Json>();
  /// The workspace being looked at. A team's workspace is picked by id, the user's own by type.
  Json? get workspace => workspaces.where((w) => w['id'] == _picked).firstOrNull ?? workspaces.where((w) => w['type'] == _picked).firstOrNull ?? workspaces.firstOrNull;
  String get workspaceType => workspace?['type'] as String? ?? 'personal';
  String? get workspaceId => workspace?['id'] as String?;
  /// The user's own Business workspace: the one they can invite teammates into.
  Json? get ownBusiness => workspaces.where((w) => w['type'] == 'business' && w['role'] != 'member').firstOrNull;
  static String label(Json w) => w['role'] == 'member' ? 'Team ${'${w['owner_email'] ?? ''}'.split('@').first}' : w['type'] == 'personal' ? 'Personal' : 'Business';

  Future<void> load() async {
    // An address typed into an older build must not outlive an update that points somewhere new.
    if (await store.read(key: 'server_build') == builtFor) base = await store.read(key: 'server') ?? base;
    onboarded = await store.read(key: 'onboarded') == consentVersion;
    _picked = await store.read(key: 'workspace') ?? _picked;
    _token = await store.read(key: 'token');
    final cached = await store.read(key: 'me');
    if (cached != null) me = jsonDecode(cached) as Json;
    if (signedIn) unawaited(refreshMe().catchError((_) {}));
  }

  Future<void> finishOnboarding() async {
    onboarded = true;
    notifyListeners();
    await store.write(key: 'onboarded', value: consentVersion);
  }

  Future<void> setServer(String url) async {
    final u = Uri.tryParse(url.trim());
    if (u == null || !u.hasAuthority || !(u.isScheme('https') || u.isScheme('http'))) throw ApiError('Enter a full address, such as https://memora.example.com');
    base = url.trim().replaceAll(RegExp(r'/+$'), '');
    await store.write(key: 'server', value: base);
    await store.write(key: 'server_build', value: builtFor);
  }

  void setWorkspace(String idOrType) {
    _picked = idOrType;
    notifyListeners();
    unawaited(store.write(key: 'workspace', value: idOrType));
  }

  Future<dynamic> _send(http.BaseRequest r, {Duration timeout = const Duration(seconds: 30)}) async {
    if (_token != null) r.headers['authorization'] = 'Bearer $_token';
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(r).timeout(timeout)).timeout(timeout);
    } on Exception {
      throw ApiError("Can't reach MEMORA AI. Check your connection and try again.");
    }
    dynamic body;
    try { body = res.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes)); } on FormatException { body = null; }
    if (res.statusCode < 300) return body;
    if (res.statusCode == 401 && _token != null) await _clear();
    throw ApiError(body is Map && body['detail'] is String ? _plain[body['detail']] ?? body['detail'] as String : 'Something went wrong. Please try again.', res.statusCode);
  }

  static const _plain = {
    'wrong_email_or_password': 'Wrong email or password.',
    'email_taken': 'This email already has an account. Sign in instead.',
    'too_many_attempts': 'Too many tries. Wait 15 minutes and try again.',
    'session_not_found': 'This memory no longer exists.',
    'workspace_not_found': 'Workspace not found.',
    'audio_too_large': 'This recording is too large.',
    'session_not_failed': 'Nothing to retry.',
    'folder_exists': 'There is already a folder with this name.',
    'folder_not_found': 'This folder no longer exists.',
    'invite_wrong_or_expired': 'That code is wrong, already used, or has expired.',
    'only_the_owner_of_a_business_workspace_can_invite': 'Only the owner of a Business workspace can invite people.',
    'only_the_recorder_or_owner_can_delete': 'Only the person who recorded this, or the workspace owner, can delete it.',
    'webhook_must_be_https': 'The address must start with https://',
    'webhook_host_not_found': "That address can't be found.",
    'webhook_must_be_public': 'The address must be a public one on the internet.',
  };
  static const _missing = 'This server does not do this yet.';

  Future<dynamic> _raw(String method, String path, {Json? body, Map<String, String?> query = const {}, Duration timeout = const Duration(seconds: 30)}) {
    final q = {for (final e in query.entries) if (e.value != null) e.key: e.value!};
    final r = http.Request(method, Uri.parse('$base/v1$path').replace(queryParameters: q.isEmpty ? null : q));
    if (body != null) { r.headers['content-type'] = 'application/json'; r.body = jsonEncode(body); }
    return _send(r, timeout: timeout);
  }

  /// The screens were written for another server. This turns its requests and answers into this server's.
  /// Summaries, tasks and decisions appear once the user's assistant has analysed a recording.
  /// Questions and follow-up suggestions are not on this server yet.
  Future<dynamic> call(String method, String path, {Json? body, Map<String, String?> query = const {}, Duration timeout = const Duration(seconds: 30)}) async {
    if (method == 'GET' && (path == '/suggestions' || path == '/connections')) return <dynamic>[];
    if (path == '/ask' || path.startsWith('/suggestions/') || path.startsWith('/connections/') || (method == 'PATCH' && path == '/me')) throw ApiError(_missing, 501);
    if (method == 'PATCH' && path.startsWith('/tasks/')) body = {'done': body?['status'] == 'done'};
    final r = await _raw(method, path, body: body, query: query, timeout: timeout);
    if (method == 'GET' && path == '/tasks') return [for (final t in (r as List).cast<Json>()) <String, dynamic>{..._task(t), 'session_title': t['session_title'] ?? 'New recording', 'recorded_at': t['started_at']}];
    if (method == 'GET' && path == '/sessions') return [for (final s in r as List) _session(s as Json)];
    if (path.startsWith('/sessions/') && r is Map) return _session(r as Json);
    if (path == '/search') {
      return [for (final h in (r as List).cast<Json>()) <String, dynamic>{
        'session_id': h['session_id'], 'title': h['title'] ?? 'New recording', 'recorded_at': h['started_at'],
        'start_s': (h['start_ms'] as num) / 1000, 'text': h['body'], 'segment': h['start_ms'],
      }];
    }
    return r;
  }
  static Json _task(Json t) => {'id': t['id'], 'session_id': t['session_id'], 'text': t['body'], 'assignee': t['assignee'], 'due_text': t['due_text'], 'status': t['done'] == true ? 'done' : 'open', 'segment': t['start_ms']};
  static Json _session(Json s) {
    final status = s['status'] as String;
    return {
      ...s,
      'title': s['title'] ?? 'New recording',
      'recorded_at': s['started_at'],
      'duration_s': s['duration_ms'] == null ? null : (s['duration_ms'] as num) / 1000,
      'status': const {'ready', 'failed', 'queued'}.contains(status) ? status : 'processing',
      'stage': status == 'transcribing' ? 'transcribe' : null,
      'keep_audio': s['keep_audio'] == true,
      for (final k in const ['goals', 'decisions']) k: [for (final d in ((s[k] as List?) ?? const []).cast<Json>()) <String, dynamic>{'id': d['id'], 'text': d['body'], 'segment': d['start_ms']}],
      'tasks': [for (final t in ((s['tasks'] as List?) ?? const []).cast<Json>()) _task(t)],
      // A line is known by the moment it starts, which is also what a search result points at.
      'transcript': [for (final g in ((s['segments'] as List?) ?? const []).cast<Json>()) <String, dynamic>{'segment': g['start_ms'], 'start_s': (g['start_ms'] as num) / 1000, 'text': g['body']}],
    };
  }
  Future<List<Json>> list(String path, [Map<String, String?> query = const {}]) async => ((await call('GET', path, query: query)) as List).cast<Json>();

  Future<void> signIn(String email, String password, {bool create = false}) async {
    final r = await _raw('POST', create ? '/auth/register' : '/auth/login', body: {'email': email.trim(), 'password': password}) as Json;
    _token = r['access_token'] as String;
    try { await refreshMe(); } catch (_) { _token = null; rethrow; }
    await store.write(key: 'token', value: _token);
  }
  Future<void> refreshMe() async {
    final r = await _raw('GET', '/me') as Json;
    final email = r['email'] as String? ?? '';
    me = {...r, 'name': email.split('@').first, 'workspaces': [for (final w in (r['workspaces'] as List).cast<Json>()) {...w, 'type': w['kind']}]};
    notifyListeners();
    await store.write(key: 'me', value: jsonEncode(me));
  }
  /// The name is how the user tells their assistant which recording they mean.
  Future<void> rename(String id, String name) => _raw('PATCH', '/sessions/$id', body: {'title': name});
  /// Fetches kept audio into a temporary file for playing. The caller deletes it when done.
  Future<File> audio(String id) async {
    final r = http.Request('GET', Uri.parse('$base/v1/sessions/$id/audio'));
    if (_token != null) r.headers['authorization'] = 'Bearer $_token';
    final file = File('${(await getTemporaryDirectory()).path}/memora-$id.m4a');
    try {
      final res = await _http.send(r).timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw ApiError(res.statusCode == 404 ? 'The audio of this recording was not kept.' : 'Something went wrong. Please try again.', res.statusCode);
      await res.stream.pipe(file.openWrite());
    } on ApiError { rethrow; } on Exception { throw ApiError("Can't reach MEMORA AI. Check your connection and try again."); }
    return file;
  }
  Future<void> deleteAudio(String id) => _raw('DELETE', '/sessions/$id/audio');
  /// The recording as a Markdown document, for sharing.
  Future<String> export(String id) async {
    final r = http.Request('GET', Uri.parse('$base/v1/sessions/$id/export'));
    if (_token != null) r.headers['authorization'] = 'Bearer $_token';
    try {
      final res = await http.Response.fromStream(await _http.send(r).timeout(const Duration(seconds: 30)));
      if (res.statusCode != 200) throw ApiError('Something went wrong. Please try again.', res.statusCode);
      return utf8.decode(res.bodyBytes);
    } on ApiError { rethrow; } on Exception { throw ApiError("Can't reach MEMORA AI. Check your connection and try again."); }
  }
  // Teammates in the user's Business workspace.
  Future<Json> invite(String workspaceId) async => await _raw('POST', '/workspaces/$workspaceId/invite') as Json;
  Future<void> join(String code) async { final r = await _raw('POST', '/workspaces/join', body: {'code': code}) as Json; await refreshMe(); setWorkspace(r['workspace_id'] as String); }
  Future<List<Json>> members(String workspaceId) async => ((await _raw('GET', '/workspaces/$workspaceId/members')) as List).cast<Json>();
  Future<void> removeMember(String workspaceId, String userId) async { await _raw('DELETE', '/workspaces/$workspaceId/members/$userId'); await refreshMe(); }
  // The address told when a transcript or an analysis is ready. Null when none is set.
  Future<Json?> webhook(String workspaceId) async { try { return await _raw('GET', '/workspaces/$workspaceId/webhook') as Json; } on ApiError catch (e) { if (e.status == 404) return null; rethrow; } }
  Future<Json> setWebhook(String workspaceId, String url) async => await _raw('PUT', '/workspaces/$workspaceId/webhook', body: {'url': url}) as Json;
  Future<void> deleteWebhook(String workspaceId) => _raw('DELETE', '/workspaces/$workspaceId/webhook');
  /// What the user's assistant wrote about a span of days, newest first.
  Future<List<Json>> digests(String workspaceId) async => ((await _raw('GET', '/digests', query: {'workspace_id': workspaceId})) as List).cast<Json>();
  /// Folders group recordings inside one workspace, for example one per company.
  Future<List<Json>> folders(String workspaceId) async => ((await _raw('GET', '/folders', query: {'workspace_id': workspaceId})) as List).cast<Json>();
  Future<Json> newFolder(String workspaceId, String name) async => await _raw('POST', '/folders', body: {'workspace_id': workspaceId, 'name': name}) as Json;
  Future<void> deleteFolder(String id) => _raw('DELETE', '/folders/$id');
  Future<void> moveTo(String sessionId, String? folderId) => _raw('PATCH', '/sessions/$sessionId', body: {'folder_id': folderId});
  /// A one-time code, and the address, for linking an assistant such as Claude.
  Future<Json> assistantCode() async => await _raw('POST', '/assistant-code') as Json;
  Future<void> signOut() async {
    try { await call('POST', '/auth/logout'); } on ApiError { /* signing out locally is enough */ }
    await _clear();
  }
  Future<void> deleteAccount() async { await call('DELETE', '/me'); await _clear(); }
  Future<void> _clear() async {
    _token = null; me = null;
    notifyListeners();
    await store.delete(key: 'token'); await store.delete(key: 'me');
  }

  Future<void> upload(File file, Map<String, String> fields) async {
    final id = fields['id']!, title = fields['title'] ?? '';
    final s = await _raw('PUT', '/sessions/$id', body: {
      'workspace_id': fields['workspace_id'], 'started_at': fields['recorded_at'],
      'title': title.isEmpty ? null : title, 'consent_confirmed': fields['consent'] == 'true', 'keep_audio': fields['keep_audio'] == 'true',
    }) as Json;
    if (s['status'] != 'uploading') return; // the server already has it: the last reply was lost
    final r = http.Request('PUT', Uri.parse('$base/v1/sessions/$id/audio/1'))
      ..headers['content-type'] = 'application/octet-stream'
      ..bodyBytes = await file.readAsBytes();
    await _send(r, timeout: const Duration(minutes: 30));
    await _raw('POST', '/sessions/$id/audio/complete', body: {'parts': 1});
  }
}
