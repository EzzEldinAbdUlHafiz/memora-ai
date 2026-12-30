import { createWriteStream } from 'node:fs';
import { mkdir, rm } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import { extname, join, resolve } from 'node:path';
import { pipeline } from 'node:stream/promises';
import multipart from '@fastify/multipart';
import rateLimit from '@fastify/rate-limit';
import Fastify, { type FastifyReply, type FastifyRequest } from 'fastify';
import { z } from 'zod';
import * as auth from './auth.ts';
import { app as pool, asUser } from './db.ts';
import * as memory from './memory.ts';
import { mcpRoutes } from './mcp.ts';
import { oauthRoutes } from './oauth.ts';

const AUDIO_DIR = resolve(process.env.AUDIO_DIR ?? '../data/audio');
const AUDIO_TYPES = new Set(['.m4a', '.mp3', '.wav', '.aac', '.ogg', '.opus', '.flac', '.webm', '.mp4', '.3gp', '.amr']);
const id = z.uuid();
const bool = z.enum(['true', 'false']).transform((v) => v === 'true');

declare module 'fastify' { interface FastifyRequest { userId: string } }

export async function build() {
  const f = Fastify({ logger: process.env.NODE_ENV === 'test' ? false : { redact: ['req.headers.authorization'] }, bodyLimit: 256 * 1024 });
  await mkdir(AUDIO_DIR, { recursive: true });
  // Signed-in people are counted separately, so a team on one Wi-Fi does not block itself.
  // Sign-in routes are always counted by address, so a made-up token cannot dodge the limit.
  // zrok appends "<visitor>, <its own proxy>" to x-forwarded-for, so only the last two entries can be trusted:
  // anything before them was sent by the visitor.
  await f.register(rateLimit, { max: 300, timeWindow: '1 minute', keyGenerator: (req) => {
    const ip = String(req.headers['x-forwarded-for'] ?? '').split(',').at(-2)?.trim() || req.ip;
    const token = /^\/(auth|oauth)\//.test(req.url) ? undefined : req.headers.authorization;
    return token ? auth.sha256(token).toString('hex') : ip;
  } });
  await f.register(multipart, { limits: { fileSize: 500 * 1024 * 1024, files: 1, fields: 10 } });
  f.setErrorHandler((e: Error & { statusCode?: number }, req, reply) => {
    if (e instanceof z.ZodError) return reply.code(400).send({ error: e.issues.map((i) => `${i.path.join('.') || 'request'}: ${i.message}`).join('; ') });
    const code = e.statusCode ?? 500;
    if (code >= 500) req.log.error(e);
    return reply.code(code).send({ error: code >= 500 ? 'Something went wrong. Please try again.' : e.message });
  });

  f.decorateRequest('userId', '');
  const bearer = (r: FastifyRequest) => r.headers.authorization?.match(/^Bearer (.+)$/)?.[1];
  const signedIn = async (req: FastifyRequest, reply: FastifyReply) => {
    const token = bearer(req);
    const user = token && (await auth.userFromLogin(token));
    if (!user) return reply.code(401).send({ error: 'Please sign in.' });
    req.userId = user;
  };
  const slow = { config: { rateLimit: { max: 30, timeWindow: '1 minute' } } };

  f.get('/health', async () => { await pool.query('select 1'); return { ok: true }; });
  f.post('/auth/register', slow, async (req, reply) => {
    const b = z.object({ email: z.email().max(200), password: z.string().min(10).max(200), name: z.string().trim().min(1).max(80) }).parse(req.body);
    const user = await auth.register(b.email, b.password, b.name);
    if (!user) return reply.code(409).send({ error: 'An account with this email already exists.' });
    return reply.code(201).send({ token: await auth.issueLogin(user) });
  });
  f.post('/auth/login', slow, async (req, reply) => {
    const b = z.object({ email: z.string().max(200), password: z.string().max(200) }).parse(req.body);
    const user = await auth.checkPassword(b.email, b.password);
    return user ? { token: await auth.issueLogin(user) } : reply.code(401).send({ error: 'Wrong email or password.' });
  });

  await f.register(oauthRoutes);
  await f.register(mcpRoutes);
  await f.register(async (s) => {
    s.addHook('onRequest', signedIn);
    s.post('/auth/logout', async (req, reply) => { await auth.revokeLogin(bearer(req)!); return reply.code(204).send(); });
    s.get('/me', async (req) => asUser(req.userId, async (c) => ({
      ...(await c.query('select id, email, name, summary_language from users where id = $1', [req.userId])).rows[0],
      workspaces: (await c.query('select id, name, type from workspaces order by type desc, created_at')).rows,
    })));
    s.patch('/me', async (req) => {
      const b = z.object({ summary_language: z.enum(['auto', 'ar', 'en']) }).parse(req.body);
      await pool.query('update users set summary_language = $2 where id = $1', [req.userId, b.summary_language]);
      return { ok: true };
    });
    s.delete('/me', async (req, reply) => {
      const files = await asUser(req.userId, async (c) => {
        const { rows } = await c.query('select s.audio_path from sessions s join workspaces w on w.id = s.workspace_id where s.audio_path is not null and (w.owner_id = $1 or s.created_by = $1)', [req.userId]);
        await c.query('delete from users where id = $1', [req.userId]);
        return rows;
      });
      await Promise.all(files.map((r) => rm(r.audio_path, { force: true })));
      return reply.code(204).send();
    });

    s.get('/connections', async (req) => (await pool.query(`select m.id, c.name, m.created_at from mcp_connections m join oauth_clients c on c.id = m.client_id
      where m.user_id = $1 and m.refresh_expires_at > now() order by m.created_at desc`, [req.userId])).rows);
    s.delete('/connections/:id', async (req, reply) => {
      const p = z.object({ id }).parse(req.params);
      const { rowCount } = await pool.query('delete from mcp_connections where id = $1 and user_id = $2', [p.id, req.userId]);
      return rowCount ? reply.code(204).send() : reply.code(404).send({ error: 'Connection not found.' });
    });

    // The form fields must come before the audio file.
    s.post('/sessions', async (req, reply) => {
      const file = await req.file();
      if (!file) return reply.code(400).send({ error: 'Attach an audio file.' });
      const field = Object.fromEntries(Object.entries(file.fields).flatMap(([k, v]) => (v && !Array.isArray(v) && v.type === 'field' ? [[k, v.value]] : [])));
      const b = z.object({
        workspace_id: id, source: z.enum(['recording', 'upload']), title: z.string().trim().max(120).default(''),
        consent: z.literal('true', { error: 'Everyone recorded must have agreed before this can be processed.' }),
        consent_version: z.string().min(1).max(20), keep_audio: bool.default(false), recorded_at: z.iso.datetime({ offset: true }).optional(),
      }).parse(field);
      const ext = extname(file.filename).toLowerCase();
      if (!AUDIO_TYPES.has(ext)) return reply.code(415).send({ error: 'This file type is not supported.' });
      const allowed = await asUser(req.userId, async (c) => (await c.query('select 1 from workspaces where id = $1', [b.workspace_id])).rowCount);
      if (!allowed) return reply.code(404).send({ error: 'Workspace not found.' });
      const path = join(AUDIO_DIR, randomUUID() + ext);
      try {
        await pipeline(file.file, createWriteStream(path, { mode: 0o600 }));
        if (file.file.truncated) { await rm(path, { force: true }); return reply.code(413).send({ error: 'This recording is larger than 500 MB.' }); }
        const row = await asUser(req.userId, async (c) => (await c.query(`
          insert into sessions (workspace_id, created_by, title, source, recorded_at, consent_at, consent_version, keep_audio, audio_path)
          values ($1,$2,$3,$4,coalesce($5::timestamptz, now()),now(),$6,$7,$8) returning id, status`,
          [b.workspace_id, req.userId, b.title || 'New recording', b.source, b.recorded_at ?? null, b.consent_version, b.keep_audio, path])).rows[0]);
        return reply.code(201).send(row);
      } catch (e) { await rm(path, { force: true }); throw e; }
    });
    const scope = z.object({ workspace_id: id.nullish().transform((v) => v ?? null), q: z.string().max(500).optional() });
    s.get('/sessions', async (req) => {
      const { workspace_id } = scope.parse(req.query);
      return asUser(req.userId, async (c) => (await c.query(`select id, workspace_id, title, source, recorded_at, duration_s, status, stage, error, summary, audio_deleted_at
        from sessions where $1::uuid is null or workspace_id = $1 order by recorded_at desc limit 200`, [workspace_id])).rows);
    });
    const params = z.object({ id });
    s.get('/sessions/:id', async (req, reply) => {
      const p = params.parse(req.params);
      return (await asUser(req.userId, (c) => memory.fetchSession(c, p.id))) ?? reply.code(404).send({ error: 'Session not found.' });
    });
    s.post('/sessions/:id/retry', async (req, reply) => {
      const p = params.parse(req.params);
      const n = await asUser(req.userId, async (c) => (await c.query("update sessions set status = 'queued', attempts = 0, error = null where id = $1 and status = 'failed'", [p.id])).rowCount);
      return n ? { ok: true } : reply.code(404).send({ error: 'Nothing to retry.' });
    });
    s.delete('/sessions/:id', async (req, reply) => {
      const p = params.parse(req.params);
      const row = await asUser(req.userId, async (c) => (await c.query('delete from sessions where id = $1 returning audio_path', [p.id])).rows[0]);
      if (!row) return reply.code(404).send({ error: 'Session not found.' });
      if (row.audio_path) await rm(row.audio_path, { force: true });
      return reply.code(204).send();
    });
    s.get('/search', async (req) => {
      const b = scope.parse(req.query);
      return asUser(req.userId, (c) => memory.search(c, b.q ?? '', b.workspace_id, 20));
    });
    s.post('/ask', { config: { rateLimit: { max: 20, timeWindow: '1 minute' } } }, async (req) => {
      const b = scope.extend({ q: z.string().trim().min(1).max(500) }).parse(req.body);
      const hits = await asUser(req.userId, (c) => memory.search(c, b.q, b.workspace_id, 8));
      return memory.answerFrom(b.q, hits);
    });
    s.get('/suggestions', async (req) => {
      const b = scope.parse(req.query);
      return asUser(req.userId, (c) => memory.suggestions(c, b.workspace_id));
    });
    s.post('/suggestions/:kind/:id/dismiss', async (req, reply) => {
      const p = z.object({ kind: z.enum(['task', 'undecided']), id }).parse(req.params);
      const n = await asUser(req.userId, async (c) => (await c.query(p.kind === 'task'
        ? "update tasks set snoozed_until = now() + interval '3 days' where id = $1" : 'update open_questions set dismissed_at = now() where id = $1', [p.id])).rowCount);
      return n ? reply.code(204).send() : reply.code(404).send({ error: 'Suggestion not found.' });
    });
    s.get('/tasks', async (req) => {
      const b = scope.extend({ status: z.enum(['open', 'done']).optional() }).parse(req.query);
      return asUser(req.userId, (c) => memory.todoSearch(c, b.q, b.workspace_id, b.status ?? null, 200));
    });
    s.patch('/tasks/:id', async (req, reply) => {
      const p = params.parse(req.params);
      const b = z.object({ status: z.enum(['open', 'done']) }).parse(req.body);
      const n = await asUser(req.userId, async (c) => (await c.query('update tasks set status = $2 where id = $1', [p.id, b.status])).rowCount);
      return n ? { ok: true } : reply.code(404).send({ error: 'Task not found.' });
    });
  });
  return f;
}
if (import.meta.main) {
  const f = await build();
  await f.listen({ host: process.env.HOST ?? '127.0.0.1', port: Number(process.env.PORT ?? 8080) });
}
