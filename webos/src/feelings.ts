/** What a viewer can ask to feel, and the genres that go with it. */
import type { IconName } from "./ui/icons";
import { t } from "./words";

/** With pieces of the genres' names, in the languages a library is likely to be scanned in. */
export const FEELINGS: { name: string; label: string; icon: IconName; pieces: string[] }[] = [
  { name: "thrills", label: t.feelThrills, icon: "lightning-duotone", pieces: ["thriller", "suspense", "إثارة", "اثارة", "تشويق"] },
  { name: "laughs", label: t.feelLaughs, icon: "smiley-duotone", pieces: ["comedy", "كوميد"] },
  { name: "rush", label: t.feelRush, icon: "fire-duotone", pieces: ["action", "أكشن", "اكشن", "حركة"] },
  { name: "mystery", label: t.feelMystery, icon: "fingerprint-duotone", pieces: ["mystery", "crime", "غموض", "جريمة"] },
  { name: "scares", label: t.feelScares, icon: "moon-duotone", pieces: ["horror", "رعب"] },
  { name: "romance", label: t.feelRomance, icon: "heart-duotone", pieces: ["romance", "رومانس"] },
  { name: "moved", label: t.feelMoved, icon: "drop-duotone", pieces: ["drama", "دراما"] },
  { name: "otherWorld", label: t.feelOtherWorld, icon: "rocket-launch-duotone", pieces: ["science fiction", "sci-fi", "sci fi", "fantasy", "خيال علمي", "فانتازيا", "فنتازيا", "خيال"] },
  { name: "adventure", label: t.feelAdventure, icon: "compass-duotone", pieces: ["adventure", "مغامر"] },
  { name: "family", label: t.feelFamily, icon: "couch-duotone", pieces: ["family", "kids", "children", "animation", "عائل", "أطفال", "اطفال", "أنيميشن", "انيميشن", "رسوم"] },
  { name: "curious", label: t.feelCurious, icon: "globe-hemisphere-west-duotone", pieces: ["documentary", "history", "وثائق", "تاريخ"] }
];

/** The ones of a server's own genres that go with a feeling. */
export const genresOf = (feeling: string, genres: string[]): string[] => {
  const pieces = FEELINGS.find(one => one.name === feeling)?.pieces ?? [];
  return genres.filter(genre => pieces.some(piece => genre.toLowerCase().includes(piece)));
};
