/** Cuts long text after a sentence (or a word) so that one request stays
 *  short enough to be answered in time. */
export function firstPiece(text: string, max: number): [string, string] {
  if (text.length <= max * 1.3) return [text, ""];
  const head = text.slice(0, max);
  const stop = Math.max(head.lastIndexOf(". "), head.lastIndexOf("؟ "), head.lastIndexOf("! "));
  const at = stop > max * 0.4 ? stop + 1 : head.lastIndexOf(" ") > 0 ? head.lastIndexOf(" ") : max;
  return [text.slice(0, at).trim(), text.slice(at).trim()];
}
