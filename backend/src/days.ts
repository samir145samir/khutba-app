/** When the free service runs: every day, or on Fridays and the days the owner
 *  opens (Eid, tests). The owner switches between the two in the dashboard. Which day it is, is decided where the phone is. */
const ZONE = "Europe/Berlin";

export function localDay(now: number, zone: string | null | undefined): { date: string; friday: boolean } {
  const at = (z: string) => {
    const d = new Date(now);
    return { date: new Intl.DateTimeFormat("en-CA", { timeZone: z, year: "numeric", month: "2-digit", day: "2-digit" }).format(d),
             friday: new Intl.DateTimeFormat("en-US", { timeZone: z, weekday: "short" }).format(d) === "Fri" };
  };
  try { return at(zone || ZONE); } catch { return at(ZONE); }
}

/** One khutbah with everything before it: 90 minutes, then the app stops by
 *  itself, and two more for its last words. */
export const MAX_KHUTBAH_MS = 92 * 60_000;
/** From this share of the day's money on, only khutbahs that already run go on. */
export const NEW_UNTIL = 0.8;
