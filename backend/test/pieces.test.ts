import { test } from "node:test";
import assert from "node:assert/strict";
import { firstPiece, firstSentence } from "../src/pieces.ts";

test("short text stays whole", () => assert.deepEqual(firstPiece("a b c", 100), ["a b c", ""]));
test("long text is cut after a sentence and nothing is lost", () => {
  const text = Array.from({ length: 400 }, (_, i) => `word${i}${i % 9 === 8 ? "." : ""}`).join(" ");
  let rest = text; const out: string[] = [];
  while (rest) { const [p, r] = firstPiece(rest, 500); assert.ok(p.length <= 650 && p.length > 0); out.push(p); rest = r; }
  assert.ok(out.length > 4);
  assert.equal(out.join(" "), text);
  assert.ok(out[0].endsWith("."));
});
test("text without spaces still ends", () => assert.equal(firstPiece("x".repeat(3000), 1000)[0].length, 1000));

test("first sentence alone, nothing lost", () => {
  assert.deepEqual(firstSentence("واحد. اثنان؟ ثلاثة"), ["واحد.", "اثنان؟ ثلاثة"]);
  assert.deepEqual(firstSentence("بلا نهاية"), ["بلا نهاية", ""]);
});
