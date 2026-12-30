// Runs the real API, worker and database. Only the two AI services are replaced by local stand-ins.
import assert from 'node:assert/strict';
import { mkdtemp, readdir, rm } from 'node:fs/promises';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

let kinds: string[], notes: string[], answer: object, failExtract = false, transcribed = 0;
const vec = (t: string) => Array.from({ length: 768 }, (_, i) => (i === (/deploy/i.test(t) ? 0 : /database|migration/i.test(t) ? 1 : 2) ? 1 : 0));
const ai = createServer(async (req, res) => {
  // Labels each line, then rewrites one line at a time, then writes a title.
  const reply = (body: { format: { properties: Record<string, object> }; messages: { content: string }[] }) => {
    const form = body.format.properties, said = body.messages.at(-1)!.content.split('Line: ').at(-1)!;
    const out = form.lines ? { lines: [...kinds.map((kind, i) => ({ line: i + 1, kind })), { line: 99, kind: 'decision' }] } : form.titles ? { titles: ['Deployment plan', 'x', 'y'] } : { note: notes[/window/.test(said) ? 2 : /deployment/.test(said) ? 0 : 1] };
    send({ message: { content: JSON.stringify(out) } });
  };
  const parts: Buffer[] = [];
  for await (const p of req) parts.push(p as Buffer);
  const send = (b: object, code = 200) => { res.writeHead(code, { 'content-type': 'application/json' }); res.end(JSON.stringify(b)); };
  if (req.url === '/transcribe') { transcribed++; return send({ language: 'ar', duration: 12, segments: [{ start: 0, end: 6, text: 'محتاجين نخلص الـ deployment قبل يوم الخميس' }, { start: 6, end: 12, text: 'وأحمد مسؤول عن database migration' }, { start: 12, end: 15, text: 'والـ window بتاع الـ deployment لسه مقررناهوش' }] }); }
  const body = JSON.parse(Buffer.concat(parts).toString() || '{}');
  if (req.url === '/api/embed') return send({ embeddings: body.input.map(vec) });
  if (req.url === '/api/chat') return body.format.properties.found ? send({ message: { content: JSON.stringify(answer) } }) : failExtract ? send({ error: 'x' }, 500) : reply(body);
  send({});
});
await new Promise<void>((r) => ai.listen(0, '127.0.0.1', r));
const url = `http://127.0.0.1:${(ai.address() as AddressInfo).port}`;
const dir = await mkdtemp(join(tmpdir(), 'memora-test-'));
Object.assign(process.env, { NODE_ENV: 'test', OLLAMA_URL: url, WHISPER_URL: url, AUDIO_DIR: dir });
const { build } = await import('../src/server.ts');
const { runOnce, db } = await import('../src/worker.ts');
const { app: pool } = await import('../src/db.ts');
const api = await build();

type User = { token: string; personal: string; business: string };
const call = (u: User | null, method: 'GET' | 'POST' | 'PATCH' | 'DELETE', path: string, payload?: object) => api.inject({ method, url: path, payload, headers: u ? { authorization: `Bearer ${u.token}` } : {} });
async function signUp(): Promise<User> {
  const r = await call(null, 'POST', '/auth/register', { email: `${crypto.randomUUID()}@Test.invalid`, password: 'correct horse battery', name: 'Test' });
  assert.equal(r.statusCode, 201, r.body);
  const u = { token: r.json().token, personal: '', business: '' };
  for (const w of (await call(u, 'GET', '/me')).json().workspaces) u[w.type as 'personal'] = w.id;
  return u;
}
async function upload(u: User, over: Record<string, string> = {}, name = 'a.m4a') {
  const form = new FormData();
  for (const [k, v] of Object.entries({ workspace_id: u.business, source: 'upload', consent: 'true', consent_version: '1', ...over })) form.set(k, v);
  form.set('file', new Blob(['audio']), name);
  const req = new Request('http://x', { method: 'POST', body: form });
  return api.inject({ method: 'POST', url: '/sessions', payload: Buffer.from(await req.arrayBuffer()), headers: { authorization: `Bearer ${u.token}`, 'content-type': req.headers.get('content-type')! } });
}
let a: User, b: User;
before(async () => {
  kinds = ['decision', 'task', 'undecided']; notes = ['Deploy before Thursday', 'أحمد | - | database migration', 'Deploy window not settled'];
  a = await signUp(); b = await signUp();
});
after(async () => {
  for (const u of [a, b]) await call(u, 'DELETE', '/me');
  await api.close(); await Promise.all([pool.end(), db.end()]); ai.close(); await rm(dir, { recursive: true, force: true });
});

