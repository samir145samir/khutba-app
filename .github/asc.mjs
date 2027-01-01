// App Store Connect for the workflow "TestFlight public": looks, submits the
// build for Apple's beta review, switches the public link on. No packages.
//   node asc.mjs status|submit|link|withdraw <build number>
//   node asc.mjs public   the newest build everyone with the link can load, only its number
import crypto from "node:crypto";
import fs from "node:fs";
const E = process.env, [mode, version] = process.argv.slice(2), BUNDLE = "com.openkhutbah.app", GROUP = "Public test";
const b64 = (x) => Buffer.from(x).toString("base64url");
function token() {
  const now = Math.floor(Date.now() / 1000), body = `${b64(JSON.stringify({ alg: "ES256", kid: E.KEY_ID.trim(), typ: "JWT" }))}.${b64(JSON.stringify({ iss: E.ISSUER.trim(), iat: now, exp: now + 900, aud: "appstoreconnect-v1" }))}`;
  return `${body}.${crypto.sign("sha256", Buffer.from(body), { key: E.P8, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
}
async function api(method, path, data, soft = false) {
  const r = await fetch(`https://api.appstoreconnect.apple.com/v1/${path}`, { method, headers: { authorization: `Bearer ${token()}`, "content-type": "application/json" }, body: data && JSON.stringify({ data }) });
  const t = await r.text(), o = t ? JSON.parse(t) : {};
  if (!r.ok) { const why = (o.errors ?? []).map((e) => `${e.code}: ${e.detail}`).join(" | "); if (soft) { console.log(`${method} ${path.split("?")[0]}: ${r.status} ${why}`); return null; } throw new Error(`${method} ${path.split("?")[0]}: ${r.status} ${why}`); }
  return o.data;
}
const rel = (type, id) => ({ data: { type, id } });

const app = (await api("GET", `apps?filter[bundleId]=${BUNDLE}`))[0]; if (!app) throw new Error("app not found");
if (mode === "public") {
  const open = (await api("GET", `apps/${app.id}/betaGroups?limit=50`)).find((g) => g.attributes.name === GROUP && !g.attributes.isInternalGroup);
  const list = open ? await api("GET", `builds?filter[app]=${app.id}&filter[betaGroups]=${open.id}&filter[expired]=false&limit=5&sort=-uploadedDate`) : [];
  for (const b of list) if ((await api("GET", `builds/${b.id}/buildBetaDetail`))?.attributes?.externalBuildState === "IN_BETA_TESTING") { console.log(b.attributes.version); break; }
  process.exit(0);
}
const builds = await api("GET", `builds?filter[app]=${app.id}&limit=10&sort=-uploadedDate`);
const build = builds.find((b) => b.attributes.version === version);
for (const b of builds) console.log(`build ${b.attributes.version}: ${b.attributes.processingState}, expired ${b.attributes.expired}`);
if (!build) throw new Error(`build ${version} not found`);
const groups = await api("GET", `apps/${app.id}/betaGroups?limit=50`);
let group = groups.find((g) => g.attributes.name === GROUP && !g.attributes.isInternalGroup);

