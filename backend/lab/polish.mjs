// Lab: a short sample khutbah, written for this test, through the server's real
// translation into Polish. Costs about a cent; stops at LAB_BUDGET_USD.
//   node --experimental-strip-types polish.mjs
import { translate, translateBatch, summarize, newMeter } from "../src/providers.ts";

const LIMIT = Number(process.env.LAB_BUDGET_USD || 0.1); let spent = 0;
const env = { TRANSLATE_EFFORT: "none", TRANSLATE_API_KEY: process.env.OPENAI_API_KEY, TRANSLATE_BASE_URL: "https://api.openai.com/v1", TRANSLATE_MODEL: "gpt-6-luna", PRICE_IN: 0.1, PRICE_CACHED: 0.01, PRICE_OUT: 0.5 };
const metered = async (job) => { if (spent >= LIMIT) throw new Error(`budget of ${LIMIT} $ reached`); const m = newMeter(); try { return await job(m); } finally { spent += m.usd; } };

// As a phone hears it: no full stops, cut in the middle of sentences.
const HEARD = [
  "الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا ومن سيئات أعمالنا من يهده الله فلا مضل له",
  "ومن يضلل فلا هادي له وأشهد أن لا إله إلا الله وحده لا شريك له وأشهد أن محمدا عبده ورسوله صلى الله عليه وعلى آله وصحبه وسلم تسليما كثيرا",
  "أما بعد فيا عباد الله أوصيكم ونفسي بتقوى الله عز وجل قال الله تعالى يا أيها الذين آمنوا اتقوا الله وقولوا قولا سديدا",
  "يصلح لكم أعمالكم ويغفر لكم ذنوبكم ومن يطع الله ورسوله فقد فاز فوزا عظيما",
  "أيها الإخوة والأخوات حديثنا اليوم عن حق الجار وقد كان النبي صلى الله عليه وسلم يوصي بالجار حتى قال ما زال جبريل يوصيني بالجار",
  "حتى ظننت أنه سيورثه فانظروا كيف عظم الإسلام شأن الجار مسلما كان أو غير مسلم",
  "كم منا يعرف اسم جاره وكم منا سأل عنه حين مرض لا تنتظر أن يبدأ هو بالسلام بل ابدأ أنت",
  "وليس حسن الجوار أن تكف أذاك فقط بل أن تصبر على الأذى أيضا ومن نام شبعان وجاره جائع وهو يعلم فليس إيمانه كاملا",
  "عباد الله إن الصبر ليس ضعفا بل هو قوة قال تعالى يا أيها الذين آمنوا استعينوا بالصبر والصلاة إن الله مع الصابرين",
  "ومن فاتته صلاة الفجر فليقضها حين يستيقظ ولا يؤخرها ومن كان عليه زكاة فليخرجها قبل أن يحول عليها حول آخر",
  "لا تقربوا الربا ولا الغيبة فإن الغيبة تأكل الحسنات كما تأكل النار الحطب",
  "أقول قولي هذا وأستغفر الله لي ولكم فاستغفروه إنه هو الغفور الرحيم",
  "اللهم اغفر للمسلمين والمسلمات الأحياء منهم والأموات اللهم اشف مرضانا وارحم موتانا اللهم انصر المظلومين في كل مكان",
  "ربنا آتنا في الدنيا حسنة وفي الآخرة حسنة وقنا عذاب النار",
  "عباد الله إن الله يأمر بالعدل والإحسان وإيتاء ذي القربى وينهى عن الفحشاء والمنكر والبغي يعظكم لعلكم تذكرون وأقم الصلاة",
];

async function live(target, also) {
  const segs = [], ms = []; let pending = "";
  for (let i = 0; i < HEARD.length; i++) {
    pending = pending ? `${pending} ${HEARD[i]}` : HEARD[i];
    const flush = i === HEARD.length - 1 || pending.length > 600, t = Date.now();
    const r = await metered((m) => translate(env, { pending, context: segs.slice(-3).map((s) => ({ arabic: s.arabic, english: s.english })), target, also, flush, source: "ar" }, m));
    ms.push(Date.now() - t); segs.push(...r.segments); pending = flush ? "" : r.remainder;
  }
  ms.sort((a, b) => a - b);
  console.log(`\n=== ${target}${also ? ` + ${also}` : ""}: ${segs.length} sentences, middle ${ms[ms.length >> 1]} ms, slowest ${ms.at(-1)} ms`);
  for (const s of segs) console.log(`${s.isQuran ? "[Quran] " : ""}${s.arabic}\n  ${s.english}${s.other ? `\n  ${s.other}` : ""}`);
  return segs;
}
try {
  const said = await live("en", "pl");
  console.log("\n=== afterwards, eight at a time"); for (let i = 0; i < said.length; i += 8) for (const t of await metered((m) => translateBatch(env, said.slice(i, i + 8), "pl", m))) console.log(" ", t);
  for (let i = 0; i < 3; i++) console.log("\n=== summary\n", JSON.stringify(await metered((m) => summarize(env, said, "pl", m)), null, 1));
} catch (e) { console.log("STOPPED:", String(e.message).slice(0, 200)); process.exitCode = 1; }
finally { console.log(`spent ${spent.toFixed(4)} $ of ${LIMIT} $`); }