test('upload is refused without consent, sign-in, a valid type, or my own workspace', async () => {
  assert.equal((await upload(a, { consent: 'false' })).statusCode, 400);
  assert.equal((await upload({ ...a, token: 'nope' })).statusCode, 401);
  assert.equal((await upload(a, {}, 'a.exe')).statusCode, 415);
  assert.equal((await upload(a, { workspace_id: b.business })).statusCode, 404);
  assert.deepEqual(await readdir(dir), []);
});
test('upload becomes a cited memory, audio is deleted, other users see nothing', async () => {
  const id = (await upload(a)).json().id;
  assert.equal((await readdir(dir)).length, 1);
  assert.equal(await runOnce(), true);
  const s = (await call(a, 'GET', `/sessions/${id}`)).json();
  assert.equal(s.status, 'ready', s.error);
  assert.ok(s.audio_deleted_at); assert.deepEqual(await readdir(dir), []);
  assert.deepEqual(s.decisions.map((d: { text: string }) => d.text), ['Deploy before Thursday'], 'uncited decision was kept');
  assert.deepEqual(s.tasks.map((t: { text: string }) => t.text), ['database migration'], 'uncited task was kept');

  answer = { found: true, answer: 'أحمد', sources: [1] };
  const good = (await call(a, 'POST', '/ask', { q: 'مين مسؤول عن الـ migration؟' })).json();
  assert.equal(good.found, true); assert.match(good.sources[0].text, /أحمد/);
  answer = { found: true, answer: 'made up', sources: [42] };
  assert.equal((await call(a, 'POST', '/ask', { q: 'deployment' })).json().found, false, 'uncited answer was shown');

  answer = { found: true, answer: 'الـ deployment يوم الجمعة', sources: [1] };
  assert.equal((await call(a, 'POST', '/ask', { q: 'امتى الـ deployment؟' })).json().found, false, 'an answer with a day nobody said was shown');

  const tips = (await call(a, 'GET', `/suggestions?workspace_id=${a.business}`)).json();
  assert.deepEqual(tips.map((x: { kind: string; text: string }) => [x.kind, x.text]), [['undecided', 'Deploy window not settled'], ['task', 'database migration']]);
  assert.match(tips[0].evidence, /deployment/);
  assert.deepEqual((await call(b, 'GET', '/suggestions')).json(), []);
  assert.equal((await call(b, 'POST', `/suggestions/undecided/${tips[0].id}/dismiss`)).statusCode, 404);
  for (const x of tips) assert.equal((await call(a, 'POST', `/suggestions/${x.kind}/${x.id}/dismiss`)).statusCode, 204);
  assert.deepEqual((await call(a, 'GET', '/suggestions')).json(), []);

  assert.deepEqual((await call(a, 'GET', `/search?q=deployment&workspace_id=${a.personal}`)).json(), [], 'business leaked into personal');
  assert.equal((await call(b, 'GET', `/sessions/${id}`)).statusCode, 404);
  assert.deepEqual((await call(b, 'GET', '/search?q=deployment')).json(), []);
  assert.deepEqual((await call(b, 'GET', '/tasks')).json(), []);
  assert.equal((await call(b, 'PATCH', `/tasks/${s.tasks[0].id}`, { status: 'done' })).statusCode, 404);
  assert.equal((await call(b, 'DELETE', `/sessions/${id}`)).statusCode, 404);
  assert.equal((await call(a, 'PATCH', `/tasks/${s.tasks[0].id}`, { status: 'done' })).statusCode, 200);
});
test('a retry resumes after transcription instead of repeating it', async () => {
  const id = (await upload(a)).json().id;
  const before = transcribed; failExtract = true;
  await runOnce();
  assert.equal((await call(a, 'GET', `/sessions/${id}`)).json().stage, 'extract');
  failExtract = false; await runOnce();
  assert.equal((await call(a, 'GET', `/sessions/${id}`)).json().status, 'ready');
  assert.equal(transcribed, before + 1);
});
test('keep_audio keeps the file until the session is deleted', async () => {
  const id = (await upload(a, { keep_audio: 'true' })).json().id;
  await runOnce();
  assert.equal((await readdir(dir)).length, 1);
  assert.equal((await call(a, 'DELETE', `/sessions/${id}`)).statusCode, 204);
  assert.deepEqual(await readdir(dir), []);
});
test('signing out ends the session, and wrong passwords fail', async () => {
  const u = await signUp();
  assert.equal((await call(null, 'POST', '/auth/login', { email: 'nobody@test.invalid', password: 'x' })).statusCode, 401);
  const extra = { ...u };
  assert.equal((await call(u, 'DELETE', '/me')).statusCode, 204);
  assert.equal((await call(extra, 'GET', '/me')).statusCode, 401);
});
test('sign-in attempts are limited per address, and made-up tokens or addresses do not get around it', async () => {
  const attempt = (ip: string, n: number) => api.inject({ method: 'POST', url: '/auth/login', payload: {}, headers: {
    'x-forwarded-for': `198.51.100.${n}, ${ip}, 10.32.2.40`, 'cf-connecting-ip': `198.51.100.${n}`, authorization: `Bearer ${n}` } });
  for (let i = 0; i < 30; i++) assert.equal((await attempt('203.0.113.1', i)).statusCode, 400);
  assert.equal((await attempt('203.0.113.1', 31)).statusCode, 429);
  assert.equal((await attempt('203.0.113.2', 1)).statusCode, 400);
});
