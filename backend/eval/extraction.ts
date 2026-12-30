// Scores title, summary, tasks and decisions on conversations with known answers, using the real local models. Nothing is stored.
import { readFileSync } from 'node:fs';
import { extractMemory } from '../src/extract.ts';
import { cases, type Case } from './cases.ts';

const extra = process.env.EXTRA_CASES; // private recordings stay outside the repository
const re = (v: any): any => (Array.isArray(v) ? v.map(re) : typeof v === 'string' ? new RegExp(v, 'i') : v);
if (extra) for (const c of JSON.parse(readFileSync(extra, 'utf8'))) cases.push({ ...c, tasks: re(c.tasks), decisions: re(c.decisions), open: re(c.open), summary: re(c.summary), never: re(c.never), may: re(c.may) });
const only = process.argv[2];
const score = { found: 0, expected: 0, wrong: 0 }, held = { ...score };
for (const c of cases.filter((c: Case) => !only || c.name.includes(only))) {
  const t0 = Date.now(), m = await extractMemory(c.rows.map((text, idx) => ({ idx, text })), c.setting), bad: string[] = [];
  const hit = (ok: boolean, what: string) => { for (const s of c.held ? [score, held] : [score]) { s.expected++; s.found += +ok; } if (!ok) bad.push(`missing ${what}`); };
  const wrong = (what: string) => { for (const s of c.held ? [score, held] : [score]) s.wrong++; bad.push(`WRONG ${what}`); };
  const left = [...m.tasks];
  for (const [who, what, due] of c.tasks) {
    const i = left.findIndex((t) => what.test(t.text) && (!who || who.test(`${t.assignee} ${t.text}`))), t = i < 0 ? null : left.splice(i, 1)[0];
    hit(!!t, `task ${what}`);
    if (t && due) hit(due.test(`${t.due}`), `due ${due} (got ${t.due})`);
  }
  for (const t of left) if (!c.may?.test(t.text)) wrong(`task: ${t.text}`);
  for (const [want, got, name] of [[c.decisions, m.decisions, 'decision'], [c.open, m.open, 'open question']] as const) {
    const rest = [...got];
    for (const w of want) { const i = rest.findIndex((x) => w.test(x.text)); hit(i >= 0, `${name} ${w}`); if (i >= 0) rest.splice(i, 1); }
    for (const x of rest) wrong(`${name}: ${x.text}`);
  }
  for (const s of c.summary) hit(s.test(m.summary), `summary ${s}`);
  hit(!!m.title, 'title');
  const all = [m.title, m.summary, ...m.tasks.map((t) => `${t.text} ${t.due}`), ...m.decisions.map((d) => d.text), ...m.open.map((d) => d.text)].join(' | ');
  if (c.never?.test(all)) wrong(`says "${all.match(c.never)![0]}"`);
  console.log(`\n# ${c.name} (${((Date.now() - t0) / 1000).toFixed(1)}s)\n  title    ${m.title}\n  summary  ${m.summary}`);
  for (const t of m.tasks) console.log(`  task     ${t.text} | ${t.assignee} | ${t.due}`);
  for (const d of m.decisions) console.log(`  decided  ${d.text}`);
  for (const d of m.open) console.log(`  open     ${d.text}`);
  console.log(bad.length ? bad.map((b) => `  >> ${b}`).join('\n') : '  all correct');
}
console.log(`\nALL: ${score.found}/${score.expected} found, ${score.wrong} wrong. HELD-OUT: ${held.found}/${held.expected} found, ${held.wrong} wrong.`);
