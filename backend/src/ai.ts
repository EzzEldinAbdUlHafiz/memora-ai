import { openAsBlob } from 'node:fs';

const OLLAMA = process.env.OLLAMA_URL ?? 'http://127.0.0.1:11434';
const WHISPER = process.env.WHISPER_URL ?? 'http://127.0.0.1:8090';
const LLM = process.env.LLM_MODEL ?? 'qwen3:4b-instruct';
const EMBED = process.env.EMBED_MODEL ?? 'embeddinggemma';

export type Segment = { start: number; end: number; text: string };

async function call<T>(url: string, body: unknown, minutes: number): Promise<T> {
  const raw = body instanceof Blob;
  const r = await fetch(url, { method: 'POST', body: raw ? body : JSON.stringify(body), headers: { 'content-type': raw ? 'application/octet-stream' : 'application/json' }, signal: AbortSignal.timeout(minutes * 60_000) });
  if (!r.ok) throw new Error(`${new URL(url).pathname} returned ${r.status}: ${(await r.text()).slice(0, 200)}`);
  return r.json() as Promise<T>;
}
export async function transcribe(path: string) {
  // The GPU has 4 GB, so the language model is unloaded before speech recognition starts.
  await call(`${OLLAMA}/api/generate`, { model: LLM, keep_alive: 0 }, 1).catch(() => {});
  return call<{ language: string; duration: number; segments: Segment[] }>(`${WHISPER}/transcribe`, await openAsBlob(path), 60);
}
/** Returns JSON constrained to the schema. Temperature 0 keeps answers close to the source. */
export async function structured<T>(system: string, user: string, schema: object): Promise<T> {
  const r = await call<{ message: { content: string } }>(`${OLLAMA}/api/chat`, {
    model: LLM, stream: false, think: false, format: schema, keep_alive: '30m',
    // 4096 keeps the model on a 4 GB graphics card. Every call uses the same size, because changing it reloads the model.
    options: { temperature: 0, num_ctx: 4096 },
    messages: [{ role: 'system', content: system }, { role: 'user', content: user }],
  }, 10);
  return JSON.parse(r.message.content) as T;
}
export async function embed(texts: string[], kind: 'query' | 'document'): Promise<string[]> {
  // Runs on the CPU, so searching never pushes the language model off the GPU.
  const input = texts.map((t) => (kind === 'query' ? `task: search result | query: ${t}` : `title: none | text: ${t}`));
  const r = await call<{ embeddings: number[][] }>(`${OLLAMA}/api/embed`, { model: EMBED, input, keep_alive: '24h', options: { num_gpu: 0 } }, 5);
  return r.embeddings.map((v) => `[${v.join(',')}]`);
}
/** The text closest in meaning to the question. */
export async function nearest(q: string, texts: string[]): Promise<string> {
  const [a, ...rest] = (await Promise.all([embed([q], 'query'), embed(texts, 'document')])).flat().map((v) => JSON.parse(v) as number[]);
  const score = rest.map((v) => v.reduce((sum, x, i) => sum + x * a[i], 0)); // these vectors all have length 1
  return texts[score.indexOf(Math.max(...score))];
}
