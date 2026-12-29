"""Turn the live schema dump into a clean, generic baseline for new installs.

Input: ddl1.json (live DDL by section). Output: baseline.json (same sections) and
00000000000000_baseline.sql. Every change is a named, asserted replacement so a
silent miss fails loudly.
"""
import json, re, sys

d = json.load(open("ddl1.json"))
# sequence-backed defaults become serial columns, so a blank database creates its own sequences
d["tables"] = [re.sub(r"(\S+) integer default nextval\('[^']+'::regclass\)", r"\1 serial",
               re.sub(r"(\S+) bigint default nextval\('[^']+'::regclass\)", r"\1 bigserial", t)) for t in d["tables"]]

SETTINGS_SQL = r"""
-- Owner settings. Everything personal lives in kv, set once by `brain_setup()`.
create or replace function public.brain_setting(p_key text, p_default jsonb default null)
 returns jsonb language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce((select value from kv where key = p_key), p_default) $$;

create or replace function public.brain_tz()
 returns text language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce(brain_setting('timezone') #>> '{}', 'UTC') $$;

create or replace function public.brain_owner_name()
 returns text language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce(brain_setting('owner_name') #>> '{}', 'the owner') $$;

create or replace function public.brain_owner_aliases()
 returns text[] language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce(array(select lower(jsonb_array_elements_text(brain_setting('owner_aliases', '[]')))), '{}')
          || array[lower(brain_owner_name())] $$;

create or replace function public.brain_school()
 returns text language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce(brain_setting('school_entity') #>> '{}', '') $$;

create or replace function public.brain_school_names()
 returns text[] language sql stable set search_path to 'public', 'pg_temp' as
$$ select coalesce(array(select lower(jsonb_array_elements_text(brain_setting('school_names', '[]')))), '{}')
          || array[brain_school()] $$;
"""

DROP_FUNCS = {"brain_import_classcards"}

n_tz = 0


def fname(s):
    m = re.search(r"FUNCTION public\.(\w+)", s)
    return m.group(1) if m else None


def must(s, old, new, name, count=None):
    c = s.count(old)
    if c == 0 or (count is not None and c != count):
        sys.exit(f"replacement missing in {name}: {old!r} (found {c})")
    return s.replace(old, new)


def generic(s, name):
    global n_tz
    # timezone
    c = s.count("'America/New_York'")
    n_tz += c
    s = s.replace("'America/New_York'", "brain_tz()")
    if name in ("to_ny_date", "diary_day"):
        s = must(s, " IMMUTABLE", " STABLE", name)
    # owner name inside string literals
    if name == "brain_match_entity":
        s = must(s, "if n in ('me', 'i', 'myself', 'nachiket', 'nachiket dev', 'dev, nachiket') or alt = 'nachiket dev' then",
                 "if n in ('me', 'i', 'myself') or n = any(brain_owner_aliases()) or alt = any(brain_owner_aliases()) then", name)
    if name == "brain_extract_static":
        s = must(s, "'ABOUT NACHIKET (background", "'ABOUT ' || upper(brain_owner_name()) || ' (background", name)
    s = re.sub(r"Nachiket", "' || brain_owner_name() || '", s)
    # school / roster
    if name == "roster_only_ids":
        s = must(s, "'hbs_classcards'", "'roster'", name)
    if name == "brain_warm_paths":
        s = must(s, "'hbs', exists", "'school', exists", name)
        s = must(s, "g.dst = 'hbs'", "g.dst = brain_school()", name)
        s = re.sub(r"\(HBS, IIT, ITC\)", "(school, past employers)", s)
    if name == "brain_auto_outreach":
        s = must(s, "lower(o.firm) in ('hbs', 'harvard business school')", "lower(o.firm) = any(brain_school_names())", name)
        s = s.replace("'dst', 'hbs'", "'dst', brain_school()")
    if name == "brain_compiler_health":
        s = must(s, "coalesce(to_char(last.started_at at time zone brain_tz(), 'HH12:MI am'), 'never'), coalesce(last.status, '')),",
                 "coalesce(to_char(last.started_at at time zone brain_tz(), 'HH12:MI am'), 'never'), coalesce(' (' || last.status || ')', '')),", name)
        s = must(s, "failed; last run %s %s.'", "failed; last run %s%s.'", name)
        s = must(s, "alerts := alerts || format('No successful compile run since %s.', coalesce(to_char(last_ok at time zone brain_tz(), 'Mon DD HH12:MI am'), 'ever'));",
                 "alerts := alerts || case when last_ok is null then 'The compiler has not run yet. Check that the brain-compiler schedule is on and GEMINI_API_KEY is set.' else format('No successful compile run since %s.', to_char(last_ok at time zone brain_tz(), 'Mon DD HH12:MI am')) end;", name)
    if "'box:career'" in s and name != "brain_extract_static":  # firm pursuits default to a career box only if one exists
        s = s.replace("'box:career'", "(select g.id from goals g where g.id = 'box:career')")
    if name == "brain_daily_brief_core":
        s = must(s, "to_char(d, 'Day, Mon DD')", "to_char(d, 'FMDay, Mon FMDD')", name)
    return s


