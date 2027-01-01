import { client, deviceId, EmbyError, query, request } from "./api";
import type { Session } from "./types";

const CONNECT = "https://connect.emby.media/service";

export type ConnectUser = { id: string; token: string; name: string };
export type ConnectServer = { id: string; name: string; key: string; addresses: string[] };

/** Why a sign-in didn't go through, in a word the screen has a sentence for. */
export type Refusal = "password" | "network" | "unreachable";
export class SignInError extends Error {
  constructor(readonly reason: Refusal) {
    super(reason);
    this.name = "SignInError";
  }
}

const application = () => `${client.name}/${client.version}`;
const identity = () => `MediaBrowser Client="${client.name}", Device="${client.device}", DeviceId="${deviceId()}", Version="${client.version}"`;
const form = (values: Record<string, string>) => ({
  method: "POST",
  headers: { "X-Application": application(), Accept: "application/json", "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8" },
  body: query(values)
});

function userOf(data: { AccessToken?: string; User?: { Id?: string | number; Name?: string } } | null): ConnectUser {
  if (!data?.AccessToken || data.User?.Id == null) throw new SignInError("network");
  return { id: String(data.User.Id), token: data.AccessToken, name: data.User.Name ?? "" };
}

export async function signInToConnect(name: string, password: string): Promise<ConnectUser> {
  let answer: Response;
  try {
    answer = await request(`${CONNECT}/user/authenticate`, form({ nameOrEmail: name.trim(), rawpw: password }));
  } catch { throw new SignInError("network"); }
  if (answer.status === 401 || answer.status === 400) throw new SignInError("password");
  if (!answer.ok) throw new SignInError("network");
  return userOf(await answer.json().catch(() => null));
}

// --- Signing in with a code, from a phone ----------------------------------

/** A code to enter at emby.media/pin. */
export async function newCode(): Promise<string> {
  const answer = await request(`${CONNECT}/pin`, form({ deviceId: deviceId() }));
  const data = await answer.json().catch(() => null) as { Pin?: string } | null;
  if (!answer.ok || !data?.Pin) throw new SignInError("network");
  return data.Pin;
}

export async function codeState(pin: string): Promise<"waiting" | "confirmed" | "expired"> {
  const answer = await request(`${CONNECT}/pin?${query({ deviceId: deviceId(), pin })}`, { headers: { "X-Application": application(), Accept: "application/json" } });
  if (!answer.ok) return answer.status === 404 || answer.status === 400 ? "expired" : "waiting";
  const data = await answer.json().catch(() => null) as { IsConfirmed?: boolean; IsExpired?: boolean } | null;
  return data?.IsConfirmed ? "confirmed" : data?.IsExpired ? "expired" : "waiting";
}

export async function useCode(pin: string): Promise<ConnectUser> {
  const answer = await request(`${CONNECT}/pin/authenticate`, form({ deviceId: deviceId(), pin }));
  const data = await answer.json().catch(() => null) as { UserId?: string | number; AccessToken?: string } | null;
  if (!answer.ok || !data?.AccessToken || data.UserId == null) throw new SignInError("network");
  return { id: String(data.UserId), token: data.AccessToken, name: "" };
}

// --- The servers of an account ---------------------------------------------

