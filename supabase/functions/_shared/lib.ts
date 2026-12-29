// Shared helpers for all brain functions.
import { createClient } from 'npm:@supabase/supabase-js@2.45.4';

export const env = (k: string, required = true) => {
  const v = Deno.env.get(k);
  if (required && !v) throw new Error(`missing secret ${k}`);
  return v ?? '';
};

export const db = () => createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'), {
  auth: { persistSession: false },
});

/** Owner settings from kv (set by brain_setup). Loaded once per request by handler() or loadOwner(). */
export const owner = { name: 'the owner', pronouns: 'they', emails: [] as string[], agent: 'their agent' };
export let TZ = Deno.env.get('BRAIN_TIMEZONE') ?? 'UTC';
let ownerAt = 0;

/** Forget the cached settings so the next loadOwner() reads them again (after setup). */
export function ownerReset() { ownerAt = 0; }

export async function loadOwner() {
  if (Date.now() - ownerAt < 60_000) return owner;
  const { data } = await db().from('kv').select('key, value')
    .in('key', ['owner_name', 'owner_pronouns', 'owner_emails', 'agent_name', 'timezone']);
  const v = Object.fromEntries((data ?? []).map((r: { key: string; value: unknown }) => [r.key, r.value]));
  if (typeof v.owner_name === 'string' && v.owner_name.trim()) owner.name = v.owner_name.trim();
  if (['he', 'she', 'they'].includes(v.owner_pronouns as string)) owner.pronouns = v.owner_pronouns as string;
  if (Array.isArray(v.owner_emails)) owner.emails = v.owner_emails.map(String);
  if (typeof v.agent_name === 'string' && v.agent_name.trim()) owner.agent = v.agent_name.trim();
  if (typeof v.timezone === 'string' && v.timezone) TZ = v.timezone;
  ownerAt = Date.now();
  return owner;
}

const PRONOUNS: Record<string, Record<string, string>> = {
  he: { HE: 'he', HIS: 'his', HIM: 'him', HIMSELF: 'himself' },
  she: { HE: 'she', HIS: 'her', HIM: 'her', HIMSELF: 'herself' },
  they: { HE: 'they', HIS: 'their', HIM: 'them', HIMSELF: 'themselves' },
};

/** Fill {{OWNER}}, {{HE}}, {{HIS}}, {{HIM}}, {{HIMSELF}} (and _C capitalised), {{OWNER_EMAILS}}, {{AGENT}}. */
export function render(t: string) {
  const p = PRONOUNS[owner.pronouns] ?? PRONOUNS.they;
  const cap = (x: string) => x.charAt(0).toUpperCase() + x.slice(1);
  return t
    .replaceAll('{{OWNER}}', owner.name)
    .replaceAll('{{OWNER_EMAILS}}', owner.emails.length ? owner.emails.join(', ') : "the owner's own addresses")
    .replaceAll('{{AGENT}}', owner.agent)
    .replace(/\{\{(HE|HIS|HIM|HIMSELF)(_C)?\}\}/g, (_m, k: string, c?: string) => (c ? cap(p[k]) : p[k]));
}

/** Secrets live in the database Vault; functions ask the database to check a value, never hold a copy. */
export async function checkSecret(name: string, value: string | null) {
  if (!value) return false;
  const { data, error } = await db().rpc('check_secret', { p_name: name, p_value: value });
  return !error && data === true;
}

/** Cron calls carry `Authorization: Bearer <brain_cron_secret>`. */
export async function requireCron(req: Request) {
  const token = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
  if (!(await checkSecret('brain_cron_secret', token))) throw new HttpError(401, 'unauthorized');
}

export class HttpError extends Error {
  constructor(public status: number, msg: string) { super(msg); }
}

export function handler(fn: (req: Request) => Promise<Response | unknown>) {
  return async (req: Request) => {
    try {
      await loadOwner();
      const out = await fn(req);
      return out instanceof Response ? out : new Response(render(JSON.stringify(out ?? { ok: true })), { headers: { 'content-type': 'application/json' } });
    } catch (e) {
      const status = e instanceof HttpError ? e.status : 500;
      console.error(e);
      return Response.json({ error: String((e as Error).message ?? e) }, { status });
    }
  };
}

export const fmtDate = (iso: string | Date, opts: Intl.DateTimeFormatOptions = { month: 'short', day: 'numeric' }) =>
  new Date(iso).toLocaleDateString('en-US', { timeZone: TZ, ...opts });

export const fmtTime = (iso: string | Date) =>
  new Date(iso).toLocaleTimeString('en-US', { timeZone: TZ, hour: 'numeric', minute: '2-digit' });
