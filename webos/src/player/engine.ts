/**
 * Plays one title on a `<video>`. The file as it is comes first, then the same picture in another
 * wrapping, then a picture made for this TV. What to do when a stream stands still, ends early or
 * lands short of a skip is Hopper's (see `src/hopper`).
 */
import type Hls from "hls.js";
import type { FragmentLoaderContext, HlsConfig } from "hls.js";
import type { Emby } from "../emby/api";
import { TICKS, type Item, type MediaSource } from "../emby/types";
import { EarlyEnd } from "../hopper/core/earlyEnd";
import { nextSeekStep, type SeekStep } from "../hopper/core/seekLanding";
import { bufferedEndAt, HLS_JS_RECOVERY_RULE, NEW_STREAM_RULE, SkipWatch } from "../hopper/core/skipWatch";
import { installSplitSourceBuffer } from "../hopper/platform/splitSourceBuffer";
import { patientGapController } from "../hopper/platform/startGap";
import { getSettings } from "../store";
import { makePlan, NoStream, type Plan, type Wanted } from "./plan";
import { sameLanguage, subtitleStreams } from "./tracks";
import { AHEAD, TrueTime, withoutEdits } from "./trueTime";

export type State = "loading" | "playing" | "paused" | "waiting" | "ended" | "failed" | "stopped";
type Listener = (engine: Engine) => void;
type ElementTracks = { length: number; [at: number]: { enabled: boolean; language?: string } };

const REPORT_MS = 10_000;
/** Which of the TV's own tracks is the file's `wanted`. They come in the file's order. */
export function elementTrack(tracks: ArrayLike<{ language?: string }>, languages: (string | undefined)[], wanted: number): number | null {
  if (tracks.length === languages.length) return wanted;
  // The TV leaves out what it can't play, so the language has to tell.
  const same = Array.from(tracks).flatMap((track, at) => sameLanguage(track.language, languages[wanted]) ? [at] : []);
  return same.length === 1 ? same[0] : null;
}

export class Engine {
  plan: Plan | null = null;
  state: State = "loading";
  /** How often it stood still to load, for offering a lighter picture. */
  stalls: number[] = [];
  private hls: Hls | null = null;
  private truth: TrueTime | null = null;
  private wanted: Wanted;
  private turn = 0;
  private closed = false;
  private asked = true;
  private target: number | null = null;
  private landed: number | null = null;
  private step: SeekStep | null = null;
  private watch: SkipWatch | null = null;
  private readonly early = new EarlyEnd();
  private reported = false;
  private lastReport = 0;
  private lastTime = 0;
  private readonly timer: number;
  private readonly unhook: () => void;

  constructor(private readonly emby: Emby, readonly video: HTMLVideoElement, wanted: Wanted, private readonly tell: Listener) {
    this.wanted = wanted;
    const on: [string, () => void][] = [
      ["playing", () => this.onPlaying()],
      ["pause", () => { if (!this.video.ended && !this.video.seeking && this.state === "playing") this.set("paused"); }],
      ["waiting", () => this.onWaiting()],
      ["seeked", () => this.onSeeked()],
      ["ended", () => this.onEnded()],
      ["error", () => this.onError()]
    ];
    on.forEach(([name, listener]) => video.addEventListener(name, listener));
    this.unhook = () => on.forEach(([name, listener]) => video.removeEventListener(name, listener));
    this.timer = window.setInterval(() => this.tick(), 500);
    void this.open();
  }

  /** What to add to the clock for the time in the film, when the server could only cut it roughly. */
  get shift(): number { return this.truth?.shift ?? 0; }
  /** The time in the film itself. */
  get position(): number { return this.target ?? Math.max(0, this.video.currentTime + this.shift); }
  get duration(): number {
    const said = (this.plan?.source.RunTimeTicks ?? this.plan?.item.RunTimeTicks ?? 0) / TICKS;
    return said || (Number.isFinite(this.video.duration) ? this.video.duration : 0);
  }
  get paused(): boolean { return !this.asked; }

  private set(state: State) {
    if (this.closed) return;
    this.state = state;
    this.tell(this);
  }

  // --- Opening a stream ------------------------------------------------------

  private async open() {
    const turn = ++this.turn;
    this.target = this.wanted.at;
    this.watch = null;
    this.set("loading");
    try {
      const plan = await makePlan(this.emby, this.wanted, getSettings());
      if (turn !== this.turn || this.closed) return;
      const before = this.plan;
      this.plan = plan;
      this.drop();
      if (before?.hls) this.stopEncoding(before);
      await this.attach(plan, turn);
      this.tell(this);
    } catch (error) {
      if (turn !== this.turn || this.closed) return;
      console.warn("[BooPlayer] no stream", error);
      // A server that can't change the wrapping may still be able to make a picture.
      if (error instanceof NoStream && error.way) this.tryAnother(error.way);
      else this.giveUp();
    }
  }

