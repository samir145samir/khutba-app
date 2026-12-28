/**
 * Optional broadcaster PIN. Unset or empty: anyone may volunteer to record,
 * which is the default for the app and the mosque TV. Set: only a matching
 * pin may claim canHost. Readers and the TV stay unchanged either way.
 */

/** Same-length comparison that does not leak how much of the pin matched. */
function same(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/** True when this connection may set canHost. */
export function mayHost(required: string | undefined, given: string | null | undefined): boolean {
  const need = (required ?? "").trim();
  if (!need) return true;
  return typeof given === "string" && given.length > 0 && same(need, given);
}
