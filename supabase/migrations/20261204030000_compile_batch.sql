-- Batched compile (4 Dec). Gemini runs hit a per-turn tool-call cap: one event cost 3 calls (claim, context, apply)
-- and each context was ~150 KB because the shared lists repeat for every event. These functions let a run do the
-- whole compile in a handful of calls, for any intelligence layer:
--   brain_compile_batch(n)       claim up to n events, shared lists once, per-event context
--   brain_apply_diffs(items,run)  apply many diffs, one result per item, failures do not stop the rest
--   brain_ingest_batch(items)     many ingest_raw calls in one, plus the HBS email cursor
--   brain_followups_bundle()      everything Steps 3, 4 and 4b need, in one read
--   brain_wrapup(p,run)           every Step 3-5 write in one call, then closes the run log
--   brain_auto_outreach(limit)    LinkedIn outreach lines compiled in SQL (no model needed)
-- Also: raw events stuck in 'processing' for over 2 hours go back to the queue.

alter table raw_events add column if not exists claimed_at timestamptz;

create or replace function claim_raw_events(n integer default 3) returns setof raw_events
language sql set search_path = public, pg_temp as $$
  update raw_events set status = 'processing', attempts = attempts + 1, claimed_at = now()
  where id in (select id from raw_events
               where status = 'pending' or (status = 'failed' and attempts < 3)
                  or (status = 'processing' and coalesce(claimed_at, received_at) < now() - interval '2 hours' and attempts < 4)
               order by occurred_at limit n for update skip locked)
  returning *
$$;

create or replace function slugify(t text) returns text language sql immutable as
$$ select trim(both '-' from regexp_replace(lower(coalesce(t, '')), '[^a-z0-9]+', '-', 'g')) $$;

-- LinkedIn outreach lines (provider instinct_outreach) are structured: file them without a model.
create or replace function brain_auto_outreach(p_limit int default 200) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare ev raw_events; o outreach_log; pid text; oid text; d jsonb; ents jsonb; claims jsonb; edges jsonb; conts jsonb;
  n_ok int := 0; n_err int := 0; errs jsonb := '[]';
begin
  for ev in select * from raw_events r where r.provider = 'instinct_outreach'
            and (r.status = 'pending' or (r.status = 'processing' and coalesce(r.claimed_at, r.received_at) < now() - interval '2 hours'))
            order by r.occurred_at limit p_limit loop
    begin
      select * into o from outreach_log where id = (ev.payload->>'outreach_id')::bigint;
      ents := '[]'; claims := '[]'; edges := '[]'; conts := '[]';
      if o.id is null then
        update raw_events set status = 'skipped', error = 'outreach row deleted' where id = ev.id;
        continue;
      end if;
      -- person: reuse by exact name or alias, else create
      select e.id into pid from entities e where e.type = 'person'
        and (lower(e.name) = lower(o.person) or e.aliases ? o.person) order by e.updated_at desc limit 1;
      if pid is null then
        pid := slugify(o.person);
        if exists (select 1 from entities where id = pid) then pid := pid || '-li'; end if;
        ents := ents || jsonb_build_array(jsonb_build_object('id', pid, 'type', 'person', 'name', o.person));
      end if;
      -- firm: reuse org by name or alias, or the org of a pursuit with that name, else create
      oid := null;
      if o.firm is not null then
        select e.id into oid from entities e where e.type = 'org'
          and (lower(e.name) = lower(o.firm) or e.aliases ? o.firm) order by e.updated_at desc limit 1;
        if oid is null then
          select p.org_entity into oid from pursuits p where p.org_entity is not null
            and lower(split_part(p.title, ' (', 1)) = lower(o.firm) limit 1;
        end if;
        if oid is null then
          oid := slugify(o.firm);
          if exists (select 1 from entities where id = oid and type <> 'org') then oid := oid || '-org'; end if;
          if not exists (select 1 from entities where id = oid) then
            ents := ents || jsonb_build_array(jsonb_build_object('id', oid, 'type', 'org', 'name', o.firm));
          end if;
        end if;
        edges := edges || jsonb_build_array(jsonb_build_object('src', pid, 'rel', 'works_at', 'dst', oid));
      end if;
      if o.title is not null then
        claims := claims || jsonb_build_array(jsonb_build_object('subject', pid, 'predicate', 'role', 'value', o.title,
          'kind', 'fact', 'class', 'observed', 'confidence', 0.8, 'evidence', 'LinkedIn profile, logged by Instinct'));
      end if;
      if o.event in ('call_done') then
        edges := edges || jsonb_build_array(jsonb_build_object('src', 'me', 'rel', 'called', 'dst', pid));
      end if;
      if o.linkedin_url is not null then
        conts := conts || jsonb_build_array(jsonb_build_object('entity', pid, 'kind', 'linkedin', 'value', o.linkedin_url));
      end if;
      d := jsonb_build_object('entities', ents, 'claims', claims, 'edges', edges, 'contacts', conts);
      perform apply_diff(ev.id, d, 'auto-outreach');
      n_ok := n_ok + 1;
    exception when others then
      n_err := n_err + 1;
      errs := errs || jsonb_build_array(jsonb_build_object('raw_event_id', ev.id, 'error', sqlerrm));
    end;
  end loop;
  return jsonb_build_object('compiled', n_ok, 'failed', n_err, 'errors', errs);