RENAMES = [  # applied to every statement, schema-wide
    ("p_hbs_email_cursor", "p_email_cursor"), ("hbs_email_cursor", "email_cursor"), ("'hbs_email'", "'email'"),
    ("'hbs_section'", "'section'"),
    ("ARRAY['instinct'::text, 'muse'::text, 'claude'::text]", "ARRAY['instinct'::text, 'muse'::text, 'agent'::text, 'claude'::text]"),
    ("if ag not in ('instinct', 'muse') then raise exception 'agent must be instinct or muse'; end if;",
     "if ag not in ('agent', 'instinct', 'muse') then raise exception 'agent must be agent'; end if;"),
]
for k, arr in d.items():
    d[k] = [s for s in (arr or [])]
    for i, s in enumerate(d[k]):
        for a, b in RENAMES:
            s = s.replace(a, b)
        d[k][i] = s
out = {k: list(v or []) for k, v in d.items()}
out["functions"] = []
for s in d["functions"]:
    n = fname(s)
    if n in DROP_FUNCS:
        continue
    out["functions"].append(generic(s, n))
out["views"] = [generic(s, "view") for s in d["views"]]

left = [fname(s) or "view" for s in out["functions"] + out["views"]
        if re.search(r"(?i)nachiket|hbs_classcards|America/New_York|hbs_email|hbs_section", s)]
if left:
    sys.exit(f"still personal: {left}")

out["settings"] = [SETTINGS_SQL]
json.dump(out, open("baseline.json", "w"))
print(f"timezone literals replaced: {n_tz}; functions: {len(out['functions'])}")

SETUP_SQL = r"""
-- One call configures a new brain. Safe to run again to change settings.
-- select brain_setup('{"owner_name": "Alex Rivera", "timezone": "America/Chicago", "owner_pronouns": "she", "owner_emails": ["alex@example.com"],
--                      "owner_aliases": ["alex"], "school_entity": "state-u", "school_names": ["State University"]}');
create or replace function public.brain_setup(p jsonb)
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare k text; tz text := coalesce(p->>'timezone', 'UTC');
begin
  if p->>'owner_name' is null or length(trim(p->>'owner_name')) = 0 then
    raise exception 'brain_setup needs owner_name';
  end if;
  if not exists (select 1 from pg_timezone_names where name = tz) then
    raise exception 'unknown timezone %, use a name like America/New_York', tz;
  end if;
  foreach k in array array['owner_name', 'owner_aliases', 'owner_pronouns', 'owner_emails', 'timezone', 'school_entity', 'school_names', 'agent_name'] loop
    if p ? k then
      insert into kv(key, value) values (k, p->k) on conflict (key) do update set value = excluded.value;
    end if;
  end loop;
  insert into entities(id, type, name, aliases, summary)
  values ('me', 'person', p->>'owner_name', coalesce(p->'owner_aliases', '[]'), 'The owner of this brain.')
  on conflict (id) do update set name = excluded.name, aliases = excluded.aliases, updated_at = now();
  if coalesce(p->>'school_entity', '') <> '' then
    insert into entities(id, type, name, aliases)
    values (p->>'school_entity', 'org', coalesce(p->'school_names'->>0, p->>'school_entity'), coalesce(p->'school_names', '[]'))
    on conflict (id) do nothing;
  end if;
  return jsonb_build_object('owner', p->>'owner_name', 'timezone', tz, 'today', ny_today());
end $$;

-- Defaults that are not personal. Cursors and ids are created by the functions that use them.
insert into kv(key, value) values
  ('intelligence_layer', '"gemini"'),
  ('gemini_model_rich', '"gemini-3.5-flash"'),
  ('calendar_exclude', '[]'),
  ('bee_skip_calendar', '[]'),
  ('goal_session_patterns', '{}'),
  ('org_email_domains', '{}')
on conflict (key) do nothing;

-- Schedules. Called by the installer after the Vault secrets exist; safe to run again.
create or replace function public.brain_schedule_jobs(p_modules text[] default array['gmail'])
 returns text[] language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare done text[] := '{}';
begin
  perform cron.schedule('brain-poll', '*/15 * * * *', $c$ select brain_call('poll') $c$);
  perform cron.schedule('brain-compiler', '*/5 * * * *', $c$ select brain_call_body('compiler', '{"skip_email": true}'::jsonb) $c$);
  perform cron.schedule('brain-followups', '47 * * * *', $c$ select brain_call_body('compiler', '{"action": "followups"}'::jsonb) $c$);
  perform cron.schedule('brain-agents', '7 * * * *', $c$ select brain_call('agents') $c$);
  done := array['brain-poll', 'brain-compiler', 'brain-followups', 'brain-agents'];
  if 'gmail' = any(p_modules) then
    perform cron.schedule('brain-compiler-email', '2,32 * * * *', $c$ select brain_call_body('compiler', '{"max_events": 0, "max_threads": 12}'::jsonb) $c$);
    done := array_append(done, 'brain-compiler-email');
  end if;
  return done;
end $$;
"""

