/** Stands in for Hopper's own playback report: what the TV said of itself, for the check page. */
const notes: Record<string, string> = {};
export const tvNotes = (): Readonly<Record<string, string>> => notes;
export function noteTvHdr(detail: string) { notes.hdr = detail; }
export function noteAudioProbe(detail: string) { notes.audio = detail; }
export function noteSoundOutput(detail: string) { notes.sound = detail; }
