/**
 * What the server says to this TV: the notices of the subtitle sync, and that a
 * title changed somewhere else.
 */
import { deviceId, type Emby, query } from "./emby/api";
import { patchUserData } from "./store";
import { oneLanguage } from "./words";

type Message = { MessageType?: string; Data?: unknown };
type Said = { Name?: string; Arguments?: Record<string, string> };

/** A notice as one line: its text, or its heading when it has no more to say. */
export function noticeOf(message: Message): string | null {
  const said = message.Data as Said | undefined;
  if (message.MessageType !== "GeneralCommand" || said?.Name !== "DisplayMessage") return null;
  const clean = (words: string | undefined) => (words ?? "").replace(/\s+/g, " ").trim();
  const head = clean(said.Arguments?.Header), text = clean(said.Arguments?.Text);
  return oneLanguage(text || head) || null;
}

export function listen(emby: Emby, say: (words: string) => void): () => void {
  let socket: WebSocket | null = null, closed = false, wait = 2000, timer = 0, beat = 0;
  void emby.post("/Sessions/Capabilities/Full", { PlayableMediaTypes: ["Video"], SupportedCommands: ["DisplayMessage"], SupportsMediaControl: true }).catch(() => undefined);
  const open = () => {
    if (closed) return;
    const base = emby.session.server.replace(/\/emby$/i, "").replace(/^http/i, "ws");
    socket = new WebSocket(`${base}/embywebsocket?${query({ api_key: emby.session.token, deviceId: deviceId() })}`);
    socket.onopen = () => { wait = 2000; beat = window.setInterval(() => socket?.readyState === WebSocket.OPEN && socket.send(JSON.stringify({ MessageType: "KeepAlive" })), 30_000); };
    socket.onmessage = event => {
      let message: Message;
      try { message = JSON.parse(String(event.data)); } catch { return; }
      const notice = noticeOf(message);
      if (notice) say(notice);
      if (message.MessageType === "UserDataChanged") {
        const list = (message.Data as { UserDataList?: { ItemId?: string; Played?: boolean; IsFavorite?: boolean; PlaybackPositionTicks?: number; UnplayedItemCount?: number }[] } | undefined)?.UserDataList ?? [];
        for (const { ItemId, Played, IsFavorite, PlaybackPositionTicks, UnplayedItemCount } of list) {
          if (ItemId) patchUserData(ItemId, { Played, IsFavorite, PlaybackPositionTicks, ...(UnplayedItemCount == null ? {} : { UnplayedItemCount }) });
        }
      }
    };
    socket.onclose = () => {
      window.clearInterval(beat);
      if (closed) return;
      timer = window.setTimeout(open, wait);
      wait = Math.min(60_000, wait * 2);
    };
  };
  open();
  return () => { closed = true; window.clearTimeout(timer); window.clearInterval(beat); socket?.close(); };
}
