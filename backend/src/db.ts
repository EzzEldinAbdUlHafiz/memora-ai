import pg from 'pg';

export const app = new pg.Pool({ connectionString: process.env.DATABASE_APP_URL, max: 10 });

/** Runs every query as this user, so PostgreSQL limits it to their own workspaces. */
export async function asUser<T>(userId: string, fn: (c: pg.PoolClient) => Promise<T>, readOnly = false): Promise<T> {
  const c = await app.connect();
  try {
    await c.query(readOnly ? 'begin read only' : 'begin');
    await c.query("select set_config('app.user_id', $1, true)", [userId]);
    const out = await fn(c);
    await c.query('commit');
    return out;
  } catch (e) {
    await c.query('rollback').catch(() => {});
    throw e;
  } finally { c.release(); }
}
