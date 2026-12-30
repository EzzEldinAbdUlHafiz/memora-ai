import { createHash, randomBytes, randomUUID, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';
import { app, asUser } from './db.ts';

const kdf = promisify(scrypt) as (p: string, s: Buffer, n: number) => Promise<Buffer>;
export const sha256 = (s: string) => createHash('sha256').update(s).digest();
export const newToken = () => randomBytes(32).toString('base64url');

async function hash(password: string) {
  const salt = randomBytes(16);
  return `${salt.toString('hex')}:${(await kdf(password, salt, 64)).toString('hex')}`;
}
// Used for unknown emails too, so response time does not reveal who has an account.
const dummy = hash(newToken());
async function matches(password: string, stored: string) {
  const [salt, key] = stored.split(':');
  return timingSafeEqual(await kdf(password, Buffer.from(salt, 'hex'), 64), Buffer.from(key, 'hex'));
}

/** Creates the account with separate Personal and Business workspaces. */
export async function register(email: string, password: string, name: string): Promise<string | null> {
  const id = randomUUID();
  const passwordHash = await hash(password);
  try {
    await asUser(id, async (c) => {
      await c.query('insert into users (id, email, password_hash, name) values ($1,$2,$3,$4)', [id, email.trim().toLowerCase(), passwordHash, name.trim()]);
      for (const [label, type] of [['Personal', 'personal'], ['Business', 'business']]) {
        const ws = randomUUID();
        await c.query('insert into workspaces (id, owner_id, name, type) values ($1,$2,$3,$4)', [ws, id, label, type]);
        await c.query("insert into workspace_members (workspace_id, user_id, role) values ($1,$2,'owner')", [ws, id]);
      }
    });
    return id;
  } catch (e) {
    if ((e as { code?: string }).code === '23505') return null;
    throw e;
  }
}
export async function checkPassword(email: string, password: string): Promise<string | null> {
  const { rows } = await app.query('select id, password_hash from users where email = $1', [email.trim().toLowerCase()]);
  const ok = await matches(password, rows[0]?.password_hash ?? (await dummy));
  return ok && rows[0] ? rows[0].id : null;
}
export async function issueLogin(userId: string) {
  const token = newToken();
  await app.query("insert into login_tokens (token_hash, user_id, expires_at) values ($1,$2, now() + interval '30 days')", [sha256(token), userId]);
  return token;
}
export async function userFromLogin(token: string): Promise<string | null> {
  const { rows } = await app.query('select user_id from login_tokens where token_hash = $1 and expires_at > now()', [sha256(token)]);
  return rows[0]?.user_id ?? null;
}
export const revokeLogin = (token: string) => app.query('delete from login_tokens where token_hash = $1', [sha256(token)]);
