-- Session 2 (5 Dec 2026): follow-up work moves into the API compiler with bounded inputs, plus a health line.

-- Diary sources without Bee transcripts: a Bee entry is its summary sections only (the part before "## Transcript"),
-- capped at 1500 characters; other sources capped at 4000. A busy day drops from about 75k to about 30k characters.
create or replace function brain_diary_sources_slim(p_day date) returns jsonb
language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'day', p_day,
    'existing', (select jsonb_build_object('body', body, 'mood', mood, 'written_by', written_by, 'his_edited_at', his_edited_at)
                 from diary_entries where day = p_day),
    'said', (select coalesce(jsonb_agg(jsonb_build_object('source_id', r.id, 'provider', r.provider, 'title', r.title,
                 'at', r.occurred_at,
                 'content', case when r.provider = 'bee' then left(split_part(r.content, E'\n## Transcript', 1), 1500)
                                 else left(r.content, 4000) end)
                 order by r.occurred_at), '[]')
             from raw_events r where r.provider = any(diary_source_providers()) and r.status <> 'skipped'
               and r.consent_scope <> 'exclude' and diary_day(r.occurred_at) = p_day and not (r.payload ? 'forgotten')
               and coalesce(r.kind, '') not in ('daily_report', 'profile')),
    'calendar', (select coalesce(jsonb_agg(jsonb_build_object('title', e.title, 'start', e.starts_at, 'end', e.ends_at) order by e.starts_at), '[]')
                 from calendar_events e where to_ny_date(e.starts_at) = p_day),
    'done', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'action', left(c.action, 160), 'status', c.status)), '[]')
             from commitments c where c.owner = 'me' and c.status in ('done', 'dropped') and diary_day(c.completed_at) = p_day),
    'promised', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'owner', c.owner, 'beneficiary', c.beneficiary,
                 'action', left(c.action, 160), 'due', c.due_at)), '[]')
                 from commitments c where diary_day(c.created_at) = p_day and (c.owner = 'me' or c.beneficiary = 'me')),
    'people_seen', (select coalesce(jsonb_agg(distinct jsonb_build_object('id', i.entity_id, 'name', e.name)), '[]')
                    from interactions i join entities e on e.id = i.entity_id where diary_day(i.at) = p_day),
    'boxes', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title) order by sort), '[]')
              from goals where kind = 'box' and status = 'active'))
$$;

-- Context for one Instinct ask or call prep, bounded: the person's record and warm paths at a firm, if named.
create or replace function brain_ask_context(p_subject text, p_firm text default null) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare person jsonb; warm jsonb; hits jsonb;
begin
  if nullif(btrim(p_subject), '') is not null then
    begin person := brain_person(p_subject); exception when others then person := null; end;
    begin hits := brain_search(p_subject, 8); exception when others then hits := null; end;
  end if;
  if nullif(btrim(p_firm), '') is not null then
    begin warm := brain_warm_paths(p_firm); exception when others then warm := null; end;
  end if;
  return jsonb_build_object(
    'person', case when person is null then null else left(person::text, 6000)::text end,
    'search', case when hits is null then null else left(hits::text, 4000)::text end,
    'warm_paths', case when warm is null then null else left(warm::text, 4000)::text end);
end $$;

-- Compiler health: one line for the desk and the morning brief, and an alert when something needs him.
create or replace function brain_compiler_health() returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare
  pending int; failed int; oldest_h numeric; recv24 int; comp24 int; last runs; last_ok timestamptz;
  alerts text[] := '{}';
begin
  select count(*) filter (where status in ('pending', 'processing')),
         count(*) filter (where status = 'failed'),
         round(extract(epoch from now() - min(received_at) filter (where status = 'pending')) / 3600, 1),
         count(*) filter (where received_at > now() - interval '24 hours'),
         count(*) filter (where compiled_at > now() - interval '24 hours')
    into pending, failed, oldest_h, recv24, comp24
  from raw_events;
  select * into last from runs where agent = 'compiler' and id like 'gemini-api-%' order by started_at desc limit 1;
  select max(finished_at) into last_ok from runs where agent = 'compiler' and status in ('ok', 'partial') and id like 'gemini-api-%';

  if last_ok is null or last_ok < now() - interval '3 hours' then
    alerts := alerts || format('No successful compile run since %s.', coalesce(to_char(last_ok at time zone 'America/New_York', 'Mon DD HH12:MI am'), 'ever'));
  end if;
  if pending > 20 and recv24 > comp24 and oldest_h > 24 then
    alerts := alerts || format('Backlog growing: %s waiting, oldest %s h; %s arrived and %s compiled in 24 h.', pending, oldest_h, recv24, comp24);
  end if;
  if failed > 0 then
    alerts := alerts || format('%s source(s) failed 3 times and need a look (raw_events status failed).', failed);
  end if;

  return jsonb_build_object(
    'line', format('Compiler: %s waiting, %s compiled in 24 h, %s failed; last run %s %s.', pending, comp24, failed,
                   coalesce(to_char(last.started_at at time zone 'America/New_York', 'HH12:MI am'), 'never'), coalesce(last.status, '')),
    'pending', pending, 'failed', failed, 'oldest_pending_hours', oldest_h, 'received_24h', recv24, 'compiled_24h', comp24,
    'last_run', case when last.id is null then null else jsonb_build_object('id', last.id, 'status', last.status, 'started_at', last.started_at) end,
    'alerts', to_jsonb(alerts));
end $$;

create or replace function desk_health() returns jsonb
language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'last_compile', (select max(finished_at) from runs where agent = 'compiler' and status = 'ok'),
    'last_compile_status', (select status from runs where agent = 'compiler' order by started_at desc limit 1),
    'last_compiled_source', (select max(compiled_at) from raw_events),
    'last_source', (select max(received_at) from raw_events),
    'waiting', (select count(*) from raw_events where status in ('pending', 'processing', 'failed')),
    'compiler', brain_compiler_health())
$$;

-- The morning brief carries the health line only when there is an alert (so the check-in mentions it).
do $$
begin
  if not exists (select 1 from pg_proc where proname = 'brain_daily_brief_core') then
    alter function brain_daily_brief(date) rename to brain_daily_brief_core;
  end if;
end $$;
create or replace function brain_daily_brief(p_day date default null) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare b jsonb := brain_daily_brief_core(p_day); h jsonb := brain_compiler_health();
begin
  if jsonb_array_length(h->'alerts') > 0 then
    b := b || jsonb_build_object('brain_health', jsonb_build_object('line', h->>'line', 'alerts', h->'alerts'));
  end if;
  return b;
end $$;

revoke execute on function brain_diary_sources_slim(date), brain_ask_context(text, text), brain_compiler_health(),
  brain_daily_brief(date), desk_health() from public, anon, authenticated;
grant execute on function brain_daily_brief(date), desk_health() to service_role;

-- Follow-ups run hourly in the compiler edge function (action followups). Applied 5 Dec 11:40am via SQL.
select cron.schedule('brain-followups', '47 * * * *', $$ select brain_call_body('compiler', '{"action": "followups"}'::jsonb) $$);
