import { createHash } from 'node:crypto';
import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { checkPassword, newToken, sha256 } from './auth.ts';
import { app as pool } from './db.ts';

export const baseUrl = () => (process.env.PUBLIC_URL ?? `http://127.0.0.1:${process.env.PORT ?? 8080}`).replace(/\/$/, '');
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const loopback = (u: URL) => u.protocol === 'http:' && ['127.0.0.1', 'localhost', '[::1]'].includes(u.hostname);
const redirectUri = z.url().max(500).refine((s) => { const u = new URL(s); return !u.hash && (u.protocol === 'https:' || loopback(u)); }, 'must be https, or http on this computer');

/** Exact match, except that desktop apps on this computer may use any port. */
function allowed(registered: string[], uri: string) {
  if (registered.includes(uri)) return true;
  const u = new URL(uri);
  return loopback(u) && registered.some((r) => { const x = new URL(r); return loopback(x) && x.hostname === u.hostname && x.pathname === u.pathname && x.search === u.search; });
}
const request = z.object({
  response_type: z.literal('code'), client_id: z.uuid(), redirect_uri: redirectUri,
  code_challenge: z.string().regex(/^[\w-]{43}$/), code_challenge_method: z.literal('S256'),
  state: z.string().max(1000).optional(), scope: z.string().max(200).optional(), resource: z.string().max(500).optional(),
});

function page(client: string, target: string, fields: Record<string, string>, error = '') {
  const hidden = Object.entries(fields).map(([k, v]) => `<input type="hidden" name="${k}" value="${esc(v)}">`).join('');
  return `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Connect to MEMORA AI</title>
<style>:root{color-scheme:light dark}body{font:16px/1.5 system-ui;max-width:24rem;margin:10vh auto;padding:0 16px}h1{font-size:1.4rem}label{display:block;margin:1rem 0 .25rem}input{width:100%;box-sizing:border-box;padding:.7rem;font:inherit;border:1px solid #888;border-radius:8px}button{width:100%;margin-top:1.25rem;padding:.8rem;font:inherit;font-weight:600;border:0;border-radius:8px;background:#3730a3;color:#fff}.e{color:#c0262d}</style>
<h1>Connect ${esc(client)} to MEMORA AI</h1><p>It will be able to <b>read</b> the summaries, tasks and transcripts in your workspaces. It cannot change or delete anything.</p>
<p>You will be sent back to <b>${esc(new URL(target).host)}</b>. Only continue if you started this.</p>${error && `<p class="e" role="alert">${esc(error)}</p>`}
<form method="post" action="/oauth/authorize">${hidden}<label for="e">Email</label><input id="e" name="email" type="email" autocomplete="username" required><label for="p">Password</label><input id="p" name="password" type="password" autocomplete="current-password" required><button>Sign in and allow</button></form></html>`;
}