  private async attach(plan: Plan, turn: number) {
    const { video } = this, at = this.wanted.at;
    const truth = this.truth = plan.hls ? new TrueTime(plan.url) : null;
    console.info("[BooPlayer] playing", { way: plan.way, hls: plan.hls, container: plan.source.Container, at });
    const begin = () => {
      video.removeEventListener("loadedmetadata", begin);
      if (turn !== this.turn) return;
      if (at > 0) video.currentTime = at;
      if (!plan.hls && !this.turnOn(plan)) { this.fallBack("direct"); return; }
      if (this.asked) this.start();
      else this.set("paused");
    };
    // Asked for the MP4 pieces' head and a piece at once, the server leaves one of them waiting for ten
    // seconds. So it's set to work on the piece first, and the player comes after.
    if (plan.pieces === "mp4") await truth?.ask(at).catch(error => console.warn("[BooPlayer] no first piece", error));
    if (turn !== this.turn || this.closed) return;
    if (!plan.hls || plan.player === "tv") {
      video.addEventListener("loadedmetadata", begin);
      video.src = plan.url;
      video.load();
      this.watch = new SkipWatch(NEW_STREAM_RULE, performance.now());
      return;
    }
    const { default: Player } = await import("hls.js");
    if (turn !== this.turn || this.closed) return;
    if (!Player.isSupported()) { this.set("failed"); return; }
    installSplitSourceBuffer();
    const Base = Player.DefaultConfig.loader;
    class MendingLoader extends Base {
      private over = false;
      load(...[context, config, callbacks]: Parameters<InstanceType<typeof Base>["load"]>) {
        const number = (context as Partial<FragmentLoaderContext>).frag?.sn;
        super.load(context, config, { ...callbacks, onSuccess: async (response, ...rest) => {
          if (truth && plan.pieces === "mp4" && response.data instanceof ArrayBuffer) {
            if (number === "initSegment") withoutEdits(response.data);
            else if (typeof number === "number") await truth.mend(response.data, number - first).catch(error => console.warn("[BooPlayer] no real time", error));
          }
          if (!this.over) callbacks.onSuccess(response, ...rest);
        } });
      }
      abort() { this.over = true; super.abort(); }
      destroy() { this.over = true; super.destroy(); }
    }
    let first = 0;
    const hls = new Player({
      fLoader: MendingLoader as unknown as HlsConfig["fLoader"],
      startPosition: at, gapController: patientGapController(Player.DefaultConfig.gapController), enableWorker: true,
      // A TV has little memory: what was watched is let go of after half a minute.
      backBufferLength: 30, maxBufferLength: 30, maxMaxBufferLength: 60
    });
    this.hls = hls;
    hls.on(Player.Events.MANIFEST_PARSED, () => { if (this.asked) this.start(); else this.set("paused"); });
    hls.on(Player.Events.LEVEL_LOADED, (_event, { details }) => { first = details.startSN; });
    hls.on(Player.Events.INIT_PTS_FOUND, (_event, { initPTS, timescale }) => {
      const shift = initPTS / timescale - AHEAD;
      if (truth) truth.shift = Math.abs(shift) < 40 ? shift : 0;
    });
    hls.on(Player.Events.FRAG_BUFFERED, () => window.setTimeout(() => this.land()));
    hls.on(Player.Events.ERROR, (_event, data) => {
      if (!data.fatal || hls !== this.hls) return;
      console.warn("[BooPlayer] hls", data.type, data.details);
      this.fallBack(plan.way);
    });
    hls.loadSource(plan.url);
    hls.attachMedia(video);
    this.watch = new SkipWatch(HLS_JS_RECOVERY_RULE, performance.now());
  }

  private start() {
    void this.video.play().catch(error => { if (error?.name === "NotAllowedError") { this.asked = false; this.set("paused"); } });
  }

  /** Turns on the sound that was picked, in a file played as it is. */
  private turnOn(plan: Plan): boolean {
    const tracks = (this.video as HTMLVideoElement & { audioTracks?: ElementTracks }).audioTracks;
    if (!plan.sound || !tracks || tracks.length < 2) return true;
    const at = elementTrack(tracks as unknown as ArrayLike<{ language?: string }>, plan.sounds.map(sound => sound.Language), plan.sounds.indexOf(plan.sound));
    if (at == null) return false;
    for (let i = 0; i < tracks.length; i++) tracks[i].enabled = i === at;
    return true;
  }

  /** hls.js starts by the list. Once it's known how far off that is, it goes on to the place itself. */
  private land(): boolean {
    if (this.target == null || !this.hls) return false;
    const clock = Math.max(0, this.target - this.shift);
    if (this.landed === clock || Math.abs(this.video.currentTime - clock) < 0.05) return false;
    this.landed = clock;
    this.video.currentTime = clock;
    return true;
  }