end $$;

-- Claim up to n events and return what the model needs, with shared lists once.
-- Stops adding events once the payload passes ~250 KB, so one call never gets too big.
create or replace function brain_compile_batch(p_n int default 8) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare auto jsonb; evs jsonb := '[]'; ctx jsonb; r raw_events; total int := 0; ro text[];
begin
  auto := brain_auto_outreach(500);
  ro := roster_only_ids();
  for i in 1 .. least(greatest(p_n, 1), 20) loop
    select * into r from claim_raw_events(1);
    exit when r.id is null;
    ctx := brain_context(r.id);
    ctx := jsonb_build_object(
      'event', jsonb_set(ctx->'event', '{content}', to_jsonb(left(ctx->'event'->>'content', 40000))),
      'mentioned_entity_details', ctx->'mentioned_entity_details',
      'current_facts', (select coalesce(jsonb_agg(f), '[]') from jsonb_array_elements(ctx->'current_facts') f where f->>'subject' <> 'me'),
      'thread_open_commitments', ctx->'thread_open_commitments');
    evs := evs || jsonb_build_array(ctx);
    total := total + length(ctx::text);
    exit when total > 250000;
    r := null;
  end loop;
  return jsonb_build_object(
    'auto_outreach', auto,
    'events', evs,
    'remaining', (select count(*) from raw_events where status = 'pending'),
    'shared', jsonb_build_object(
      'entities', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'type',type,'name',name,'aliases',aliases)), '[]')
                   from entities where not (id = any(ro))),
      'me_facts', (select coalesce(jsonb_agg(jsonb_build_object('predicate',predicate,'value',value,'valid_from',valid_from)), '[]')
                   from (select * from current_facts where subject = 'me' order by valid_from desc limit 400) f),
      'stories', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title)), '[]') from stories where status = 'active'),
      'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'owner',owner,'beneficiary',beneficiary,
                             'action',action,'due_at',due_at,'status',status,'pursuit_id',pursuit_id,'goal_id',goal_id,'is_event',is_event)), '[]')
                           from commitments where status in ('open','needs_review','unknown')),
      'pursuits', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'parent_id',parent_id,
                      'goal_id',goal_id,'stage',stage,'deadline',deadline,'org_entity',org_entity,'story_id',story_id)
                      order by parent_id nulls first, id), '[]') from pursuits where status in ('active','paused')),
      'goals', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'box',box_key,'title',title) order by box_key, sort), '[]')
                from goals where status = 'active' and kind in ('box','action'))));
end $$;

-- items: [{raw_event_id, diff}] or [{raw_event_id, fail: "reason"}]. Each item stands alone.
create or replace function brain_apply_diffs(p_items jsonb, p_run_id text) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare it jsonb; res jsonb := '[]'; r jsonb; ok int := 0; bad int := 0;
begin
  for it in select * from jsonb_array_elements(coalesce(p_items, '[]')) loop
    begin
      if it ? 'fail' then
        perform fail_raw_event((it->>'raw_event_id')::bigint, it->>'fail');
        r := jsonb_build_object('raw_event_id', it->'raw_event_id', 'result', 'marked_failed');
      else
        r := jsonb_build_object('raw_event_id', it->'raw_event_id',
               'result', apply_diff((it->>'raw_event_id')::bigint, it->'diff', p_run_id));
        ok := ok + 1;
      end if;
    exception when others then
      bad := bad + 1;
      r := jsonb_build_object('raw_event_id', it->'raw_event_id', 'error', sqlerrm,
             'next', 'fix the diff and send this item again, or send {raw_event_id, fail: reason}');
    end;
    res := res || jsonb_build_array(r);
  end loop;
  return jsonb_build_object('applied', ok, 'errors', bad, 'items', res);
end $$;