export async function oauthRoutes(f: FastifyInstance) {
  f.addContentTypeParser('application/x-www-form-urlencoded', { parseAs: 'string' }, (_r, body, done) => done(null, Object.fromEntries(new URLSearchParams(body as string))));
  const limit = (max: number) => ({ config: { rateLimit: { max, timeWindow: '1 minute' } } });

  const resource = async () => ({ resource: `${baseUrl()}/mcp`, authorization_servers: [baseUrl()], scopes_supported: ['memory:read'], bearer_methods_supported: ['header'] });
  f.get('/.well-known/oauth-protected-resource', resource);
  f.get('/.well-known/oauth-protected-resource/mcp', resource);
  f.get('/.well-known/oauth-authorization-server', async () => ({
    issuer: baseUrl(), authorization_endpoint: `${baseUrl()}/oauth/authorize`, token_endpoint: `${baseUrl()}/oauth/token`, registration_endpoint: `${baseUrl()}/oauth/register`,
    response_types_supported: ['code'], grant_types_supported: ['authorization_code', 'refresh_token'], code_challenge_methods_supported: ['S256'],
    token_endpoint_auth_methods_supported: ['none'], scopes_supported: ['memory:read'],
  }));
  f.post('/oauth/register', limit(10), async (req, reply) => {
    const b = z.object({ client_name: z.string().trim().min(1).max(80).default('An AI assistant'), redirect_uris: z.array(redirectUri).min(1).max(10) }).parse(req.body);
    const { rows } = await pool.query('insert into oauth_clients (name, redirect_uris) values ($1,$2) returning id', [b.client_name, b.redirect_uris]);
    return reply.code(201).send({ client_id: rows[0].id, client_name: b.client_name, redirect_uris: b.redirect_uris, grant_types: ['authorization_code', 'refresh_token'], response_types: ['code'], token_endpoint_auth_method: 'none' });
  });

  async function check(input: unknown) {
    const q = request.parse(input);
    const c = (await pool.query('select name, redirect_uris from oauth_clients where id = $1', [q.client_id])).rows[0];
    // Never redirect to an address the client did not register.
    if (!c || !allowed(c.redirect_uris, q.redirect_uri)) throw Object.assign(new Error('This connection request is not valid. Start again from your AI assistant.'), { statusCode: 400 });
    return { q, name: c.name as string };
  }
  const headers = (target: string) => ({
    'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'referrer-policy': 'no-referrer', 'x-frame-options': 'DENY',
    'content-security-policy': `default-src 'none'; style-src 'unsafe-inline'; form-action 'self' ${new URL(target).origin}; frame-ancestors 'none'; base-uri 'none'`,
  });
  f.get('/oauth/authorize', async (req, reply) => {
    const { q, name } = await check(req.query);
    return reply.headers(headers(q.redirect_uri)).send(page(name, q.redirect_uri, q as Record<string, string>));
  });
  // The password is required every time, so no cookie exists for another site to abuse.
  f.post('/oauth/authorize', limit(10), async (req, reply) => {
    const { q, name } = await check(req.body);
    const login = z.object({ email: z.string().max(200), password: z.string().max(200) }).parse(req.body);
    const user = await checkPassword(login.email, login.password);
    if (!user) return reply.code(401).headers(headers(q.redirect_uri)).send(page(name, q.redirect_uri, q as Record<string, string>, 'Wrong email or password.'));
    const code = newToken();
    await pool.query("insert into oauth_codes values ($1,$2,$3,$4,$5, now() + interval '5 minutes')", [sha256(code), q.client_id, user, q.redirect_uri, q.code_challenge]);
    const to = new URL(q.redirect_uri);
    to.searchParams.set('code', code);
    if (q.state) to.searchParams.set('state', q.state);
    return reply.header('cache-control', 'no-store').redirect(to.href, 303);
  });

  f.post('/oauth/token', limit(60), async (req, reply) => {
    reply.header('cache-control', 'no-store');
    const bad = (error: string) => reply.code(400).send({ error });
    const p = z.discriminatedUnion('grant_type', [
      z.object({ grant_type: z.literal('authorization_code'), code: z.string().max(200), client_id: z.uuid(), redirect_uri: z.string().max(500), code_verifier: z.string().min(43).max(128) }),
      z.object({ grant_type: z.literal('refresh_token'), refresh_token: z.string().max(200), client_id: z.uuid() }),
    ]).safeParse(req.body);
    if (!p.success) return bad('invalid_request');
    const access = newToken(), refresh = newToken();
    if (p.data.grant_type === 'authorization_code') {
      // Deleting on read makes each code single-use.
      const c = (await pool.query('delete from oauth_codes where code_hash = $1 returning *, expires_at > now() fresh', [sha256(p.data.code)])).rows[0];
      const challenge = createHash('sha256').update(p.data.code_verifier).digest('base64url');
      if (!c?.fresh || c.client_id !== p.data.client_id || c.redirect_uri !== p.data.redirect_uri || c.challenge !== challenge) return bad('invalid_grant');
      await pool.query("insert into mcp_connections (client_id, user_id, access_hash, refresh_hash, access_expires_at, refresh_expires_at) values ($1,$2,$3,$4, now() + interval '1 hour', now() + interval '60 days')", [c.client_id, c.user_id, sha256(access), sha256(refresh)]);
    } else {
      const { rowCount } = await pool.query("update mcp_connections set access_hash = $3, refresh_hash = $4, access_expires_at = now() + interval '1 hour', refresh_expires_at = now() + interval '60 days' where refresh_hash = $1 and client_id = $2 and refresh_expires_at > now()", [sha256(p.data.refresh_token), p.data.client_id, sha256(access), sha256(refresh)]);
      if (!rowCount) return bad('invalid_grant');
    }
    return { access_token: access, token_type: 'Bearer', expires_in: 3600, refresh_token: refresh, scope: 'memory:read' };
  });
}
