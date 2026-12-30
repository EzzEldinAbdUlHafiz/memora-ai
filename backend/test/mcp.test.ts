// Connects with the official MCP client over HTTP, through the real sign-in flow.
import assert from 'node:assert/strict';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import pg from 'pg';

const ai = createServer(async (req, res) => { let b = ''; for await (const p of req) b += p; res.end(JSON.stringify({ embeddings: JSON.parse(b).input.map(() => Array(768).fill(1)) })); });
await new Promise<void>((r) => ai.listen(0, '127.0.0.1', r));
Object.assign(process.env, { NODE_ENV: 'test', OLLAMA_URL: `http://127.0.0.1:${(ai.address() as AddressInfo).port}` });
const { build } = await import('../src/server.ts');
const { register, issueLogin } = await import('../src/auth.ts');
const { app: pool, asUser } = await import('../src/db.ts');
const worker = new pg.Pool({ connectionString: process.env.DATABASE_WORKER_URL, max: 1 });
const api = await build();
const base = await api.listen({ host: '127.0.0.1', port: 0 });
process.env.PUBLIC_URL = base;
const password = 'correct horse battery', redirect_uri = 'https://assistant.example/callback';
type Person = { id: string; email: string; session: string; login: string };
let a: Person, b: Person;

async function person(): Promise<Person> {
  const email = `${randomUUID()}@test.invalid`, id = (await register(email, password, 'T'))!;
  const session = await asUser(id, async (c) => (await c.query("insert into sessions (workspace_id, created_by, title, source, status, stage, summary, consent_at, consent_version) select id, $1, 'Planning', 'upload', 'ready', 'done', 'Release plan', now(), '1' from workspaces where type = 'business' returning id", [id])).rows[0].id);
  await worker.query("insert into segments (session_id, workspace_id, idx, start_s, end_s, text) select id, workspace_id, 0, 0, 5, 'Ahmed handles the migration' from sessions where id = $1", [session]);
  await worker.query("insert into tasks (session_id, workspace_id, text, assignee, segment_idx) select id, workspace_id, 'Database migration', 'Ahmed', 0 from sessions where id = $1", [session]);
  return { id, email, session, login: await issueLogin(id) };
}
const form = (path: string, body: Record<string, string>) => fetch(base + path, { method: 'POST', body: new URLSearchParams(body), redirect: 'manual' });
async function authorize(p: Person, over: Record<string, string> = {}) {
  const client_id = (await (await fetch(`${base}/oauth/register`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ client_name: '<b>Bot</b>', redirect_uris: [redirect_uri] }) })).json()).client_id as string;
  const code_verifier = randomBytes(32).toString('base64url');
  const q = { response_type: 'code', client_id, redirect_uri, code_challenge: createHash('sha256').update(code_verifier).digest('base64url'), code_challenge_method: 'S256', state: 'xyz', ...over };
  const r = await form('/oauth/authorize', { ...q, email: p.email, password, ...over });
  return { r, client_id, code_verifier, q, code: new URL(r.headers.get('location') ?? 'http://x').searchParams.get('code') ?? '' };
}
const exchange = (x: Awaited<ReturnType<typeof authorize>>, over = {}) => form('/oauth/token', { grant_type: 'authorization_code', code: x.code, client_id: x.client_id, redirect_uri, code_verifier: x.code_verifier, ...over });
async function connect(token: string) {
  const c = new Client({ name: 'test', version: '1' });
  await c.connect(new StreamableHTTPClientTransport(new URL(`${base}/mcp`), { requestInit: { headers: { authorization: `Bearer ${token}` } } }));
  return c;
}
const use = async (c: Client, name: string, args = {}) => { const r = await c.callTool({ name, arguments: args }) as { isError?: boolean; content: { text: string }[] }; return { error: !!r.isError, text: r.content[0].text }; };

before(async () => { a = await person(); b = await person(); });
after(async () => { await pool.query('delete from users where id = any($1)', [[a.id, b.id]]); await pool.query("delete from oauth_clients where name = '<b>Bot</b>'"); await api.close(); await Promise.all([pool.end(), worker.end()]); ai.close(); });

