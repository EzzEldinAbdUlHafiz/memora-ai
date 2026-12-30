import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, before, test } from 'node:test';
import pg from 'pg';
import { app, asUser } from '../src/db.ts';

const worker = new pg.Pool({ connectionString: process.env.DATABASE_WORKER_URL, max: 2 });
const owner = new pg.Pool({ connectionString: process.env.DATABASE_OWNER_URL, max: 1 });
type Person = { id: string; ws: string; session: string };
let a: Person, b: Person;

async function person(name: string): Promise<Person> {
  const id = randomUUID();
  await app.query('insert into users (id, email, password_hash, name) values ($1,$2,$3,$4)', [id, `${id}@test.invalid`, 'x', name]);
  return asUser(id, async (c) => {
    const ws = (await c.query("insert into workspaces (owner_id, name, type) values ($1,'P','personal') returning id", [id])).rows[0].id;
    await c.query("insert into workspace_members values ($1,$2,'owner')", [ws, id]);
    const session = (await c.query("insert into sessions (workspace_id, created_by, title, source, consent_at, consent_version) values ($1,$2,$3,'upload',now(),'1') returning id", [ws, id, `${name} secret`])).rows[0].id;
    return { id, ws, session };
  });
}
before(async () => {
  a = await person('A'); b = await person('B');
  for (const p of [a, b]) {
    await worker.query("insert into segments (session_id, workspace_id, idx, start_s, end_s, text) values ($1,$2,0,0,5,'الـ deployment يوم الخميس')", [p.session, p.ws]);
    await worker.query("insert into tasks (session_id, workspace_id, text, segment_idx) values ($1,$2,'t',0)", [p.session, p.ws]);
  }
});
after(async () => {
  await owner.query('delete from users where id = any($1)', [[a.id, b.id]]);
  await Promise.all([app.end(), worker.end(), owner.end()]);
});

test('unfiltered reads return only my own rows', () => asUser(a.id, async (c) => {
  for (const t of ['sessions', 'segments', 'tasks', 'workspace_members']) {
    const { rows } = await c.query(`select workspace_id from ${t}`);
    assert.ok(rows.length > 0, t);
    assert.ok(rows.every((r) => r.workspace_id === a.ws), `${t} leaked`);
  }
}));
test('asking for another user\'s session by id finds nothing', () => asUser(a.id, async (c) => {
  assert.equal((await c.query('select 1 from sessions where id = $1', [b.session])).rowCount, 0);
}));
test('no signed-in user means no rows', async () => {
  for (const t of ['workspaces', 'sessions', 'segments', 'tasks']) assert.equal((await app.query(`select 1 from ${t}`)).rowCount, 0, t);
});
test('cannot add myself to, or write into, another workspace', async () => {
  await assert.rejects(asUser(a.id, (c) => c.query('insert into workspace_members values ($1,$2)', [b.ws, a.id])), /row-level security/);
  await assert.rejects(asUser(a.id, (c) => c.query("insert into sessions (workspace_id, created_by, title, source, consent_at, consent_version) values ($1,$2,'x','upload',now(),'1')", [b.ws, a.id])), /row-level security/);
});
test('cannot change or delete another user\'s data', () => asUser(a.id, async (c) => {
  assert.equal((await c.query("update tasks set status='done' where workspace_id=$1", [b.ws])).rowCount, 0);
  assert.equal((await c.query('delete from sessions where id=$1', [b.session])).rowCount, 0);
}));
test('cannot move my session into another workspace', async () => {
  await assert.rejects(asUser(a.id, (c) => c.query('update sessions set workspace_id=$1 where id=$2', [b.ws, a.session])));
});
test('identity does not carry over between pooled connections', async () => {
  await asUser(a.id, (c) => c.query('select 1'));
  assert.equal((await app.query('select 1 from sessions')).rowCount, 0);
});
test('a session without consent is rejected', async () => {
  await assert.rejects(asUser(a.id, (c) => c.query("insert into sessions (workspace_id, created_by, title, source, consent_version) values ($1,$2,'x','upload','1')", [a.ws, a.id])), /consent_at/);
});
