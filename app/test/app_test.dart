import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memora/api.dart';
import 'package:memora/main.dart';
import 'package:memora/queue.dart';
import 'package:memora/screens/record.dart';
import 'package:memora/screens/session.dart';
import 'package:memora/theme.dart';

Json user(String id) => {'id': id, 'email': 'm@test.invalid', 'workspaces': [{'id': 'w1', 'name': 'Personal', 'kind': 'personal'}, {'id': 'w2', 'name': 'Business', 'kind': 'business'}]};
http.Response ok(Object? b, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(b)), code);

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('each line reads in its own direction', () {
    expect(directionOf('الـ deployment يوم الخميس'), TextDirection.rtl);
    expect(directionOf('12: Deploy مع أحمد'), TextDirection.ltr);
    expect(directionOf('... '), TextDirection.ltr);
  });

  testWidgets('continuing needs agreement to the terms', (tester) async {
    final api = Api(client: MockClient((_) async => ok({}, 500)));
    await tester.pumpWidget(MemoraApp(api: api, queue: UploadQueue(api)));
    FilledButton button() => tester.widget(find.widgetWithText(FilledButton, 'Continue'));
    expect(button().onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(button().onPressed, isNotNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('an account is made with a password, and a taken email leads to signing in', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'onboarded': consentVersion});
    final asked = <String>[];
    var signedIn = false;
    final api = Api(client: MockClient((r) async {
      if (r.method == 'POST') asked.add('${r.url.path} ${r.body}');
      if (r.url.path == '/v1/auth/register') return ok({'detail': 'email_taken'}, 409);
      if (r.url.path == '/v1/auth/login') { signedIn = true; return ok({'access_token': 't'}); }
      if (r.url.path == '/v1/me') return ok(user('u1'));
      return ok(<dynamic>[]);
    }));
    await api.load();
    await tester.pumpWidget(MemoraApp(api: api, queue: UploadQueue(api)));
    final email = find.widgetWithText(TextFormField, 'Email'), password = find.widgetWithText(TextFormField, 'Password');
    await tester.enterText(email, 'm@test.invalid');
    await tester.enterText(password, 'short');
    await tester.tap(find.text('Create account'));
    await tester.pump();
    expect(find.text('Use at least 10 characters'), findsOneWidget);
    expect(asked, isEmpty);
    await tester.enterText(password, 'long enough now');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('This email already has an account. Sign in instead.'), findsOneWidget);
    expect(api.signedIn, isFalse);
    await tester.tap(find.text('I already have an account'));
    await tester.pump();
    expect(tester.widget<EditableText>(find.descendant(of: password, matching: find.byType(EditableText))).obscureText, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect((signedIn, api.signedIn), (true, true));
    expect(asked.last, '/v1/auth/login {"email":"m@test.invalid","password":"long enough now"}');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recording cannot start until everyone has agreed', (tester) async {
    bool? result;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () async => result = await askConsent(c, workspace: 'business', action: 'Start recording'), child: const Text('go')))));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();
    expect(result, isTrue, reason: 'audio is kept unless switched off');
  });

  testWidgets('a memory shows its proof and fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = Api(client: MockClient((_) async => ok({'id': 's', 'workspace_id': 'w1', 'title': 'خطة الـ deployment', 'started_at': '2026-12-30T10:00:00Z', 'duration_ms': 61000, 'transcribed_ms': 61000, 'audio_deleted_at': 'x', 'status': 'ready', 'error': null, 'summary': 'ملخص', 'folder_id': null, 'goals': [{'id': 'g', 'body': 'Ship this week', 'start_ms': 0}], 'decisions': [{'id': 'd', 'body': 'Deploy before Thursday', 'start_ms': 0}, {'id': 'e', 'body': 'No proof for this one', 'start_ms': null}], 'tasks': [{'id': 't', 'session_id': 's', 'body': 'database migration', 'assignee': 'أحمد', 'due_text': null, 'start_ms': 6000, 'done': false}], 'segments': [{'start_ms': 0, 'end_ms': 5000, 'speaker': null, 'body': 'محتاجين نخلص قبل الخميس'}, {'start_ms': 6000, 'end_ms': 9000, 'speaker': null, 'body': 'وأحمد مسؤول'}]})));
    await tester.pumpWidget(MaterialApp(home: SessionScreen(api: api, id: 's', segment: 6000)));
    await tester.pumpAndSettle();
    expect(find.text('وأحمد مسؤول'), findsOneWidget);
    expect(find.textContaining('Audio deleted'), findsOneWidget);
    await tester.tap(find.text('Notes'));
    await tester.pumpAndSettle();
    for (final shown in ['ملخص', 'Goals', 'Ship this week', 'Deploy before Thursday', 'No proof for this one', 'database migration']) { expect(find.text(shown), findsOneWidget); }
    await tester.pumpWidget(const SizedBox());
  });

  // A signed-in app on made-up data. "calls" collects everything it sends.
  Future<List<String>> openApp(WidgetTester tester, {Size size = const Size(360, 780)}) async {
    final calls = <String>[], quote = 'أحمد، ممكن تمسك الـ database migration؟ هخلصها بكرة.';
    final task = {'id': 't1', 'session_id': 's1', 'body': 'Finish the migration', 'assignee': 'Ahmed', 'due_text': 'tomorrow', 'start_ms': 6000, 'done': false, 'session_title': 'خطة الإصدار', 'started_at': '2026-12-29T10:00:00Z'};
    final memory = {'id': 's1', 'workspace_id': 'w1', 'title': 'Release planning', 'started_at': '2026-12-29T10:00:00Z', 'duration_ms': 60000, 'transcribed_ms': 60000, 'audio_deleted_at': 'x', 'status': 'ready', 'error': null, 'summary': 'A summary', 'folder_id': null};
    tester.view.physicalSize = size; tester.view.devicePixelRatio = 1; addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'onboarded': consentVersion, 'token': 't', 'me': jsonEncode({...user('u1'), 'workspaces': [{'id': 'w1', 'type': 'personal'}, {'id': 'w2', 'type': 'business'}]})});
    final api = Api(client: MockClient((r) async {
      calls.add('${r.method} ${r.url.path} ${r.body}');
      if (r.method == 'PATCH') return http.Response('', 204);
      return ok(switch (r.url.path) {
        '/v1/me' => user('u1'), '/v1/tasks' => [task],
        '/v1/sessions' => r.url.queryParameters['folder_id'] == 'f1' || r.url.queryParameters['name'] == 'nothing' ? <Json>[] : [memory],
        '/v1/folders' => [{'id': 'f1', 'name': 'Nations of Sky', 'recordings': 0}], '/v1/search' => <Json>[], '/v1/digests' => [{'id': 'g1', 'period_start': '2026-12-25', 'period_end': '2026-12-31', 'body': 'Three calls this week.\nPricing is still open.', 'created_at': '2026-12-31T10:00:00Z'}],
        _ => {...memory, 'goals': <Json>[], 'decisions': [{'id': 'd1', 'body': 'Use PostgreSQL', 'start_ms': 30000}], 'tasks': [task], 'segments': [{'start_ms': 6000, 'end_ms': 20000, 'speaker': null, 'body': quote}, {'start_ms': 30000, 'end_ms': 40000, 'speaker': null, 'body': 'We agreed on PostgreSQL'}]},
      });
    }));
    await api.load();
    final dir = Directory.systemTemp.createTempSync(); addTearDown(() => dir.deleteSync(recursive: true));
    await tester.pumpWidget(MemoraApp(api: api, queue: UploadQueue(api, directory: dir)));
    await tester.pumpAndSettle();
    return calls;
  }
  Future<void> close(WidgetTester tester) async { await tester.pumpWidget(const SizedBox()); await tester.pump(const Duration(seconds: 5)); }

  testWidgets('a note opens its proof in place, and the transcript opens at those words', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Release planning'));
    await tester.pumpAndSettle();
    expect(find.byType(Marked), findsOneWidget);
    expect(find.text('We agreed on PostgreSQL'), findsOneWidget, reason: 'the first note shows its proof');
    await tester.tap(find.text('Finish the migration'));
    await tester.pumpAndSettle();
    expect(find.textContaining('أحمد، ممكن'), findsOneWidget);
    expect(find.text('We agreed on PostgreSQL'), findsNothing);
    await tester.ensureVisible(find.text('Open in transcript'));
    await tester.tap(find.text('Open in transcript'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(Marked), matching: find.textContaining('أحمد، ممكن')), findsOneWidget);
    expect(find.text('We agreed on PostgreSQL'), findsOneWidget);
    await close(tester);
  });

  testWidgets('ticking a task can be undone', (tester) async {
    final calls = await openApp(tester);
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Finish the migration'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Finish the migration'), findsOneWidget);
    expect(calls.where((c) => c.startsWith('PATCH')), ['PATCH /v1/tasks/t1 {"done":true}', 'PATCH /v1/tasks/t1 {"done":false}']);
    await close(tester);
  });

  testWidgets('recordings are narrowed by folder and found by name', (tester) async {
    final calls = await openApp(tester, size: const Size(640, 780)); // wide enough to show every chip
    expect(find.text('Release planning'), findsOneWidget);
    expect(find.text('Digest, 25/12 to 31/12'), findsOneWidget);
    await tester.tap(find.text('Nations of Sky (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Release planning'), findsNothing);
    expect(find.text('Nothing here'), findsOneWidget);
    await tester.tap(find.text('All folders'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'release');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Recordings with this name'), findsOneWidget);
    expect(calls.any((c) => c.startsWith('GET /v1/sessions') ), isTrue);
    await close(tester);
  });

  testWidgets('a wide screen shows the memory beside the list', (tester) async {
    await openApp(tester, size: const Size(1024, 700));
    await tester.tap(find.text('Release planning'));
    await tester.pumpAndSettle();
    expect(find.text('Release planning'), findsNWidgets(2));
    expect(find.text('Search what was said'), findsOneWidget);
    await close(tester);
  });

  test('a joined team is a third workspace, picked by its own id', () async {
    FlutterSecureStorage.setMockInitialValues({'token': 't', 'me': jsonEncode({'id': 'u1', 'workspaces': [{'id': 'w1', 'type': 'personal', 'role': 'owner'}, {'id': 'w2', 'type': 'business', 'role': 'owner'}, {'id': 'w9', 'type': 'business', 'role': 'member', 'owner_email': 'sara@team.example'}]})});
    final api = Api(client: MockClient((_) async => ok({}, 500)));
    await api.load();
    expect(api.workspaceId, 'w1');
    api.setWorkspace('business');
    expect((api.workspaceId, api.ownBusiness?['id']), ('w2', 'w2'), reason: 'your own Business, not the team');
    api.setWorkspace('w9');
    expect((api.workspaceId, api.workspaceType, Api.label(api.workspace!)), ('w9', 'business', 'Team sara'));
  });

  test('an Arabic title cannot scramble the date beside it', () => expect(apart('خطة'), '\u2068خطة\u2069'));

  test('an offline recording is kept, uploaded with consent, and never sent from another account', () async {
    var online = false, id = 'u1', uploads = 0;
    final sent = <String>[];
    final api = Api(client: MockClient((r) async {
      if (r.url.path == '/v1/auth/login') return ok({'access_token': 't'});
      if (r.url.path == '/v1/me') return ok(user(id));
      if (!online) throw const SocketException('offline');
      uploads++;
      sent.add('${r.method} ${r.url.path.replaceAll(RegExp('[0-9a-f-]{36}'), 'ID')} ${utf8.decode(r.bodyBytes)}');
      return ok({'status': 'uploading'});
    }));
    await api.signIn('m@test.invalid', 'a long password');
    final dir = await Directory.systemTemp.createTemp('memora');
    addTearDown(() => dir.delete(recursive: true));
    final q = UploadQueue(api, directory: dir);
    final f = await File(await q.newPath('.m4a')).writeAsString('AUDIO');
    await q.add(f, title: '', source: 'recording', workspaceId: 'w2', keepAudio: false, at: DateTime(2026));
    await q.flush();
    expect(q.items.single.error, contains("Can't reach"));

    online = true;
    id = 'u2';
    await api.refreshMe();
    final other = UploadQueue(api, directory: dir);
    await other.load();
    await other.flush();
    expect((other.items.length, uploads), (0, 0));

    id = 'u1';
    await api.refreshMe();
    final restarted = UploadQueue(api, directory: dir);
    await restarted.load();
    expect(restarted.items, hasLength(1));
    await restarted.flush();
    expect(restarted.items, isEmpty);
    expect(dir.listSync(), isEmpty);
    expect(sent, hasLength(3));
    expect(sent[0], allOf(startsWith('PUT /v1/sessions/ID '), contains('"consent_confirmed":true'), contains('"workspace_id":"w2"')));
    expect(sent[1], 'PUT /v1/sessions/ID/audio/1 AUDIO');
    expect(sent[2], 'POST /v1/sessions/ID/audio/complete {"parts":1}');
  });
  test('a typed server address is kept, but not after an update built for another address', () async {
    await Api().setServer('https://typed.example.com/');
    final same = Api();
    await same.load();
    expect(same.base, 'https://typed.example.com');
    FlutterSecureStorage.setMockInitialValues({'server': 'http://127.0.0.1:8080'});
    final updated = Api();
    await updated.load();
    expect(updated.base, Api.builtFor);
  });
}
