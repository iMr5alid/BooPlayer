import { useEffect, useRef, useState, type FormEvent } from "react";
import { codeState, type ConnectServer, type ConnectUser, newCode, openServer, type Refusal, serversOf, signInAt, SignInError, signInToConnect, useCode } from "../emby/connect";
import type { Session } from "../emby/types";
import { rtl, setLanguage } from "../language";
import { setSettings } from "../store";
import { focusIn, KEY, useKeys, useScope } from "../ui/focus";
import { Avatar, Button, Spinner } from "../ui/parts";
import { platformBack } from "../hopper/platform/back";
import { cleanCode, TRIAL_SERVER } from "../trial";
import { t } from "../words";

type Step = { name: "how" } | { name: "code" } | { name: "connect" } | { name: "address" } | { name: "servers"; user: ConnectUser; servers: ConnectServer[] };

const WHY: Record<Refusal, string> = { password: t.wrongPassword, network: t.noInternet, unreachable: t.unreachable };
const why = (error: unknown) => WHY[error instanceof SignInError ? error.reason : "network"];

export function Login({ onDone }: { onDone: (session: Session) => void }) {
  const [step, setStep] = useState<Step>({ name: "how" }), [busy, setBusy] = useState(false), [wrong, setWrong] = useState<string | null>(null);
  const root = useRef<HTMLDivElement>(null);
  useScope(root);
  useEffect(() => { if (!busy) focusIn(root.current); }, [step, busy]);
  useKeys(key => {
    if (key !== KEY.back) return;
    if (step.name === "how") platformBack(); else { setWrong(null); setStep({ name: "how" }); }
    return true;
  });
  const act = (work: () => Promise<void>) => {
    setBusy(true); setWrong(null);
    void work().catch(error => setWrong(why(error))).finally(() => setBusy(false));
  };
  const withUser = async (user: ConnectUser) => {
    const servers = await serversOf(user);
    if (!servers.length) { setWrong(t.noServers); return; }
    if (servers.length === 1) onDone(await openServer(servers[0], user));
    else setStep({ name: "servers", user, servers });
  };
  return (
    <div className="login" ref={root} data-scope="">
      <img className="sign" src="./boa.png" alt="Boa" />
      {step.name === "how" && (
        <div className="ways">
          <h1>{t.signIn}</h1>
          <div data-row=""><Button main first icon="monitor-duotone" onPress={() => setStep({ name: "code" })}>{t.withCode}</Button></div>
          <div data-row=""><Button icon="user-duotone" onPress={() => setStep({ name: "connect" })}>{t.withPassword}</Button></div>
          <div data-row=""><Button icon="sliders-horizontal-duotone" onPress={() => setStep({ name: "address" })}>{t.byAddress}</Button></div>
          <OtherLanguage />
        </div>
      )}
      {step.name === "code" && <Code onUser={user => act(() => withUser(user))} onWrong={setWrong} busy={busy} />}
      {step.name === "connect" && <Form key="connect" title={t.connect} busy={busy} fields={[["name", t.email, "email"], ["password", t.password, "password"]]} onSend={values => act(async () => withUser(await signInToConnect(values.name, values.password)))} />}
      {step.name === "address" && <Form key="address" title={t.byAddress} busy={busy} fields={[["address", t.address, "url"], ["name", t.userName, "text"], ["password", t.password, "password"]]} onSend={values => act(async () => onDone(await signInAt(values.address, values.name, values.password)))} />}
      {step.name === "servers" && (
        <div className="ways"><h1>{t.pickServer}</h1>{step.servers.map((server, at) => <div key={server.id + at} data-row=""><Button first={at === 0} icon="television-duotone" disabled={busy} onPress={() => act(async () => onDone(await openServer(server, step.user)))}>{server.name}</Button></div>)}</div>
      )}
      {busy && step.name !== "code" && <Spinner />}
      {wrong && <p className="wrong" role="alert">{wrong}</p>}
    </div>
  );
}

/** Whoever can't read this page can at least read the name of their language. */
const OtherLanguage = () => <div className="tongue" data-row=""><Button icon="translate-duotone" onPress={() => setLanguage(rtl ? "en" : "ar")}>{rtl ? "English" : "العربية"}</Button></div>;

/** A testers' build has one way in: the code they were given, which is an account on their server. */
export function TrialLogin({ onDone }: { onDone: (session: Session) => void }) {
  const [busy, setBusy] = useState(false), [wrong, setWrong] = useState<string | null>(null);
  const root = useRef<HTMLDivElement>(null);
  useScope(root);
  useEffect(() => { if (!busy) focusIn(root.current); }, [busy]);
  useKeys(key => { if (key !== KEY.back) return; platformBack(); return true; });
  const enter = (typed: string) => {
    const code = cleanCode(typed);
    if (!code) return;
    setBusy(true); setWrong(null);
    signInAt(TRIAL_SERVER, code, code).then(onDone, error => {
      setWrong(error instanceof SignInError && error.reason === "password" ? t.wrongTrialCode : t.trialNoAnswer);
      setBusy(false);
    });
  };
  return (
    <div className="login" ref={root} data-scope="">
      <img className="sign" src="./boa.png" alt="Boa" />
      <Form title={t.trialCode} busy={busy} fields={[["code", t.trialCodeHelp, "text"]]} onSend={values => enter(values.code)} send={t.enter} />
      <OtherLanguage />
      {busy && <Spinner />}
      {wrong && <p className="wrong" role="alert">{wrong}</p>}
    </div>
  );
}

export function TrialOver() {
  const root = useRef<HTMLDivElement>(null);
  useScope(root);
  useKeys(key => { if (key !== KEY.back) return; platformBack(); return true; });
  return (
    <div className="login" ref={root} data-scope="">
      <img className="sign" src="./boa.png" alt="Boa" />
      <div className="ways"><h1>{t.trialOver}</h1><p className="soft">{t.trialThanks}</p></div>
    </div>
  );
}

