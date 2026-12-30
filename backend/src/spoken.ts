// Plain-code checks that days, numbers and names in the AI's output were really said. No model is involved.
const AR = /[\u0600-\u06FF]/;
export const norm = (t: string) => t.toLowerCase().normalize('NFKC').replace(/[\u064B-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه')
  .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660)).replace(/(\d)[,٬](?=\d{3})/g, '$1');
const word = (p: string) => new RegExp(`(?<![\\p{L}\\p{N}])(?:${p})(?![\\p{L}\\p{N}])`, 'gu');

// Egyptian and standard spellings, plus the ones Whisper produces. Longer phrases come first.
const DAYS: [string, RegExp][] = ([
  ['the day after tomorrow', 'بعد بكر[هاي]|(?:the )?day after tomorrow'], ['tomorrow', '[وفل]?بكر[هاي]|غدا|tomorrow'], ['yesterday', 'امبارح|مبارح|امس|yesterday'],
  ['today', '[وف]?(?:ال)?نهارد[هاي]|اليوم|today'], ['tonight', 'الليله|الليلادي|tonight'],
  ['next week', '[وفل]?ال[اإ]سبوع (?:الجاي|القادم|اللي جاي)|next week'], ['next month', '[وفل]?الشهر (?:الجاي|القادم|اللي جاي)|next month'],
  ['Sunday', '(?:يوم )?(?:ال|لل)احد|يوم (?:ال)?حد|sundays?'], ['Monday', '(?:يوم )?(?:ال|لل)(?:اتنين|اثنين)|mondays?'],
  ['Tuesday', 'يوم ال[تث]لا[تث]ه?|(?:يوم )?(?:ال|لل)?(?:تلات|ثلاثاء|تلاتاء)|tuesdays?'], ['Wednesday', 'يوم الاربعه?|(?:يوم )?(?:ال|لل)اربعا?ء?|wednesdays?'],
  ['Thursday', '(?:يوم )?(?:ال|لل)خميس|thursdays?'], ['Friday', '(?:يوم )?(?:ال|لل)جمعه|fridays?'], ['Saturday', '(?:يوم )?(?:ال|لل)سبت|saturdays?'],
  ...([['January', 'يناير'], ['February', 'فبراير'], ['March', 'مارس'], ['April', 'ابريل'], ['June', 'يونيو|يونيه'], ['July', 'يوليو|يوليه'], ['August', 'اغسطس'], ['September', 'سبتمبر'], ['October', 'اكتوبر'], ['November', 'نوفمبر'], ['December', 'ديسمبر']] as [string, string][])
    .map(([en, ar]) => [en, `${ar}|${en.toLowerCase()}`]),
] as [string, string][]).map(([en, p]) => [en, word(p)]);
const CLOCK: [string, RegExp][] = ([['before', 'قبل(?: ما)?'], ['after', 'بعد'], ['at', 'الساعه'], ['morning', 'الصبح|صباحا'], ['afternoon', 'العصر|بعد الضهر'], ['noon', 'الضهر'], ['evening', 'المسا|مساءا?|بالمسا'], ['night', 'بالليل|ليلا'], ['', 'يوم']] as [string, string][]).map(([en, p]) => [en, word(p)]);
const NUM: [number, RegExp][] = ([...['حادي', 'تاني|ثاني', 'تالت|ثالث', 'رابع', 'خامس', 'سادس', 'سابع', 'تامن|ثامن', 'تاسع'].map((w, i) => [11 + i, `(?:${w}) عشر`] as [number, string]), [2, 'اتنين|اثنين|two'], [3, '[تث]لا[تث]ه?|three'], [4, 'اربعه?|four'], [5, 'خمسه?|five|fifth'], [6, 'سته?|six|sixth'], [7, 'سبعه?|seven|seventh'], [8, '[تث]ماني?ه?|eight|eighth'], [9, 'تسعه?|nine|ninth'], [10, 'عشره?|ten|tenth'],
  [11, 'حداشر|eleven'], [12, 'اتناشر|twelve'], [13, 'تلتاشر|thirteen'], [14, 'اربعتاشر|fourteen'], [15, 'خمستاشر|fifteen|fifteenth'], [16, 'ستاشر|sixteen'], [17, 'سبعتاشر|seventeen'], [18, 'تمنتاشر|eighteen'], [19, 'تسعتاشر|nineteen'],
  [20, 'عشرين|twenty|twentieth'], [30, '[تث]لا[تث]ين|thirty'], [40, 'اربعين|forty'], [50, 'خمسين|fifty'], [60, 'ستين|sixty'], [70, 'سبعين|seventy'], [80, '[تث]مانين|eighty'], [90, 'تسعين|ninety'], [100, 'م[يئا]+ه|hundred']] as [number, string][]).map(([n, p]) => [n, word(`[وب]?(?:ال)?(?:${p})`)]);

