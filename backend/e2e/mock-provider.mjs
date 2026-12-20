// Fake OpenAI-compatible speech + translation API for local end-to-end tests.
import http from "node:http";
const chunks = [
  "إن الحمد لله نحمده ونستعينه ونستغفره. أما بعد فاتقوا الله عباد",
  "الله. قال الله تعالى. يا أيها الذين آمنوا اتقوا الله حق تقاته ولا تموتن إلا وأنتم مسلمون.",
  "أيها الناس إن الدنيا دار ممر والآخرة دار مقر.",
];
const english = {
  "إن الحمد لله نحمده ونستعينه ونستغفره": "All praise is due to Allah; we praise Him, seek His help and His forgiveness.",
  "أما بعد فاتقوا الله عباد الله": "To proceed: fear Allah, O servants of Allah.",
  "قال الله تعالى": "Allah the Exalted said:",
  "أيها الناس إن الدنيا دار ممر والآخرة دار مقر": "O people, this world (dunya) is a place of passing, and the Hereafter (akhirah) is the place of staying.",
};
let n = 0;
const calls = { stt: 0, llm: 0 };
http.createServer(async (req, res) => {
  let body = "";
  for await (const c of req) body += c;
  if (req.url.endsWith("/audio/transcriptions")) {
    calls.stt++;
    res.end(JSON.stringify({ text: chunks[n++ % chunks.length] }));
  } else if (req.url.endsWith("/chat/completions")) {
    calls.llm++;
    const req = JSON.parse(body);
    if (req.messages[0].content.startsWith("You summarize")) { // khutbah summary
      const content = JSON.stringify({ title: "Fear Allah in Every State", summary: "The imam praised Allah and urged the believers to fear Him as He deserves, reminding them that this world is only a passage and the Hereafter is the lasting home.", keyPoints: ["Begin every matter with praise of Allah", "Fear Allah as He deserves to be feared (3:102)", "This world is a place of passing", "Prepare provisions for the Hereafter"] });
      res.end(JSON.stringify({ choices: [{ message: { content } }] }));
      return;
    }
    const msg = JSON.parse(req.messages[1].content);
    if (Array.isArray(msg)) { // translation into another language
      const lang = (req.messages[0].content.match(/into ([A-Za-z ()]+?) for/) ?? [])[1] ?? "?";
      const content = JSON.stringify({ t: msg.map((x) => `[${lang}] ${x.en}`) });
      res.end(JSON.stringify({ choices: [{ message: { content } }] }));
      return;
    }
    if (Array.isArray(msg.sentences)) { // Arabic-script clean-up request
      const sentences = msg.sentences.map((t) => t.replace(/[\u0600-\u06FF]+/g, "").trim());
      res.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ sentences }) } }] }));
      return;
    }
    const parts = msg.pending.split(".").map((s) => s.trim());
    let rem = parts.pop();
    if (msg.flush && rem) { parts.push(rem); rem = ""; }
    const segs = parts.filter(Boolean).map((a) => ({
      arabic: a,
      english: english[a] ?? "(untranslated test sentence)",
      isQuran: a.startsWith("يا أيها الذين آمنوا"),
    }));
    res.end(JSON.stringify({ choices: [{ message: { content: JSON.stringify({ segments: segs, remainder: rem }) } }] }));
  } else if (req.url === "/calls") {
    res.end(JSON.stringify(calls));
  } else {
    res.statusCode = 404;
    res.end();
  }
}).listen(8788, "127.0.0.1", () => console.log("mock provider on 8788"));
