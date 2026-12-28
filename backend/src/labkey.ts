/**
 * Lab access. The expected SHA-256 comes from the Worker secret
 * LAB_KEY_SHA256, or is hashed from the secret LAB_KEY. With neither set,
 * /v1/lab stays off and the lab key cannot open /v1/trace.
 */

async function sha256(text: string): Promise<string> {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  return [...d].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** Expected hash from the Worker secret. Missing or malformed: lab stays off. */
export async function labKeyHash(env: { LAB_KEY_SHA256?: string; LAB_KEY?: string }): Promise<string | null> {
  const hex = (env.LAB_KEY_SHA256 ?? "").trim().toLowerCase();
  if (/^[0-9a-f]{64}$/.test(hex)) return hex;
  const raw = env.LAB_KEY ?? "";
  return raw ? sha256(raw) : null;
}

export async function labKeyOk(request: Request, env: { LAB_KEY_SHA256?: string; LAB_KEY?: string }): Promise<boolean> {
  const expected = await labKeyHash(env);
  const k = request.headers.get("x-lab-key");
  return !!expected && !!k && (await sha256(k)) === expected;
}
