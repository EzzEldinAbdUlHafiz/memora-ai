import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

typedef Json = Map<String, dynamic>;
const consentVersion = '2026-12-30';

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
  static const builtFor = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8080');
  String base = builtFor;
  String? _token;
  Json? me;
  bool onboarded = false;
  String workspaceType = 'personal';

  bool get signedIn => _token != null;
  List<Json> get workspaces => ((me?['workspaces'] as List?) ?? []).cast<Json>();
  String? get workspaceId => workspaces.where((w) => w['type'] == workspaceType).firstOrNull?['id'] as String?;

  Future<void> load() async {
    // An address typed into an older build must not outlive an update that points somewhere new.
    if (await store.read(key: 'server_build') == builtFor) base = await store.read(key: 'server') ?? base;
    onboarded = await store.read(key: 'onboarded') == consentVersion;
    workspaceType = await store.read(key: 'workspace') ?? workspaceType;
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

  void setWorkspace(String type) {
    workspaceType = type;
    notifyListeners();
    unawaited(store.write(key: 'workspace', value: type));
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
    throw ApiError(body is Map && body['error'] is String ? body['error'] as String : 'Something went wrong. Please try again.', res.statusCode);
  }

  Future<dynamic> call(String method, String path, {Json? body, Map<String, String?> query = const {}, Duration timeout = const Duration(seconds: 30)}) {
    final q = {for (final e in query.entries) if (e.value != null) e.key: e.value!};
    final r = http.Request(method, Uri.parse('$base$path').replace(queryParameters: q.isEmpty ? null : q));
    if (body != null) { r.headers['content-type'] = 'application/json'; r.body = jsonEncode(body); }
    return _send(r, timeout: timeout);
  }
  Future<List<Json>> list(String path, [Map<String, String?> query = const {}]) async => ((await call('GET', path, query: query)) as List).cast<Json>();

  Future<void> signIn(String email, String password, {String? name}) async {
    final r = await call('POST', name == null ? '/auth/login' : '/auth/register', body: {'email': email.trim(), 'password': password, 'name': ?name}) as Json;
    _token = r['token'] as String;
    try { await refreshMe(); } catch (_) { _token = null; rethrow; }
    await store.write(key: 'token', value: _token);
  }
  Future<void> refreshMe() async {
    me = await call('GET', '/me') as Json;
    notifyListeners();
    await store.write(key: 'me', value: jsonEncode(me));
  }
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
    final r = http.MultipartRequest('POST', Uri.parse('$base/sessions'))
      ..fields.addAll(fields)
      ..files.add(await http.MultipartFile.fromPath('file', file.path));
    await _send(r, timeout: const Duration(minutes: 30));
  }
}