/** A code to enter on a phone, which is easier than writing a password with a remote. */
function Code({ onUser, onWrong, busy }: { onUser: (user: ConnectUser) => void; onWrong: (words: string) => void; busy: boolean }) {
  const [pin, setPin] = useState<string | null>(null), latest = useRef(onUser), [round, setRound] = useState(0);
  latest.current = onUser;
  useEffect(() => {
    let live = true, timer = 0;
    setPin(null);
    const ask = async (code: string) => {
      if (!live) return;
      const state = await codeState(code).catch(() => "waiting" as const);
      if (!live) return;
      if (state === "expired") { setRound(value => value + 1); return; }
      if (state === "confirmed") {
        try { latest.current(await useCode(code)); } catch (error) { onWrong(why(error)); }
        return;
      }
      timer = window.setTimeout(() => void ask(code), 3000);
    };
    newCode().then(code => { if (live) { setPin(code); void ask(code); } }, error => { if (live) onWrong(why(error)); });
    return () => { live = false; window.clearTimeout(timer); };
  }, [onWrong, round]);
  return (
    <div className="code">
      <p>{t.codeHelp}</p>
      <b dir="ltr">emby.media/pin</b>
      {pin ? <strong dir="ltr">{pin}</strong> : <Spinner />}
      <p className="soft">{busy ? t.working : t.codeWaiting}</p>
    </div>
  );
}

type Field = [name: string, label: string, type: string];

function Form({ title, fields, onSend, busy, send: word = t.signIn }: { title: string; fields: Field[]; onSend: (values: Record<string, string>) => void; busy: boolean; send?: string }) {
  const [values, setValues] = useState<Record<string, string>>(() => Object.fromEntries(fields.map(([name]) => [name, ""])));
  const ref = useRef<HTMLFormElement>(null);
  const send = (event?: FormEvent) => { event?.preventDefault(); if (!busy && fields.every(([name, , type]) => type === "password" || values[name].trim())) onSend(values); };
  // Done on the TV's keyboard goes on to the next one.
  useKeys(key => {
    if (key !== KEY.ok || !(document.activeElement instanceof HTMLInputElement)) return;
    const all = Array.from(ref.current?.querySelectorAll<HTMLElement>("input,button") ?? []), at = all.indexOf(document.activeElement);
    if (!document.activeElement.value && document.activeElement.type !== "password") return;
    const next = all[at + 1];
    if (next instanceof HTMLButtonElement) { document.activeElement.blur(); send(); } else next?.focus();
    return true;
  });
  return (
    <form className="ways form" ref={ref} onSubmit={send}>
      <h1>{title}</h1>
      {fields.map(([name, label, type], at) => (
        <label key={name} data-row=""><span>{label}</span>
          <input tabIndex={-1} data-f={at === 0 ? "first" : ""} dir="ltr" type={type === "password" ? "password" : "text"} inputMode={type === "email" ? "email" : type === "url" ? "url" : undefined}
            autoComplete="off" autoCapitalize="none" spellCheck={false} value={values[name]} onChange={event => setValues(old => ({ ...old, [name]: event.target.value }))} />
        </label>
      ))}
      <div data-row=""><Button main disabled={busy} onPress={() => send()}>{word}</Button></div>
    </form>
  );
}

// --- Who sits before the TV -----------------------------------------------------

export const AVATARS = ["m", "f"].flatMap(kind => Array.from({ length: 12 }, (_, at) => `${kind}${at + 1}`));

export function ViewerForm({ name: before, avatar: worn, onDone, fresh }: { name: string; avatar: string; onDone: (change: { name: string; avatar: string } | null) => void; fresh?: boolean }) {
  const [name, setName] = useState(before), [avatar, setAvatar] = useState(worn);
  return (
    <div className="viewerform">
      <h1>{t.nameQuestion}</h1>
      <div data-row=""><input tabIndex={-1} data-f="first" dir="auto" type="text" maxLength={24} placeholder={t.yourName} value={name} onChange={event => setName(event.target.value)} autoComplete="off" spellCheck={false} /></div>
      <h2>{t.pickAvatar}</h2>
      {[0, 1].map(line => (
        <div key={line} className="avatars" data-row="near">
          {AVATARS.slice(line * 12, line * 12 + 12).map(one => (
            <button key={one} type="button" tabIndex={-1} data-f="" className={one === avatar ? "on" : ""} aria-label={one} onClick={() => setAvatar(one === avatar ? "" : one)}><Avatar name={name} avatar={one} size={116} /></button>
          ))}
        </div>
      ))}
      <div className="buttons" data-row="">
        <Button main disabled={!name.trim() && !avatar} onPress={() => onDone({ name: name.trim(), avatar })}>{fresh ? t.continue : t.save}</Button>
        <Button onPress={() => onDone(null)}>{fresh ? t.skip : t.back}</Button>
      </div>
    </div>
  );
}

export function Welcome({ session }: { session: Session }) {
  const root = useRef<HTMLDivElement>(null), [hello, setHello] = useState<string | null>(null);
  useScope(root);
  const done = (change: { name: string; avatar: string } | null) => {
    if (!change) { setSettings({ greeted: true }); return; }
    setHello(change.name || session.userName);
    window.setTimeout(() => setSettings({ ...change, greeted: true }), 1700);
  };
  return (
    <div className="login welcome" ref={root} data-scope="">
      {hello != null ? <h1 className="hello" dir="auto">{t.welcome} {hello}</h1> : <ViewerForm fresh name={session.userName} avatar="" onDone={done} />}
    </div>
  );
}