// For good: the build can no longer be tested, and its review ends.
if (mode === "withdraw") await api("PATCH", `builds/${build.id}`, { type: "builds", id: build.id, attributes: { expired: true } });
if (mode === "submit") {
  if (build.attributes.processingState !== "VALID") throw new Error("Apple is still processing this build");
  const detail = await api("GET", `apps/${app.id}/betaAppReviewDetail`), notes = fs.readFileSync(new URL("../docs/app-review.md", import.meta.url), "utf8").replace(/^# .*\n+/, "").replace(/\*\*/g, "");
  const owner = (await api("GET", "users?filter[roles]=ACCOUNT_HOLDER&limit=1"))[0]?.attributes; // the contact is the account's owner
  if (!E.PHONE?.trim() || !owner?.firstName || !owner?.lastName) throw new Error("contact is missing");
  await api("PATCH", `betaAppReviewDetails/${detail.id}`, { type: "betaAppReviewDetails", id: detail.id, attributes: { contactFirstName: owner.firstName, contactLastName: owner.lastName, contactPhone: E.PHONE.trim(), contactEmail: "info@openkhutbah.com", demoAccountRequired: false, notes } });
  const TEXT = {
    "en-US": ["Open Khutbah translates the Friday sermon while it is being held. One phone in the mosque listens, everyone there reads along in their own language. Free, without an account.\n\nThis is a test version. The AI makes mistakes. Please ask the imam before you translate a khutbah.", "New: verses of the Quran that the imam recites in a Turkish khutbah now appear too, with a verified translation. Arabic and Turkish are now one download (506 MB). If you loaded only one of them before, the app fetches the rest by itself over Wi-Fi. Hadiths and supplications in Arabic are still left out. Then open the app once more before the khutbah. With strong echo the app warns you, and it stops when it understands almost nothing in Turkish. Other languages: choose the khutbah language in Settings; the sound then goes to OpenAI. When the service is closed on a day, there is a sample khutbah in Settings under Help."],
    "de-DE": ["Open Khutbah übersetzt die Freitagspredigt, während sie gehalten wird. Ein Handy in der Moschee hört zu, alle dort lesen in ihrer Sprache mit. Kostenlos und ohne Konto.\n\nDas ist eine Testversion. Die KI macht Fehler. Bitte frag den Imam, bevor du eine Khutba übersetzt.", "Neu: Rezitiert der Imam in einer türkischen Khutba Koranverse, erscheinen sie jetzt auch, mit geprüfter Übersetzung. Arabisch und Türkisch sind jetzt ein Download (506 MB). Hattest du bisher nur eine Sprache geladen, holt die App den Rest im WLAN von selbst. Hadithe und Bittgebete auf Arabisch fehlen noch. Öffne die App vor der Khutba noch einmal. Bei starkem Hall warnt dich die App. Bei Türkisch hält sie an, wenn sie fast nichts versteht. Andere Sprachen: Wähle in den Einstellungen die Sprache der Khutba, der Ton geht dann an OpenAI. Ist an einem Tag geschlossen, gibt es in den Einstellungen unter Hilfe eine Beispiel-Khutba."],
  };
  const about = await api("GET", `apps/${app.id}/betaAppLocalizations`), news = await api("GET", `builds/${build.id}/betaBuildLocalizations`);
  for (const [locale, [description, whatsNew]] of Object.entries(TEXT)) {
    const a = { description, feedbackEmail: "info@openkhutbah.com", marketingUrl: "https://openkhutbah.com", privacyPolicyUrl: "https://openkhutbah.com/privacy" }, old = about.find((l) => l.attributes.locale === locale), on = news.find((l) => l.attributes.locale === locale);
    if (old) await api("PATCH", `betaAppLocalizations/${old.id}`, { type: "betaAppLocalizations", id: old.id, attributes: a });
    else await api("POST", "betaAppLocalizations", { type: "betaAppLocalizations", attributes: { ...a, locale }, relationships: { app: rel("apps", app.id) } });
    if (on) await api("PATCH", `betaBuildLocalizations/${on.id}`, { type: "betaBuildLocalizations", id: on.id, attributes: { whatsNew } });
    else await api("POST", "betaBuildLocalizations", { type: "betaBuildLocalizations", attributes: { locale, whatsNew }, relationships: { build: rel("builds", build.id) } });
  }
  group ??= await api("POST", "betaGroups", { type: "betaGroups", attributes: { name: GROUP, feedbackEnabled: true }, relationships: { app: rel("apps", app.id) } });
  await api("POST", `betaGroups/${group.id}/relationships/builds`, [{ type: "builds", id: build.id }]);
  // Adding the build may already have sent it to Apple.
  if (!(await api("GET", `builds/${build.id}/betaAppReviewSubmission`, undefined, true))) await api("POST", "betaAppReviewSubmissions", { type: "betaAppReviewSubmissions", relationships: { build: rel("builds", build.id) } });
}
if ((mode === "submit" || mode === "link") && group) {
  await api("PATCH", `betaGroups/${group.id}`, { type: "betaGroups", id: group.id, attributes: { publicLinkEnabled: true, publicLinkLimitEnabled: true, publicLinkLimit: 100 } }, true);
  group = await api("GET", `betaGroups/${group.id}`);
}
const s = await api("GET", `builds/${build.id}/betaAppReviewSubmission`, undefined, true), d = await api("GET", `builds/${build.id}/buildBetaDetail`, undefined, true);
console.log(`review: ${s?.attributes?.betaReviewState ?? "not submitted"}, external: ${d?.attributes?.externalBuildState}, internal: ${d?.attributes?.internalBuildState}`);
console.log(`group: ${group ? `${group.attributes.name}, public link ${group.attributes.publicLinkEnabled ? group.attributes.publicLink : "off"}` : "none"}`);
