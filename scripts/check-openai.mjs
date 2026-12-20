// Lists OpenAI models available to the key and tries translation candidates
// with the real prompt, printing latency and output. Key from OPENAI_API_KEY.
import { systemPrompt } from "../backend/src/providers.ts";
const key = process.env.OPENAI_API_KEY;
const H = { authorization: `Bearer ${key}`, "content-type": "application/json" };
const models = (await (await fetch("https://api.openai.com/v1/models", { headers: H })).json()).data?.map((m) => m.id) ?? [];
const interesting = models.filter((m) => /^(gpt-|o\d)/.test(m) && !/(audio|realtime|tts|image|search|codex|transcribe|embedding)/.test(m)).sort();
console.log("chat models:", interesting.join(", "));
console.log("transcribe models:", models.filter((m) => /transcribe|whisper/.test(m)).join(", "));
const pending = "إن الحمد لله نحمده ونستعينه ونستغفره ونعوذ بالله من شرور أنفسنا أما بعد فاتقوا الله عباد الله واعلموا أن الدنيا دار ممر والآخرة دار مقر قال الله تعالى يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون وقال رسول الله صلى الله عليه وسلم";
const candidates = (process.env.CANDIDATES ?? "").split(",").filter(Boolean);
const pick = candidates.length ? candidates : interesting.filter((m) => /mini|nano/.test(m)).slice(-6);
for (const model of pick) {
  for (const variant of [{}, { reasoning_effort: "minimal" }, { reasoning_effort: "low" }]) {
    const body = { model, response_format: { type: "json_object" }, messages: [
      { role: "system", content: systemPrompt("en") },
      { role: "user", content: JSON.stringify({ context: [], pending, flush: false }) }], ...variant };
    const t0 = Date.now();
    const res = await fetch("https://api.openai.com/v1/chat/completions", { method: "POST", headers: H, body: JSON.stringify(body) });
    const j = await res.json();
    const ms = Date.now() - t0;
    if (!res.ok) { console.log(`\n## ${model} ${JSON.stringify(variant)}: HTTP ${res.status} ${j.error?.message?.slice(0, 160)}`); continue; }
    console.log(`\n## ${model} ${JSON.stringify(variant)}: ${ms} ms, tokens in/out ${j.usage?.prompt_tokens}/${j.usage?.completion_tokens}`);
    console.log(j.choices?.[0]?.message?.content?.slice(0, 1500));
    break;
  }
}
