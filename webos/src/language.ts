/**
 * The language the app speaks, and with it the side everything starts from. It's read once, at
 * the start: picking another one opens the app anew, so nothing is left behind in the old one.
 */
import { getSettings, setSettings, type Language } from "./store";

export const language: Language = getSettings().language;
export const rtl = language === "ar";

/** The locale for dates and hours, always in the digits the rest of the app is written in. */
export const locale = rtl ? "ar-SA-u-ca-gregory-nu-latn" : "en-GB";

/** Facts in one line, each kept whole: "TV-14" beside "1 س 36 د" would otherwise pull its number over. */
export const inLine = (...facts: (string | number | false | null | undefined)[]) => facts.filter(Boolean).map(one => `\u2068${one}\u2069`).join(" · ");

export function applyLanguage() {
  document.documentElement.lang = language;
  document.documentElement.dir = rtl ? "rtl" : "ltr";
}

export function setLanguage(next: Language) {
  if (next === language) return;
  setSettings({ language: next });
  window.location.reload();
}