EXT_SQL = r"""
-- Extensions (Supabase has these available; enable them on a new project).
create extension if not exists pg_trgm schema extensions;
create extension if not exists pgcrypto schema extensions;
create extension if not exists "uuid-ossp" schema extensions;
do $$ begin create extension if not exists pg_net; exception when others then raise notice 'pg_net: %', sqlerrm; end $$;
do $$ begin create extension if not exists pg_cron; exception when others then raise notice 'pg_cron: %', sqlerrm; end $$;
set check_function_bodies = off;
"""

out["setup"] = [SETUP_SQL]
json.dump(out, open("baseline.json", "w"))

ORDER = ["settings", "seqs", "tables", "cons_nonfk", "cons_fk", "indexes", "functions", "views", "triggers", "rls", "setup"]
parts = ["-- Second Brain baseline schema. Generated from a running install; apply to an empty Supabase project.\n", EXT_SQL]
for k in ORDER:
    parts.append(f"\n-- ===== {k} =====\n")
    parts += [s.rstrip() + ("\n" if s.rstrip().endswith(";") else ";\n") for s in out.get(k) or []]
open("00000000000000_baseline.sql", "w").write("\n".join(parts))
print("wrote 00000000000000_baseline.sql")

INSTALL_SQL = r"""
-- ===== Security: only the server (service_role) may call functions or read tables =====
alter table public.agent_asks enable row level security;
alter table public.agent_flags enable row level security;
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to service_role;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;

-- ===== Install and doctor (called by ./install.sh with the service_role key) =====
create or replace function public.brain_secret_ensure(p_name text, p_value text default null)
 returns text language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare v text; sid uuid;
begin
  select id, decrypted_secret into sid, v from vault.decrypted_secrets where name = p_name;
  if sid is null then
    v := coalesce(p_value, encode(extensions.gen_random_bytes(32), 'hex'));
    perform vault.create_secret(v, p_name);
  elsif p_value is not null and p_value <> v then
    perform vault.update_secret(sid, p_value);
    v := p_value;
  end if;
  return v;
end $$;

create or replace function public.brain_install(p_project_url text, p_modules text[] default '{}')
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare url text := rtrim(p_project_url, '/'); out jsonb; jobs text[];
begin
  if url !~ '^https://[a-z0-9]+\.supabase\.co$' then
    raise exception 'project url should look like https://<ref>.supabase.co, got %', p_project_url;
  end if;
  perform brain_secret_ensure('brain_project_url', url);
  perform brain_secret_ensure('brain_cron_secret');
  out := jsonb_build_object(
    'connector_url', url || '/functions/v1/brain-mcp/' || brain_secret_ensure('brain_mcp_secret'),
    'ingest_secret', brain_secret_ensure('brain_ingest_secret'));
  if 'agent' = any(p_modules) then
    out := out || jsonb_build_object('agent_url', url || '/functions/v1/agent-mcp',
                                     'agent_key', brain_secret_ensure('brain_agent_secret'));
  end if;
  if 'gmail' = any(p_modules) then
    out := out || jsonb_build_object('gmail_bridge_secret', brain_secret_ensure('brain_gmail_bridge_secret'));
  end if;
  begin
    jobs := brain_schedule_jobs(p_modules);
  exception when others then
    jobs := array['pg_cron is not enabled: ' || sqlerrm];
  end;
  insert into kv(key, value) values ('installed_modules', to_jsonb(p_modules))
  on conflict (key) do update set value = excluded.value;
  return out || jsonb_build_object('schedules', to_jsonb(jobs));
end $$;

create or replace function public.brain_doctor()
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare r jsonb := '[]'; mods text[] := coalesce(array(select jsonb_array_elements_text(brain_setting('installed_modules', '[]'))), '{}');
  need text[] := array['brain_project_url', 'brain_cron_secret', 'brain_mcp_secret', 'brain_ingest_secret'];
  s text; n int; last_ok timestamptz; last_run record;
begin
  -- settings
  r := r || jsonb_build_object('check', 'owner set up', 'ok', brain_setting('owner_name') is not null,
    'detail', coalesce(brain_owner_name() || ', ' || brain_tz(), 'not set'),
    'fix', 'Run the setup conversation in Claude, or: select brain_setup(''{"owner_name": "Your Name", "timezone": "America/New_York"}'')');
  -- secrets
  if 'agent' = any(mods) then need := array_append(need, 'brain_agent_secret'); end if;
  if 'gmail' = any(mods) then need := need || array['brain_gmail_bridge_secret', 'brain_gmail_bridge_url']; end if;
  foreach s in array need loop
    r := r || jsonb_build_object('check', 'secret ' || s, 'ok', exists (select 1 from vault.decrypted_secrets where name = s),
      'fix', case when s = 'brain_gmail_bridge_url' then 'Deploy the Gmail bridge (docs/gmail.md), then ./install.sh gmail-url <url>'
                  else 'Run ./install.sh again' end);
  end loop;
  -- schedules
  begin
    select count(*) into n from cron.job where jobname like 'brain-%' and active;
    r := r || jsonb_build_object('check', 'schedules', 'ok', n >= 4, 'detail', n || ' active',
      'fix', 'Enable pg_cron (Database, Extensions), then ./install.sh again');
  exception when others then
    r := r || jsonb_build_object('check', 'schedules', 'ok', false, 'detail', 'pg_cron not enabled',
      'fix', 'Enable pg_cron and pg_net in Database, Extensions, then ./install.sh again');
  end;
  -- recent calls from the database to the functions
  begin
    execute $q$ select count(*) filter (where status_code between 200 and 299), count(*) from net._http_response
                where created > now() - interval '2 hours' $q$ into n, s;
    r := r || jsonb_build_object('check', 'function calls (2 h)', 'ok', n > 0 or s::int = 0,
      'detail', n || ' ok of ' || s, 'fix', 'Deploy the functions (./install.sh) and check GEMINI_API_KEY with: supabase secrets list');
  exception when others then null;
  end;
  -- compiler
  select max(started_at) filter (where status = 'ok') into last_ok from runs where agent in ('compiler', 'followups');
  r := r || jsonb_build_object('check', 'compiler', 'ok', last_ok is not null and last_ok > now() - interval '3 hours'
      or not exists (select 1 from raw_events where status = 'pending'),
    'detail', brain_compiler_health()->>'line',
    'fix', 'Needs GEMINI_API_KEY (free at aistudio.google.com): supabase secrets set GEMINI_API_KEY=...');
  return jsonb_build_object('ok', not exists (select 1 from jsonb_array_elements(r) e where not (e->>'ok')::boolean), 'checks', r);
end $$;

revoke execute on function public.brain_secret_ensure(text, text), public.brain_install(text, text[]), public.brain_doctor()
  from public, anon, authenticated;
grant execute on function public.brain_secret_ensure(text, text), public.brain_install(text, text[]), public.brain_doctor()
  to service_role;
"""

out["install"] = [INSTALL_SQL]
json.dump(out, open("baseline.json", "w"))
ORDER = ORDER + ["install"]
parts = ["-- Second Brain baseline schema. Generated from a running install; apply to an empty Supabase project.\n", EXT_SQL]
for k in ORDER:
    parts.append(f"\n-- ===== {k} =====\n")
    parts += [s.rstrip() + ("\n" if s.rstrip().endswith(";") else ";\n") for s in out.get(k) or []]
open("00000000000000_baseline.sql", "w").write("\n".join(parts))
print("wrote baseline with install")
