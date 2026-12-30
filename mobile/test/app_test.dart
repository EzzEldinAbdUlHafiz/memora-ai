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

Json user(String id) => {'id': id, 'name': 'Mona', 'email': 'm@test.invalid', 'summary_language': 'auto', 'workspaces': [{'id': 'w1', 'name': 'Personal', 'type': 'personal'}, {'id': 'w2', 'name': 'Business', 'type': 'business'}]};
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
    expect(result, isFalse, reason: 'audio is not kept unless asked');
  });

  testWidgets('a memory shows its proof and fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = Api(client: MockClient((_) async => ok({'title': 'خطة الـ deployment', 'recorded_at': '2026-12-30T10:00:00Z', 'duration_s': 61, 'audio_deleted_at': 'x', 'keep_audio': false, 'status': 'ready', 'summary': 'ملخص', 'decisions': [{'text': 'Deploy before Thursday', 'segment': 0}], 'tasks': [{'id': 't', 'text': 'database migration', 'assignee': 'أحمد', 'due_text': null, 'status': 'open', 'segment': 1}], 'transcript': [{'segment': 0, 'start_s': 0, 'text': 'محتاجين نخلص قبل الخميس'}, {'segment': 1, 'start_s': 6, 'text': 'وأحمد مسؤول'}]})));
    await tester.pumpWidget(MaterialApp(home: SessionScreen(api: api, id: 's', segment: 1)));
    await tester.pumpAndSettle();
    expect(find.text('وأحمد مسؤول'), findsOneWidget);
    expect(find.textContaining('Audio deleted'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('an offline recording is kept, uploaded with consent, and never sent from another account', () async {
    var online = false, id = 'u1', uploads = 0;
    String? sent;
    final api = Api(client: MockClient((r) async {
      if (r.url.path == '/auth/login') return ok({'token': 't'});
      if (r.url.path == '/me') return ok(user(id));
      if (!online) throw const SocketException('offline');
      uploads++;
      sent = latin1.decode(r.bodyBytes);
      return ok({'id': 's1'}, 201);
    }));
    await api.signIn('m@test.invalid', 'password12');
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
    expect(sent!.indexOf('name="consent"'), inInclusiveRange(0, sent!.indexOf('AUDIO')));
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