  /** The TV's own player doesn't say what it loaded, so the server is asked what it gave. */
  private askTruth() {
    if (!this.hls) void this.truth?.ask(this.video.currentTime).catch(error => console.warn("[BooPlayer] no real time", error));
  }

  private drop() {
    this.truth = null;
    this.hls?.destroy();
    this.hls = null;
    if (this.video.hasAttribute("src")) {
      this.video.removeAttribute("src");
      this.video.load();
    }
  }

  /** The next way to play it, where it was. */
  private fallBack(way: Plan["way"]) {
    // One player gives up on some lists that the other gets through.
    const { plan } = this;
    if (plan?.hls) {
      this.wanted = { ...this.wanted, at: this.position, failed: [...this.wanted.failed, plan.player] };
      console.warn("[BooPlayer] another player after", plan.player);
      void this.open();
      return;
    }
    this.tryAnother(way);
  }

  private tryAnother(way: Plan["way"]) {
    console.warn("[BooPlayer] didn't play", way);
    this.wanted = { ...this.wanted, at: this.position, failed: [], tried: [...this.wanted.tried, way, ...(this.plan ? [this.plan.asked] : [])] };
    void this.open();
  }

  private giveUp() {
    this.report("Stopped");
    this.drop();
    this.set("failed");
  }

  // --- What the video says ------------------------------------------------------

  private onPlaying() {
    if (this.land()) return;
    if (this.target != null) this.askTruth();
    this.target = null;
    if (!this.reported) { this.reported = true; this.report("Playing"); }
    this.set("playing");
  }

  private onWaiting() {
    if (this.state === "playing" && !this.video.seeking) { this.stalls = [...this.stalls.filter(at => performance.now() - at < 90_000), performance.now()]; this.set("waiting"); }
  }

  private onSeeked() {
    if (this.land()) return;
    if (this.step) this.step = { ...this.step, reported: this.video.currentTime };
    this.target = null;
    this.askTruth();
    this.report("Progress", "TimeUpdate");
    this.tell(this);
  }

  private onError() {
    const error = this.video.error;
    if (!error || !this.plan || this.hls) return;
    console.warn("[BooPlayer] the TV's player stopped", error.code, error.message);
    this.fallBack(this.plan.way);
  }

  private onEnded() {
    const at = this.position, length = this.duration;
    if (length > 0 && length - at > 8 && at < length * 0.985) {
      if (this.early.step(at, true) === "reopen") { this.wanted = { ...this.wanted, at }; void this.open(); return; }
      this.report("Stopped");
      this.set("stopped");
      return;
    }
    this.asked = false;
    this.report("Stopped", undefined, length);
    this.set("ended");
  }

  private tick() {
    const { video } = this, now = performance.now();
    if (this.closed || !this.plan) return;
    const moved = video.currentTime - this.lastTime;
    this.lastTime = video.currentTime;
    if (!video.paused && moved > 0 && moved < 2) {
      this.early.played(moved);
      this.stepOn();
      if (this.state === "waiting" || this.state === "loading") this.set("playing");
    }
    const outcome = this.watch?.sample({ nowMs: now, currentTime: video.currentTime, bufferedEnd: bufferedEndAt(video.buffered, video.currentTime), expected: this.asked && navigator.onLine !== false });
    if (outcome) {
      this.watch = null;
      if (outcome.kind === "stuck") { console.warn("[BooPlayer] the stream stands still", outcome); this.fallBack(this.plan.way); return; }
    }
    if (now - this.lastReport > REPORT_MS && this.reported) this.report("Progress", "TimeUpdate");
    this.tell(this);
  }

  /** A skip forward in an MKV can land where it began, on the picture before. Once it plays on, it's sent further. */
  private stepOn() {
    const { step } = this;
    if (!step || step.reported == null) return;
    this.step = null;
    const next = nextSeekStep(step, this.video.currentTime, this.video.duration);
    if (next != null) { this.step = { ...step, attempt: step.attempt + 1, reported: undefined }; this.video.currentTime = next; }
  }

  // --- What the viewer asks ---------------------------------------------------------

  play() { this.asked = true; if (this.state === "ended") { this.seek(0); } this.start(); this.report("Progress", "Unpause"); }
  pause() { this.asked = false; this.video.pause(); this.set("paused"); this.report("Progress", "Pause"); }
  toggle() { if (this.asked) this.pause(); else this.play(); }

