import type { Item, Session } from "./types";

const DEVICE_KEY = "boo.device";

export function deviceId(): string {
  let id = localStorage.getItem(DEVICE_KEY);
  if (!id) {
    id = Array.from(crypto.getRandomValues(new Uint8Array(16)), byte => byte.toString(16).padStart(2, "0")).join("");
    localStorage.setItem(DEVICE_KEY, id);
  }
  return id;
}

export const client = { name: "BooPlayer", device: "LG TV", version: __APP_VERSION__ };

/** Something a server or the way to it refused. `status` is 0 when nothing answered. */
export class EmbyError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
    this.name = "EmbyError";
  }
}

type Value = string | number | boolean | undefined | null;
export type Query = Record<string, Value>;

export function query(values: Query): string {
  return Object.entries(values)
    .filter(([, value]) => value != null && value !== "")
    .map(([key, value]) => `${key}=${encodeURIComponent(String(value))}`)
    .join("&");
}

/** Reads `url` and gives up after `timeout`, which older TVs' fetch can't do by itself. */
export async function request(url: string, init: RequestInit = {}, timeout = 15_000): Promise<Response> {
  const stop = new AbortController();
  const timer = window.setTimeout(() => stop.abort(), timeout);
  try {
    return await fetch(url, { ...init, signal: stop.signal });
  } catch (error) {
    throw new EmbyError(0, error instanceof Error ? error.message : String(error));
  } finally {
    window.clearTimeout(timer);
  }
}

/** Called once the server no longer knows the sign-in. */
let onSignedOut: (session: Session) => void = () => undefined;
export function whenSignedOut(listener: (session: Session) => void) {
  onSignedOut = listener;
}

export type Page = { Items: Item[]; TotalRecordCount?: number };

/** One server, as one person sees it. */
export class Emby {
  constructor(readonly session: Session) {}

  /**
   * Who is asking goes in the address, as Emby's own web app has it. In a header
   * the TV's browser would ask permission before every single question, which
   * takes twice as long.
   */
  url(path: string, values: Query = {}): string {
    return `${this.session.server}${path}?${query({
      ...values,
      "X-Emby-Client": client.name,
      "X-Emby-Device-Name": client.device,
      "X-Emby-Device-Id": deviceId(),
      "X-Emby-Client-Version": client.version,
      "X-Emby-Token": this.session.token
    })}`;
  }

  private async ask(method: string, path: string, values: Query, body?: unknown, timeout?: number, keepalive = false): Promise<Response> {
    const answer = await request(this.url(path, values), {
      method,
      keepalive,
      ...(body === undefined ? {} : { headers: { "Content-Type": "text/plain" }, body: JSON.stringify(body) })
    }, timeout);
    if (answer.ok) return answer;
    if (answer.status === 401) onSignedOut(this.session);
    throw new EmbyError(answer.status, `${method} ${path}: HTTP ${answer.status}`);
  }

  async get<T>(path: string, values: Query = {}, timeout?: number): Promise<T> {
    return await (await this.ask("GET", path, values, undefined, timeout)).json() as T;
  }

  async post<T = unknown>(path: string, body?: unknown, values: Query = {}, keepalive = false, timeout?: number): Promise<T | null> {
    const text = await (await this.ask("POST", path, { ...values, reqformat: body === undefined ? undefined : "json" }, body, timeout, keepalive)).text();
    try { return text ? JSON.parse(text) as T : null; } catch { return null; }
  }

  async remove(path: string, values: Query = {}): Promise<void> {
    await this.ask("DELETE", path, values);
  }

  get user(): string {
    return `/Users/${this.session.userId}`;
  }

  items(values: Query): Promise<Page> {
    return this.get<Page>(`${this.user}/Items`, { Recursive: true, EnableTotalRecordCount: false, ...values });
  }

  item(id: string): Promise<Item> {
    return this.get<Item>(`${this.user}/Items/${id}`);
  }

  setFavorite(id: string, on: boolean) {
    return on ? this.post(`${this.user}/FavoriteItems/${id}`) : this.post(`${this.user}/FavoriteItems/${id}/Delete`);
  }

  setPlayed(id: string, on: boolean) {
    return on ? this.post(`${this.user}/PlayedItems/${id}`) : this.post(`${this.user}/PlayedItems/${id}/Delete`);
  }

  image(id: string, kind: string, tag: string | undefined, width: number): string {
    return `${this.session.server}/Items/${id}/Images/${kind}?${query({ tag, maxWidth: width, quality: 88 })}`;
  }
}

// --- The pictures of a title -----------------------------------------------

export function poster(emby: Emby, item: Item, width = 300): string | null {
  if (item.art?.poster) return item.art.poster;
  if (item.Type === "Episode" && item.SeriesId && item.SeriesPrimaryImageTag) return emby.image(item.SeriesId, "Primary", item.SeriesPrimaryImageTag, width);
  const tag = item.ImageTags?.Primary;
  return tag ? emby.image(item.Id, "Primary", tag, width) : null;
}

export function backdrop(emby: Emby, item: Item, width = 1920): string | null {
  const own = item.BackdropImageTags?.[0];
  if (own) return emby.image(item.Id, "Backdrop", own, width);
  const parent = item.ParentBackdropImageTags?.[0];
  return parent && item.ParentBackdropItemId ? emby.image(item.ParentBackdropItemId, "Backdrop", parent, width) : null;
}

export function logo(emby: Emby, item: Item, width = 640): string | null {
  if (item.art?.logo) return item.art.logo;
  const own = item.ImageTags?.Logo;
  if (own) return emby.image(item.Id, "Logo", own, width);
  return item.ParentLogoItemId && item.ParentLogoImageTag ? emby.image(item.ParentLogoItemId, "Logo", item.ParentLogoImageTag, width) : null;
}

/** The wide picture a card wears: an episode's own still, or what stands behind a title. */
export function wide(emby: Emby, item: Item, width = 640): string | null {
  const still = item.ImageTags?.Thumb;
  if (item.Type === "Episode" && item.ImageTags?.Primary) return emby.image(item.Id, "Primary", item.ImageTags.Primary, width);
  return backdrop(emby, item, width) ?? (still ? emby.image(item.Id, "Thumb", still, width) : null);
}