-- items: [{provider, external_id, occurred_at, title, content, url, kind, payload}]; optional HBS email cursor (Unix seconds).
create or replace function brain_ingest_batch(p_items jsonb, p_hbs_email_cursor text default null) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare it jsonb; res jsonb := '[]'; r jsonb;
begin
  for it in select * from jsonb_array_elements(coalesce(p_items, '[]')) loop
    begin
      r := ingest_raw(it->>'provider', it->>'external_id', (it->>'occurred_at')::timestamptz, it->>'title', it->>'content',
                      it->>'url', coalesce(it->>'kind', 'email'), coalesce(it->'payload', '{}'));
    exception when others then r := jsonb_build_object('error', sqlerrm);
    end;
    res := res || jsonb_build_array(jsonb_build_object('external_id', it->>'external_id') || r);
  end loop;
  if p_hbs_email_cursor ~ '^\d{9,11}$' then   -- documented cursor update
    update kv set value = to_jsonb(p_hbs_email_cursor), updated_at = now() where key = 'hbs_email_cursor';
  end if;
  return jsonb_build_object('items', res, 'hbs_email_cursor', (select value from kv where key = 'hbs_email_cursor'));
end $$;

-- Everything Steps 3, 4 and 4b read, in one call (diary: up to 4 oldest pending days with their sources).
create or replace function brain_followups_bundle() returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare pend jsonb; days jsonb := '[]'; d text;
begin
  perform brain_confirm_summaries();
  pend := brain_diary_pending(7);
  for d in select x #>> '{}' from (
      select coalesce(e->'day', e) x from jsonb_array_elements(case when jsonb_typeof(pend) = 'array' then pend
                                                                     else coalesce(pend->'days', '[]') end) e) y
      order by 1 limit 4 loop
    days := days || jsonb_build_array(jsonb_build_object('day', d, 'sources', brain_diary_sources(d::date)));
  end loop;
  return jsonb_build_object('followups', brain_compile_followups(15), 'briefings', briefing_candidates(), 'diary', days);
end $$;

-- p: {files:[{id, fields}], summaries:[{id, summary}], rewrites:[{fact_id, predicate, value}],
--     briefings:[{calendar_uid, starts_at, title, body, entities}], diary:[{day, entry}],
--     progress:[{goal_id, day, count, raw_event_id, note}], status, note}
create or replace function brain_wrapup(p jsonb, p_run_id text) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare it jsonb; errs jsonb := '[]'; n jsonb := '{}'; k text;
begin
  for k in select unnest(array['files','summaries','rewrites','briefings','diary','progress']) loop
    n := n || jsonb_build_object(k, 0);
    for it in select * from jsonb_array_elements(coalesce(p->k, '[]')) loop
      begin
        case k
          when 'files' then perform brain_file_commitment((it->>'id')::bigint, it->'fields', p_run_id);
          when 'summaries' then perform brain_upsert_pursuit(jsonb_build_object('id', it->>'id', 'summary', it->>'summary'));
          when 'rewrites' then perform brain_rewrite_fact((it->>'fact_id')::bigint, it->>'predicate', it->>'value', p_run_id);
          when 'briefings' then perform save_briefing(it->>'calendar_uid', (it->>'starts_at')::timestamptz, it->>'title',
                                                      it->>'body', coalesce(it->'entities', '[]'));
          when 'diary' then perform brain_save_diary((it->>'day')::date, it->'entry', p_run_id);
          when 'progress' then perform brain_log_progress(it->>'goal_id', (it->>'day')::date, (it->>'count')::int,
                                                          nullif(it->>'raw_event_id', '')::bigint, it->>'note', 'compiler');
        end case;
        n := jsonb_set(n, array[k], to_jsonb((n->>k)::int + 1));
      exception when others then
        errs := errs || jsonb_build_array(jsonb_build_object('part', k, 'item', it, 'error', sqlerrm));
      end;
    end loop;
  end loop;
  perform brain_run_finish(p_run_id, case when jsonb_array_length(errs) > 0 and coalesce(p->>'status', 'ok') = 'ok' then 'ok'
                                          else coalesce(p->>'status', 'ok') end,
                           concat_ws('; ', p->>'note', case when jsonb_array_length(errs) > 0 then jsonb_array_length(errs) || ' wrap-up errors' end));
  return jsonb_build_object('done', n, 'errors', errs);
end $$;

do $$ declare f record; begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('brain_auto_outreach', 'brain_compile_batch', 'brain_apply_diffs',
             'brain_ingest_batch', 'brain_followups_bundle', 'brain_wrapup', 'slugify', 'claim_raw_events') loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
    execute format('grant execute on function %s to service_role', f.sig);
  end loop;
end $$;
