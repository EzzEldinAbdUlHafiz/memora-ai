// The checks that stop invented days, numbers and names. The AI is replaced by a stand-in that says whatever a test tells it to.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { after, test } from 'node:test';

let kinds: string[] = [], notes: Record<string, string> = {}, title = 'Notes';
const ai = createServer(async (req, res) => {
  let b = ''; for await (const p of req) b += p;
  const body = JSON.parse(b);
  if (req.url === '/api/embed') return res.end(JSON.stringify({ embeddings: body.input.map(() => [1, 0]) }));
  const said = body.messages.at(-1).content as string, form = body.format?.properties ?? {};
  const key = Object.keys(notes).find((k) => said.split('Line: ').at(-1)!.includes(k));
  const out = form.lines ? { lines: kinds.map((kind, i) => ({ line: i + 1, kind })) } : form.titles ? { titles: [title, title, title] } : { note: key ? notes[key] : '-' };
  res.end(JSON.stringify({ message: { content: JSON.stringify(out) } }));
});
await new Promise<void>((r) => ai.listen(0, '127.0.0.1', r));
process.env.OLLAMA_URL = `http://127.0.0.1:${(ai.address() as AddressInfo).port}`;
const { extractMemory, sentences } = await import('../src/extract.ts');
const { dueIn, dueSpoken, nameSpoken, numbers, lostNot, sameNames, spokenName, unspoken } = await import('../src/spoken.ts');
after(() => ai.close());

test('a day, number or name that was not said is noticed, in either language', () => {
  assert.deepEqual(unspoken('Send it on Friday', 'هيبعتها يوم التلات'), ['Friday']);
  assert.deepEqual(unspoken('Send it on Tuesday', 'هيبعثها يوم الثلاثة'), []);
  assert.deepEqual(unspoken('They want 30,000 pounds', 'طلب عشرين ألف جنيه'), ['30000']);
  assert.deepEqual(unspoken('They want 20,000 pounds', 'طلب عشرين ألف جنيه'), []);
  assert.deepEqual(unspoken('A speech by John Kennedy', 'ask not what your country can do for you'), ['John', 'Kennedy']);
  assert.deepEqual(unspoken('We chose PostgreSQL and Fahd agreed', 'فهد اتفقنا على Postgres SQL'), []);
  assert.ok(numbers('خمستاشر').has(15) && numbers('the 15th').has(15) && numbers('الخامس عشر من يناير').has(15) && !numbers('الخامس عشر').has(10));
  assert.ok(lostNot('We are not going to do TV ads', 'لا، هنعمل إعلانات') && !lostNot('We are not going to do TV ads', 'لا، مش هنعمل إعلانات') && !lostNot('We chose PostgreSQL', 'PostgreSQL'));
  assert.ok(nameSpoken('Sara', 'سارة هتبعت') && nameSpoken('أحمد', 'Ahmed will') && !nameSpoken('Mona', 'سارة هتبعت'));
  assert.deepEqual(sameNames('When is Sara sending the design?', 'سارة هتبعت الـ design'), ['Sara = سارة']);
  assert.equal(spokenName('رنا', 'رانيا، ممكن تجمعي الفلوس'), 'رانيا');
  assert.equal(spokenName('Rania', 'رانيا، ممكن تجمعي الفلوس'), 'Rania');
});
test('due dates are words that were really said, translated by code', () => {
  assert.equal(dueSpoken('يوم الثلاثة الساعة خمسة', 'هيبعثها للعميل يوم الثلاثة الساعة خمسة.', false), 'Tuesday at 5');
  assert.equal(dueSpoken('قبل يوم الأحد', 'تصلحه قبل يوم الأحد؟', false), 'before Sunday');
  assert.equal(dueSpoken('قبل يوم الأحد', 'تصلحه قبل يوم الأحد؟', true), 'قبل يوم الأحد');
  assert.equal(dueSpoken('Friday', 'هيبعتها يوم التلات', false), null);
  assert.equal(dueIn("Sure, I'll do it by next Monday."), 'by next Monday');
  assert.equal(dueIn('We tested it yesterday'), null);
});
test('long speech without punctuation is still split into workable lines', () => {
  const long = Array.from({ length: 60 }, (_, i) => (i % 12 === 11 ? 'وبعدين' : 'كلام')).join(' ');
  assert.ok(sentences([{ idx: 4, text: long }]).length >= 4);
  assert.ok(sentences([{ idx: 4, text: long }]).every((l) => l.idx === 4));
});
test('wording that settles the label is not left to the model', async () => {
  kinds = ['personal', 'fact', 'decision'];
  notes = { 'الدكتور': '- | يوم السبت | Call the doctor', 'الميزانية': 'The budget is not settled', 'لو': 'If he is late I will order' };
  title = 'Doctor and budget';
  const m = await extractMemory([{ idx: 0, text: 'لازم أكلم الدكتور يوم السبت. الميزانية لسه مش محددة. لو اتأخر هطلب.' }], 'en');
  assert.deepEqual([m.tasks.map((t) => [t.text, t.due]), m.open.map((o) => o.text), m.decisions], [[['Call the doctor', 'Saturday']], ['The budget is not settled'], []]);
});
test('invented facts are dropped, and a correction changes the task it follows', async () => {
  kinds = ['task', 'task', 'fact', 'personal', 'decision'];
  notes = { 'النهاردة': 'Mark | النهاردة | Send the presentation', 'لا هيبعتها': 'Mark | يوم التلات | Send it', 'الـ client': 'The client wants dark mode by Friday', 'اتفقنا': 'We agreed to use PostgreSQL' };
  title = 'Kennedy meeting notes';
  const m = await extractMemory([{ idx: 0, text: 'مارك هيبعت الـ presentation النهاردة. لا هيبعتها يوم التلات.' }, { idx: 1, text: 'الـ client عايز dark mode. الجو حر. اتفقنا على Postgres SQL.' }], 'en');
  assert.deepEqual(m.tasks, [{ text: 'Send the presentation', segment: 0, assignee: 'Mark', due: 'Tuesday' }]);
  assert.deepEqual(m.decisions, [{ text: 'We agreed to use PostgreSQL', segment: 1 }]);
  assert.doesNotMatch(m.summary, /Friday/, 'a day nobody said reached the summary');
  assert.doesNotMatch(m.title, /Kennedy/, 'a name nobody said reached the title');
  assert.ok(m.title);
});