const times = (t: string) => { let s = norm(t); const out = new Set<string>(); for (const [en, re] of DAYS) s = s.replace(re, () => { out.add(en); return ' '; }); return out; };
export function numbers(t: string) {
  let s = norm(t).replace(/(\d+)(?:st|nd|rd|th)\b/g, '$1').replace(/(\d+)\s*k\b/g, '$1 الف');
  for (const [n, re] of NUM) s = s.replace(re, ` ${n} `);
  const out = new Set<number>();
  for (const m of s.matchAll(/(\d+(?:\.\d+)?)(\s+(?:الاف|الف|thousand))?/g)) { out.add(+m[1]); if (m[2]) out.add(+m[1] * 1000); }
  out.delete(0); out.delete(1); // "one" is usually not a quantity
  return out;
}

const SOUND: Record<string, string> = Object.fromEntries(Object.entries({ b: 'بپbp', t: 'تثطt', g: 'جغچgj', h: 'حهh', k: 'خقكkqc', d: 'دضذd', r: 'رr', z: 'زظz', s: 'سشصs', f: 'فڤfv', l: 'لl', m: 'مm', n: 'نn' }).flatMap(([k, v]) => [...v].map((c) => [c, k])));
/** Consonants only, so "Fahd" and "فهد" compare equal. */
const sound = (w: string) => [...norm(w).replace(/kh/g, 'k').replace(/sh|ch/g, 's').replace(/gh/g, 'g').replace(/th/g, 't').replace(/ph/g, 'f').replace(/x/g, 'ks')].map((c) => SOUND[c] ?? '').join('').replace(/(.)\1+/g, '$1').replace(/(?<=.)h$/, '');
const heardIn = (context: string) => (context.match(/[\p{L}\p{N}]+/gu) ?? []).flatMap((w) => (AR.test(w) ? [w, w.replace(/^[وفبل](?=\p{L}{3})/u, ''), w.replace(/^(?:و?ال|لل)(?=\p{L}{2})/u, '')] : [w]));
/** The name as it was really said, or null. Across alphabets it is matched by sound; within one, "رنا" is not "رانيا" and is corrected to what was heard. */
export function spokenName(name: string, context: string): string | null {
  const heard = heardIn(context), once = (w: string) => norm(w).replace(/(.)\1+/g, '$1'), joined = once(heardIn(context).join('')); // "Postgres SQL" is PostgreSQL
  const out: string[] = [];
  for (const w of name.match(/[\p{L}\p{N}]+/gu) ?? []) {
    const like = heard.filter((h) => sound(h) === sound(w) && sound(w).length > 1);
    if (heard.some((h) => norm(h) === norm(w)) || (w.length > 4 && joined.includes(once(w))) || sound(w).length < 2 || like.some((h) => AR.test(h) !== AR.test(w))) out.push(w);
    else if (like.length) out.push(like[0]);
    else return null;
  }
  return out.join(' ');
}
const NEGATED = /(?<!\p{L})(?:مش|لن|لم|م\p{L}{2,}ش|not|never|cannot)(?!\p{L})|n['’]t(?!\p{L})/u;
/** True when a sentence says "not" and the answer built on it lost that, apart from an opening "No,". */
export const lostNot = (sentence: string, answer: string) => NEGATED.test(norm(sentence)) && !/(?<!\p{L})(?:مش|مو|لن|لم|ليس|غير|ولا|م\p{L}{2,}ش|ما|not|never|no|without|un\p{L}+|instead|cancel\p{L}*|drop\p{L}*)(?!\p{L})|n['’]t(?!\p{L})/u.test(norm(answer).replace(/^(?:لا|لاء|no)(?!\p{L})/u, ''));
/** Egyptian verbs in the future, such as "هتبعت". Small models read them as already done. */
export const futureVerbs = (t: string) => [...new Set(t.match(/(?<!\p{L})[وف]?ه[يتن]\p{L}{2,}/gu) ?? [])].slice(0, 6);
/** Names in a question that appear in the other alphabet in its passages, such as Sara = سارة. */
export function sameNames(question: string, passages: string): string[] {
  const out = new Set<string>(), heard = heardIn(passages);
  for (const w of question.match(/[\p{L}\p{N}]+/gu) ?? []) {
    if (sound(w).length < 2 || (!AR.test(w) && !/^[A-Z]/.test(w)) || times(w).size) continue;
    const other = heard.find((h) => AR.test(h) !== AR.test(w) && (AR.test(h) || /^[A-Z]/.test(h)) && sound(h) === sound(w));
    if (other) out.add(`${w} = ${other}`);
  }
  return [...out];
}
export const nameSpoken = (name: string, context: string) => spokenName(name, context) === (name.match(/[\p{L}\p{N}]+/gu) ?? []).join(' ');
const COMMON = /^(?:I|AM|PM|OK|EGP|LE|USD|EUR|SAR|AED|English|Arabic|Egypt|Egyptian|Cairo|Personal|Business)$/;
const OPENER = /^(?:The|A|An|Plans?|Planning|Meeting|Notes?|Update|Discussion|Project|Work|Task|Tasks|New|Need|Decision|Personal)$/;
/** Capitalised words inside a sentence. The first word is skipped unless another name follows it. */
function names(t: string, title: boolean) {
  return t.split(/[.!?:]\s+/).flatMap((s) => {
    const w = s.match(/[\p{L}\p{N}][\p{L}\p{N}'’-]*/gu) ?? [];
    return w.filter((x, i) => /^[A-Z]/.test(x) && !COMMON.test(x) && !times(x).size && (i > 0 || (title && !OPENER.test(x)) || (w[1] && /^[A-Z]/.test(w[1]) && !times(w[1]).size && w.length > 2 && !/^(?:The|A|An|In|On|At|For|But|And|When|While|After|Before)$/.test(x))));
  }).map((x) => x.replace(/['’]s?$/, ''));
}
/** What a statement claims that its source never said. Empty means every day, number and name checks out. */
export function unspoken(claim: string, context: string, title = false): string[] {
  const t = times(context), n = numbers(context);
  return [...[...times(claim)].filter((x) => !t.has(x)), ...[...numbers(claim)].filter((x) => !n.has(x)).map(String), ...names(claim, title).filter((x) => !nameSpoken(x, context))];
}

/** A due date must be a phrase that was really said. Common ones are translated here, never by the model. */
export function dueSpoken(due: string | null, context: string, arabic: boolean): string | null {
  if (!due?.trim() || !norm(context).replace(/\s+/g, ' ').includes(norm(due.trim()))) return null;
  const said = due.trim().replace(/[.،,؟?!]+$/, '');
  if (arabic || !AR.test(said)) return said;
  let s = norm(said);
  for (const [en, re] of [...DAYS, ...CLOCK]) s = s.replace(re, ` ${en} `);
  for (const [n, re] of NUM) s = s.replace(re, ` ${n} `);
  s = s.replace(/\s+/g, ' ').trim();
  return AR.test(s) ? said : s;
}
export const withoutDays = (t: string) => t.split(/\s+/).filter((w) => !times(w.replace(/[.،,؟?!]/g, '')).size).join(' ');
/** The phrase in a sentence that says when, such as "قبل يوم الأحد" or "by Friday". Past days are not due dates. */
export function dueIn(sentence: string): string | null {
  const s = norm(sentence).replace(/[.،,؟?!]/g, ' ').replace(/\s+/g, ' ');
  for (const [en, re] of DAYS) {
    if (en === 'yesterday') continue;
    const m = [...s.matchAll(re)][0];
    if (!m) continue;
    const before = s.slice(0, m.index).match(/(?:قبل|بعد|before|after|by|next|on)\s(?:next\s)?$/u)?.[0] ?? '';
    const after = s.slice(m.index + m[0].length).match(/^\s(?:الصبح|بالليل|العصر|الضهر|المسا|morning|night|evening|afternoon|(?:الساعه|at)\s[\p{L}\p{N}]+)/u)?.[0] ?? '';
    // Give back the words as they were written, not the simplified spelling used for matching.
    const raw = [...(before + m[0] + after).trim()].map((c) => ({ ا: '[اأإآ]', ه: '[هة]', ي: '[يى]', ' ': '\\s+' })[c] ?? c).join('[\u064B-\u0652\u0640]*');
    return sentence.match(new RegExp(raw, 'iu'))?.[0] ?? (before + m[0] + after).trim();
  }
  return null;
}
