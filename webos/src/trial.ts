/**
 * A build that is handed to testers: one server, a code that is an account
 * there, and a day it closes on. Made with VITE_TRIAL_SERVER and
 * VITE_TRIAL_ENDS (2027-02-01) set; nothing here does anything without them.
 */
export const TRIAL_SERVER: string = import.meta.env?.VITE_TRIAL_SERVER ?? "";
const ENDS = Date.parse(import.meta.env?.VITE_TRIAL_ENDS ?? "");
export const onTrial = TRIAL_SERVER !== "";

const KEY = "boo.trial.seen";
/** What the server's clock said and what the TV's did then, which outweighs the TV's own. */
let asked: { server: number; tv: number } | null = null;

/** The time to go by: the server's once it said it. Turning the TV's clock back brings no more days. */
export function timeNow(tv: number, kept: number, told: { server: number; tv: number } | null): number {
  return told ? told.server + Math.max(0, tv - told.tv) : Math.max(tv, kept);
}

export function trialOver(): boolean {
  if (!onTrial || Number.isNaN(ENDS)) return false;
  return timeNow(Date.now(), Number(localStorage.getItem(KEY)) || 0, asked) >= ENDS;
}

export async function askTheTime(base: string): Promise<void> {
  try {
    const answer = await fetch(`${base}/System/Info/Public`, { cache: "no-store" });
    const server = Date.parse(answer.headers.get("date") ?? "");
    if (Number.isNaN(server)) return;
    asked = { server, tv: Date.now() };
    localStorage.setItem(KEY, String(server));
  } catch { /* Nothing opens without the server anyway. */ }
}

/** A code however it was typed: small letters, spaces and dashes don't count. */
export const cleanCode = (typed: string) => typed.toUpperCase().replace(/[^A-Z0-9]/g, "");

/** Whether two addresses are of the same machine, however much of them is written. */
export function sameHost(one: string, other: string): boolean {
  const host = (address: string) => address.trim().toLowerCase().replace(/^https?:\/\//, "").replace(/[/:].*$/, "");
  return host(one) !== "" && host(one) === host(other);
}