/** Every way an address may be meant: as it is, or with https and then http before it. */
export function addressesOf(...said: (string | undefined)[]): string[] {
  const found: string[] = [];
  for (const one of said) {
    const clean = (one ?? "").trim().replace(/[?#].*$/, "").replace(/\/+$/, "");
    if (!clean) continue;
    for (const full of /^https?:\/\//i.test(clean) ? [clean] : [`https://${clean}`, `http://${clean}`]) {
      if (!found.some(other => other.toLowerCase() === full.toLowerCase())) found.push(full);
    }
  }
  return found;
}

type SaidServer = { Id?: string | number; SystemId?: string; Name?: string; AccessKey?: string; Url?: string; LocalAddress?: string };

export async function serversOf(user: ConnectUser): Promise<ConnectServer[]> {
  let answer: Response;
  try {
    answer = await request(`${CONNECT}/servers?${query({ userId: user.id })}`, {
      headers: { "X-Application": application(), "X-Connect-UserToken": user.token, Accept: "application/json" }
    });
  } catch { throw new SignInError("network"); }
  if (!answer.ok) throw new SignInError("network");
  const data = await answer.json().catch(() => null) as SaidServer[] | null;
  return (Array.isArray(data) ? data : []).filter(one => one?.AccessKey).map(one => ({
    id: String(one.SystemId ?? one.Id ?? ""),
    name: one.Name ?? "",
    key: one.AccessKey!,
    addresses: addressesOf(one.Url, one.LocalAddress)
  }));
}

/** Trades the account's key to [server] for a sign-in there, at the first of its addresses that answers. */
export async function openServer(server: ConnectServer, user: ConnectUser): Promise<Session> {
  for (const address of server.addresses) {
    for (const base of baseOf(address)) {
      try {
        const answer = await request(`${base}/Connect/Exchange?${query({ format: "json", ConnectUserId: user.id })}`, {
          headers: { "X-Emby-Token": server.key, "X-Emby-Authorization": identity(), Accept: "application/json" }
        }, 10_000);
        if (!answer.ok) continue;
        const data = await answer.json() as { LocalUserId?: string; AccessToken?: string };
        if (!data.LocalUserId || !data.AccessToken) continue;
        const session: Session = { server: base, serverName: server.name, userId: data.LocalUserId, userName: user.name, token: data.AccessToken };
        return { ...session, userName: await nameOf(session) || user.name };
      } catch { /* the next way in */ }
    }
  }
  throw new SignInError("unreachable");
}

const baseOf = (address: string) => /\/emby$/i.test(address) ? [address] : [`${address}/emby`, address];

async function nameOf(session: Session): Promise<string> {
  try {
    const answer = await request(`${session.server}/Users/${session.userId}?${query({ "X-Emby-Token": session.token })}`);
    return answer.ok ? (await answer.json() as { Name?: string }).Name ?? "" : "";
  } catch { return ""; }
}

/** Signs in on a server by its address, for one that isn't linked to Emby Connect. */
export async function signInAt(address: string, name: string, password: string): Promise<Session> {
  for (const base of addressesOf(address).flatMap(baseOf)) {
    let answer: Response;
    try {
      answer = await request(`${base}/Users/AuthenticateByName`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "X-Emby-Authorization": identity() },
        body: JSON.stringify({ Username: name.trim(), Pw: password })
      }, 10_000);
    } catch { continue; }
    if (answer.status === 401 || answer.status === 403) throw new SignInError("password");
    if (!answer.ok) continue;
    const data = await answer.json().catch(() => null) as { AccessToken?: string; User?: { Id?: string; Name?: string } } | null;
    if (!data?.AccessToken || !data.User?.Id) continue;
    return { server: base, serverName: await serverName(base), userId: data.User.Id, userName: data.User.Name ?? name, token: data.AccessToken };
  }
  throw new SignInError("unreachable");
}

async function serverName(base: string): Promise<string> {
  try {
    return (await (await request(`${base}/System/Info/Public`)).json() as { ServerName?: string }).ServerName ?? "";
  } catch { return ""; }
}

// --- What is kept on the TV ------------------------------------------------

const KEY = "boo.session";
export function keptSession(): Session | null {
  try {
    const kept = JSON.parse(localStorage.getItem(KEY) ?? "null") as Session | null;
    return kept?.token && kept.server ? kept : null;
  } catch { return null; }
}
export function keepSession(session: Session | null) {
  if (session) localStorage.setItem(KEY, JSON.stringify(session));
  else localStorage.removeItem(KEY);
}

export { EmbyError };
