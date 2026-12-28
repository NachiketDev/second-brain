"""Turn the live schema dump into a clean, generic baseline for new installs.

Input: ddl1.json (live DDL by section). Output: baseline.json (same sections) and
00000000000000_baseline.sql. Every change is a named, asserted replacement so a
silent miss fails loudly.
"""
import json, re, sys

d = json.load(open("ddl1.json"))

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