test('without a valid MCP token the server answers 401 and says where to sign in', async () => {
  for (const token of ['', 'nope', a.login]) {
    const r = await fetch(`${base}/mcp`, { method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' }, body: '{}' });
    assert.equal(r.status, 401);
    const meta = r.headers.get('www-authenticate')!.match(/resource_metadata="([^"]+)"/)![1];
    assert.equal((await (await fetch(meta)).json()).resource, `${base}/mcp`);
  }
});
test('all four tools work, and only on my own memories', async () => {
  const x = await authorize(a);
  assert.equal(x.r.status, 303); assert.equal(new URL(x.r.headers.get('location')!).searchParams.get('state'), 'xyz');
  const t = await (await exchange(x)).json();
  const c = await connect(t.access_token);
  const { tools } = await c.listTools();
  assert.deepEqual(tools.map((k) => k.name).sort(), ['fetch', 'search', 'summary_search', 'todo_search']);
  assert.ok(tools.every((k) => k.annotations?.readOnlyHint));
  for (const [name, args] of [['search', { query: 'migration' }], ['summary_search', { query: 'release' }], ['todo_search', { query: 'ahmed' }], ['summary_search', {}], ['todo_search', {}]] as const) {
    const { results } = JSON.parse((await use(c, name, args)).text);
    assert.deepEqual(results.map((r: { session_id: string }) => r.session_id), [a.session], name);
  }
  assert.match((await use(c, 'fetch', { session_id: a.session })).text, /Ahmed handles/);
  assert.equal((await use(c, 'fetch', { session_id: b.session })).error, true);
  assert.equal((await fetch(`${base}/me`, { headers: { authorization: `Bearer ${t.access_token}` } })).status, 401, 'MCP token worked on the app API');
  // Refresh rotates; disconnecting in the app cuts access.
  const n = await (await form('/oauth/token', { grant_type: 'refresh_token', refresh_token: t.refresh_token, client_id: x.client_id })).json();
  assert.ok(n.access_token);
  assert.equal((await form('/oauth/token', { grant_type: 'refresh_token', refresh_token: t.refresh_token, client_id: x.client_id })).status, 400);
  await assert.rejects(connect(t.access_token));
  const auth = { authorization: `Bearer ${a.login}` };
  const [conn] = await (await fetch(`${base}/connections`, { headers: auth })).json();
  assert.equal((await fetch(`${base}/connections/${conn.id}`, { method: 'DELETE', headers: { authorization: `Bearer ${b.login}` } })).status, 404);
  assert.equal((await fetch(`${base}/connections/${conn.id}`, { method: 'DELETE', headers: auth })).status, 204);
  await assert.rejects(connect(n.access_token));
});
test('stolen, reused or altered sign-in codes are refused', async () => {
  const x = await authorize(a);
  assert.equal((await exchange(x, { code_verifier: 'A'.repeat(43) })).status, 400);
  assert.equal((await exchange(x)).status, 400, 'a code still worked after a failed try');
  const y = await authorize(a);
  assert.equal((await exchange(y)).status, 200); assert.equal((await exchange(y)).status, 400);
});
test('unregistered return addresses, missing PKCE and wrong passwords are refused', async () => {
  assert.equal((await authorize(a, { redirect_uri: 'https://evil.example/callback' })).r.status, 400);
  assert.equal((await authorize(a, { code_challenge: '' })).r.status, 400);
  assert.equal((await authorize(a, { password: 'wrong' })).r.status, 401);
});
test('the sign-in page escapes the assistant\'s name', async () => {
  const { q } = await authorize(a);
  const html = await (await fetch(`${base}/oauth/authorize?${new URLSearchParams(q)}`)).text();
  assert.ok(!html.includes('<b>Bot</b>')); assert.ok(html.includes('&#60;b&#62;Bot'));
});
test('MCP connections cannot write to the database', async () => {
  await assert.rejects(asUser(a.id, (c) => c.query("update tasks set status = 'done'"), true), /read-only/);
});