  seek(to: number) {
    const end = this.duration, at = Math.max(0, end ? Math.min(to, end - 2) : to);
    // In a stream of MP4 pieces the server loses count of where it is after a skip, and can leave a piece
    // waiting for good. One begun anew at that place doesn't.
    const clock = at - this.shift, { buffered } = this.video;
    const loaded = Array.from({ length: buffered.length }).some((_, i) => clock >= buffered.start(i) && clock < buffered.end(i) - 1);
    if (this.state === "loading" || this.plan?.hls && this.plan.pieces === "mp4" && !loaded) { this.wanted = { ...this.wanted, at }; this.target = at; void this.open(); return; }
    if (!this.plan?.hls) this.step = { from: this.video.currentTime, target: at, attempt: 0 };
    this.target = at;
    this.video.currentTime = Math.max(0, at - this.shift);
    if (this.plan?.hls) this.watch = new SkipWatch(this.hls ? HLS_JS_RECOVERY_RULE : NEW_STREAM_RULE, performance.now());
    this.tell(this);
  }

  /** Another sound. In place where the TV can, and otherwise through the server. */
  setSound(index: number) {
    const { plan } = this, sound = plan?.sounds.find(one => one.Index === index);
    if (!plan || !sound) return;
    this.wanted = { ...this.wanted, audio: index, subtitle: plan.subtitle?.Index ?? -1, at: this.position };
    const tracks = (this.video as HTMLVideoElement & { audioTracks?: ElementTracks }).audioTracks;
    if (!plan.hls && tracks && tracks.length > 1) {
      const next = { ...plan, sound };
      if (this.turnOn(next)) { this.plan = next; this.report("Progress", "AudioTrackChange"); this.tell(this); return; }
    }
    void this.open();
  }

  setSubtitle(index: number) {
    if (!this.plan) return;
    this.plan = { ...this.plan, subtitle: this.plan.subtitles.find(one => one.Index === index) };
    this.wanted = { ...this.wanted, subtitle: index };
    this.report("Progress", "SubtitleTrackChange");
    this.tell(this);
  }

  /** Shows a subtitle the server got just now. */
  addSubtitle(source: MediaSource, index: number) {
    if (!this.plan || source.Id !== this.plan.source.Id) return;
    const subtitles = subtitleStreams(source.MediaStreams);
    this.plan = { ...this.plan, subtitles };
    this.setSubtitle(index);
  }

  setQuality(maxBitrate: number) {
    this.wanted = { ...this.wanted, maxBitrate, tried: [], failed: [], at: this.position, subtitle: this.plan?.subtitle?.Index ?? -1 };
    this.stalls = [];
    void this.open();
  }
  get maxBitrate() { return this.wanted.maxBitrate; }

  setSpeed(rate: number) { this.video.playbackRate = rate; this.video.defaultPlaybackRate = rate; this.tell(this); }
  again() { this.asked = true; this.wanted = { ...this.wanted, at: this.position, tried: [], failed: [] }; void this.open(); }

  /** The TV took the picture away while another app was up. */
  cameBack() { if (this.video.error || this.video.readyState === 0) { this.asked = false; this.wanted = { ...this.wanted, at: this.lastTime ? this.lastTime + this.shift : this.wanted.at }; void this.open(); } }

  // --- Telling the server -------------------------------------------------------------

  private report(kind: "Playing" | "Progress" | "Stopped", event?: string, at = this.position) {
    const { plan } = this;
    if (!plan || !this.reported) return;
    this.lastReport = performance.now();
    const path = kind === "Playing" ? "/Sessions/Playing" : `/Sessions/Playing/${kind}`;
    if (kind === "Stopped") this.reported = false;
    void this.emby.post(path, {
      ItemId: plan.item.Id, MediaSourceId: plan.source.Id, PlaySessionId: plan.session, PositionTicks: Math.round(at * TICKS), CanSeek: true, IsPaused: !this.asked, EventName: event,
      PlayMethod: plan.way === "direct" ? "DirectPlay" : "Transcode", PlaybackRate: this.video.playbackRate, AudioStreamIndex: plan.sound?.Index, SubtitleStreamIndex: plan.subtitle?.Index ?? -1
    }, {}, kind === "Stopped").catch(() => undefined);
  }

  private stopEncoding(plan: Plan) {
    void this.emby.post("/Videos/ActiveEncodings/Delete", undefined, { DeviceId: new URL(this.emby.url("")).searchParams.get("X-Emby-Device-Id"), PlaySessionId: plan.session }).catch(() => undefined);
  }

  /** Where it was left, in seconds, with the whole length when it was finished. */
  close(): { item: Item; at: number; finished: boolean } | null {
    if (this.closed) return null;
    const { plan } = this, at = this.state === "ended" ? this.duration : this.position, length = this.duration;
    this.report("Stopped", undefined, at);
    this.closed = true;
    this.turn += 1;
    window.clearInterval(this.timer);
    this.unhook();
    this.drop();
    if (plan?.hls) this.stopEncoding(plan);
    return plan && { item: plan.item, at, finished: length > 0 && at / length > 0.9 };
  }
}
