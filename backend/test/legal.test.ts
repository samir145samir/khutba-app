import { test } from "node:test";
import assert from "node:assert/strict";
import { contactEmail, privacyPage, supportPage } from "../src/legal.ts";
import { livePage, publicOrigin } from "../src/web.ts";
import type { Env } from "../src/providers.ts";

const env = (extra: Partial<Env> = {}) => extra as Env;
const get = (path: string) => new Request(`https://example.com${path}`);

test("contact email and public URL keep the live defaults", () => {
  assert.equal(contactEmail(env()), "info@openkhutbah.com");
  assert.equal(contactEmail(env({ CONTACT_EMAIL: "not-an-email" })), "info@openkhutbah.com");
  assert.equal(publicOrigin(), "https://openkhutbah.com");
  assert.equal(publicOrigin({ PUBLIC_URL: "http://insecure.example" }), "https://openkhutbah.com");
});

test("contact email and public URL follow the environment", async () => {
  assert.equal(contactEmail(env({ CONTACT_EMAIL: " host@example.org " })), "host@example.org");
  assert.equal(publicOrigin({ PUBLIC_URL: "https://khutbah.example/" }), "https://khutbah.example");
  const help = await supportPage(get("/hilfe?lang=de"), env({ CONTACT_EMAIL: "host@example.org" })).text();
  assert.match(help, /mailto:host@example.org/);
  assert.doesNotMatch(help, /info@openkhutbah.com/);
  const live = await livePage(get("/s/abcdef"), { session: "abcdef", code: null, tv: false }, { PUBLIC_URL: "https://khutbah.example" }).text();
  assert.match(live, /https:\/\/khutbah\.example\/assets\/share-/);
});

test("privacy pages name Art. 6, Art. 9 and the US transfer safeguards", async () => {
  const de = await privacyPage(get("/datenschutz"), env()).text();
  const en = await privacyPage(get("/privacy?lang=en"), env()).text();
  for (const page of [de, en]) {
    assert.match(page, /Art\. 6/);
    assert.match(page, /Art\. 9/);
    assert.match(page, /Data Privacy Framework/);
  }
  assert.match(de, /Standardvertragsklauseln/);
  assert.match(de, /AVV/);
  assert.match(en, /Standard Contractual Clauses/);
  assert.match(en, /DPA/);
  assert.match(de, /info@openkhutbah.com/);
});
