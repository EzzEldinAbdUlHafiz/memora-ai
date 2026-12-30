// Runs the real local models on written conversations and checks extraction, answers and refusals.
import { randomUUID } from 'node:crypto';
import { register } from '../src/auth.ts';
import { app, asUser } from '../src/db.ts';
import { answerFrom, fetchSession, search } from '../src/memory.ts';
import { db, runOnce } from '../src/worker.ts';

const sessions = [
  ['صباح الخير يا جماعة، خلينا نبدأ بالـ release الجديد. احنا محتاجين نخلص الـ deployment قبل يوم الخميس.', 'تمام، أنا شايف إن الـ staging شغال كويس بس لسه فيه bug في الـ login على الـ iPhone.',
    'أحمد، ممكن تمسك الـ database migration؟ آه أكيد، هخلصها بكرة الصبح.', 'طيب اتفقنا إننا هنستخدم PostgreSQL ومش هنروح لـ MongoDB خلاص.', 'سارة هتبعت الـ design النهائي للعميل يوم الأحد.', 'بالنسبة للميزانية لسه مقررناش حاجة، هنتكلم فيها الاجتماع الجاي.'],
  ["Let's talk about the marketing campaign. We decided to launch it on the fifteenth of January.", 'Mona will prepare the social media calendar by next Monday.', 'والـ influencer اللي كلمناه طلب عشرين ألف جنيه، وده كتير علينا.', 'We are not going to do TV ads this quarter.'],
];
// null: must refuse. 'undecided': must refuse, or say it was not settled, but never give a figure.
const questions: [string, RegExp | null | 'undecided'][] = [
  ['مين مسؤول عن الـ database migration؟', /أحمد|ahmed/i], ['What database did we choose?', /postgres/i], ['امتى هنطلق الحملة التسويقية؟', /15|١٥|خمستاشر|fifteen|خامس عشر/i],
  ['What does Mona have to do?', /calendar|social/i], ['الـ influencer طلب كام؟', /عشرين|20|٢٠/], ['When is Sara sending the design?', /^(?!.*\bsent\b).*(?:sunday|الأحد)/i],
  ['What does Ahmed have to do?', /migration/i], ['When do we launch the campaign?', /15|fifteen|january/i], ['هنعمل إعلانات تلفزيون؟', /مش|not|لن/i], ['منى هتعمل إيه؟', /calendar|social|تواصل|جدول/i], ['Are we using MongoDB?', /no\b.*(?:not|won't|postgres)/i], ['هننزل إعلانات في التلفزيون الربع ده؟', /مش|not|لن/i], ['Did we decide the budget?', 'undecided'], ['Has Sara sent the design yet?', /no\b|not|will|sunday/i],
  ['الميزانية اتحددت بكام؟', 'undecided'], ['What is our office address?', null], ['مين هيسافر دبي؟', null], ['What is Mona\'s phone number?', null], ['How much does the hosting cost?', null],
];
const user = (await register(`${randomUUID()}@eval.invalid`, randomUUID(), 'Eval'))!;
let failed = 0;
try {
  const ids: string[] = [];
  for (const lines of sessions) {
    const id = await asUser(user, async (c) => (await c.query("insert into sessions (workspace_id, created_by, title, source, stage, consent_at, consent_version) select id, $1, 'x', 'upload', 'embed', now(), '1' from workspaces where type = 'business' returning id", [user])).rows[0].id as string);
    for (const [i, t] of lines.entries()) await db.query('insert into segments (session_id, workspace_id, idx, start_s, end_s, text) select id, workspace_id, $2, $3, $4, $5 from sessions where id = $1', [id, i, i * 8, i * 8 + 8, t]);
    const t0 = Date.now(); await runOnce(); const s = await asUser(user, (c) => fetchSession(c, id));
    console.log(`\n# ${s.title}  (${s.status} ${s.error ?? ''} ${((Date.now() - t0) / 1000).toFixed(1)}s)\n${s.summary}`);
    for (const d of s.decisions) console.log(`  decision [${d.segment}] ${d.text}`);
    for (const k of s.tasks) console.log(`  task     [${k.segment}] ${k.text} | ${k.assignee} | ${k.due_text}`);
    ids.push(id);
  }
  console.log();
  for (const [q, want] of questions) {
    const t0 = Date.now(); const a = await answerFrom(q, await asUser(user, (c) => search(c, q, null, 8)));
    const pass = want === 'undecided' ? !a.found || (!/[\d٠-٩]|ألف|مليون/.test(a.answer) && a.sources.some((x) => x.text.includes('لسه مقررناش'))) : want ? a.found && want.test(a.answer) : !a.found;
    failed += +!pass;
    console.log(`${pass ? 'PASS' : 'FAIL'} ${((Date.now() - t0) / 1000).toFixed(1)}s  ${q}\n       ${a.answer}  ${a.sources.map((x) => `[${x.text.slice(0, 45)}]`).join(' ')}`);
  }
  console.log(`\n${questions.length - failed}/${questions.length} questions correct`);
} finally { await app.query('delete from users where id = $1', [user]); await Promise.all([app.end(), db.end()]); }
