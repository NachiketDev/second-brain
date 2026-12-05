-- Extract-then-resolve compiler (5 Dec 2026).
-- The model no longer sees the memory. It extracts what an event says, naming people and organizations by name
-- with short refs (p1, o1). These functions resolve those names to entity ids in the database, drop facts the
-- brain already holds, and hand apply_diff a normal diff. Cost per event now depends on the event, not on
-- how big the memory is.

create extension if not exists pg_trgm with schema extensions;

create or replace function brain_slug(t text) returns text
language sql immutable set search_path = public, pg_temp as $$
  select trim(both '-' from regexp_replace(replace(lower(coalesce(t, '')), '&', ' and '), '[^a-z0-9]+', '-', 'g'))
$$;

-- Match a name (and optional email) to an entity. Returns {status: match|ambiguous|new, id?, candidates?}.
create or replace function brain_match_entity(p_name text, p_type text default null, p_email text default null,
                                              p_ro text[] default '{}')
returns jsonb language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare
  n text := lower(btrim(coalesce(p_name, '')));
  is_person boolean := coalesce(p_type, 'person') = 'person';
  cands jsonb; cnt int; top real; second real; hit text;
begin
  if n in ('me', 'i', 'myself', 'nachiket', 'nachiket dev', 'dev, nachiket') then
    return jsonb_build_object('status', 'match', 'id', 'me');
  end if;
  if n = '' then return jsonb_build_object('status', 'new'); end if;

  if nullif(btrim(p_email), '') is not null then
    select entity_id into hit from contacts where kind = 'email' and lower(value) = lower(btrim(p_email)) limit 1;
    if hit is not null then return jsonb_build_object('status', 'match', 'id', hit); end if;
  end if;

  -- exact name or alias
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'type', type, 'summary', left(summary, 120))), '[]'), count(*)
    into cands, cnt
  from entities e
  where (p_type is null or (e.type = 'person') = is_person)
    and (lower(e.name) = n or exists (select 1 from jsonb_array_elements_text(e.aliases) a where lower(a) = n));
  if cnt = 1 then return jsonb_build_object('status', 'match', 'id', cands->0->>'id'); end if;
  if cnt > 1 then return jsonb_build_object('status', 'ambiguous', 'candidates', cands); end if;

  -- a first name alone: only people outside the section roster, only if unambiguous
  if is_person and position(' ' in n) = 0 then
    select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'type', type, 'summary', left(summary, 120))), '[]'), count(*)
      into cands, cnt
    from entities e
    where e.type = 'person' and not (e.id = any(p_ro)) and lower(split_part(e.name, ' ', 1)) = n;
    if cnt = 1 then return jsonb_build_object('status', 'match', 'id', cands->0->>'id'); end if;
    if cnt > 1 then return jsonb_build_object('status', 'ambiguous', 'candidates', cands); end if;
  end if;

  -- fuzzy (typos, transcripts)
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'type', type, 'summary', left(summary, 120), 'sim', round(sim::numeric, 2)) order by sim desc), '[]'),
         max(sim), count(*)
    into cands, top, cnt
  from (select e.*, similarity(lower(e.name), n) sim from entities e
        where (p_type is null or (e.type = 'person') = is_person) and similarity(lower(e.name), n) >= 0.45
        order by sim desc limit 5) x;
  if cnt = 0 then return jsonb_build_object('status', 'new'); end if;
  second := coalesce((cands->1->>'sim')::real, 0);
  if top >= 0.8 and second < top - 0.15 then return jsonb_build_object('status', 'match', 'id', cands->0->>'id'); end if;
  return jsonb_build_object('status', 'ambiguous', 'candidates', cands);
end $$;

-- Swap refs for ids: "o1" -> "amazon", "firm:o1" -> "firm:amazon", "stage:o1" -> "stage:amazon".
create or replace function brain_sub_ref(t text, refmap jsonb) returns text
language sql immutable set search_path = public, pg_temp as $$
  select case
    when t is null then null
    when refmap ? t then refmap->>t
    when position(':' in t) > 0 and refmap ? split_part(t, ':', 2)
      then split_part(t, ':', 1) || ':' || (refmap->>split_part(t, ':', 2))
    else t end
$$;

-- The same for every event in a run: what the extractor needs to file things, never the memory itself.
create or replace function brain_extract_static() returns text
language sql stable set search_path = public, pg_temp as $$
  select concat_ws(E'\n\n',
    'PURSUITS (id | title | stage):' || E'\n' || coalesce((select string_agg(id || ' | ' || title || ' | ' || coalesce(stage, ''), E'\n' order by parent_id nulls first, id)
       from pursuits where status in ('active', 'paused')), ''),
    'GOAL BOXES AND ACTIONS (id | title):' || E'\n' || coalesce((select string_agg(id || ' | ' || title, E'\n' order by box_key, sort)
       from goals where status = 'active' and kind in ('box', 'action')), ''),
    'ACTIVE STORIES (id | title):' || E'\n' || coalesce((select string_agg(id || ' | ' || title, E'\n' order by id) from stories where status = 'active'), ''),
    'ABOUT NACHIKET (background only, do not restate):' || E'\n' || coalesce((select string_agg(predicate || ' = ' || left(value, 140), E'\n' order by predicate)
       from current_facts where subject = 'me' and is_single_valued(predicate) and predicate not like 'stage:%'), ''),
    'PEOPLE CLOSE TO HIM:' || E'\n' || coalesce((select string_agg(e.name || ': ' || left(f.value, 120), E'\n')
       from current_facts f join entities e on e.id = f.subject where f.predicate = 'relationship' and f.subject <> 'me'), ''))
$$;

-- One event, plus only the open commitments it could close.
create or replace function brain_extract_event(p_id bigint) returns jsonb
language plpgsql stable set search_path = public, pg_temp as $$
declare ev raw_events; hay text; thread text;
begin
  select * into ev from raw_events where id = p_id;
  if not found then raise exception 'raw event % not found', p_id; end if;
  hay := lower(coalesce(ev.title, '') || ' ' || coalesce(ev.content, ''));
  thread := ev.payload->>'thread_id';
  return jsonb_build_object(
    'event', jsonb_build_object('id', ev.id, 'provider', ev.provider, 'kind', ev.kind, 'date', ev.occurred_at, 'title', ev.title,
                                'from', ev.payload->>'from', 'consent_scope', ev.consent_scope, 'is_revision_of', ev.revision_of,
                                'content', left(ev.content, 40000)),
    'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'owner', owner, 'beneficiary', beneficiary,
                           'action', left(action, 160), 'due_at', due_at)), '[]')
       from (select c.* from commitments c
             where c.status in ('open', 'needs_review', 'unknown')
               and (c.owner = 'me' or c.beneficiary = 'me'
                    or exists (select 1 from entities e where e.id in (c.owner, c.beneficiary) and length(e.name) > 3
                               and position(lower(e.name) in hay) > 0))
             order by (c.owner <> 'me' and exists (select 1 from entities e where e.id in (c.owner, c.beneficiary)
                       and position(lower(e.name) in hay) > 0)) desc, c.due_at nulls last
             limit 40) c),
    'thread_open_commitments', case when thread is null then '[]'::jsonb else
      (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'owner', c.owner, 'action', left(c.action, 160), 'event_date', r.occurred_at)), '[]')
       from commitments c join raw_events r on r.id = c.raw_event_id
       where r.payload->>'thread_id' = thread and r.id <> ev.id and c.status in ('open', 'needs_review', 'unknown')) end);
end $$;

-- Turn an extraction into an apply_diff diff. Pure: writes nothing.
-- p_choices: {ref: entity id | "new"} from the adjudication step, for refs that came back ambiguous.
-- Returns {diff, ambiguous: [...], dropped: n}. When ambiguous is non-empty, diff is null.
create or replace function brain_resolve(p_id bigint, p_ex jsonb, p_choices jsonb default '{}')
returns jsonb language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare
  ro text[] := roster_only_ids();
  refmap jsonb := '{}'; newents jsonb := '[]'; amb jsonb := '[]'; m jsonb; r jsonb; c jsonb; p jsonb; x jsonb;
  id_ text; base text; i int; dropped int := 0; ref text; nm text;
  claims jsonb := '[]'; comms jsonb := '[]'; pups jsonb := '[]'; contacts_ jsonb := '[]'; edges_ jsonb := '[]';
  subj text; pred text; val text; org text; pid text; gid text; newp text[] := '{}';
begin
  -- 1. resolve every mention
  for m in select * from jsonb_array_elements(coalesce(p_ex->'mentions', '[]')) loop
    ref := m->>'ref'; nm := btrim(coalesce(m->>'name', ''));
    if ref is null or nm = '' then continue; end if;
    if p_choices ? ref and p_choices->>ref <> 'new' then
      refmap := refmap || jsonb_build_object(ref, p_choices->>ref); continue;
    end if;
    if p_choices ? ref then r := jsonb_build_object('status', 'new');
    else r := brain_match_entity(nm, m->>'type', m->>'email', ro); end if;
    if r->>'status' = 'match' then
      refmap := refmap || jsonb_build_object(ref, r->>'id');
    elsif r->>'status' = 'ambiguous' then
      amb := amb || jsonb_build_array(jsonb_build_object('ref', ref, 'name', nm, 'type', m->>'type', 'note', m->>'summary',
                                                         'candidates', r->'candidates'));
    else
      base := nullif(brain_slug(nm), ''); if base is null then continue; end if;
      id_ := base; i := 1;
      while exists (select 1 from entities where id = id_)
            or exists (select 1 from jsonb_array_elements(newents) ne where ne->>'id' = id_) loop
        i := i + 1;
        id_ := case when i = 2 and coalesce(m->>'type', 'person') <> 'person' then base || '-' || coalesce(m->>'type', 'org') else base || '-' || i end;
      end loop;
      newents := newents || jsonb_build_array(jsonb_build_object('id', id_, 'type', coalesce(nullif(m->>'type', ''), 'person'),
        'name', nm, 'aliases', coalesce(m->'aliases', '[]'), 'summary', m->>'summary'));
      refmap := refmap || jsonb_build_object(ref, id_);
    end if;
  end loop;
  if jsonb_array_length(amb) > 0 then
    return jsonb_build_object('diff', null, 'ambiguous', amb, 'dropped', 0);
  end if;

  -- 2. claims: swap refs, drop what the brain already holds
  for c in select * from jsonb_array_elements(coalesce(p_ex->'claims', '[]')) loop
    subj := coalesce(brain_sub_ref(c->>'subject', refmap), 'me');
    pred := brain_sub_ref(c->>'predicate', refmap);
    val := c->>'value';
    if pred is null or val is null then dropped := dropped + 1; continue; end if;
    if exists (select 1 from current_facts f where f.subject = subj and f.predicate = pred
               and similarity(lower(f.value), lower(val)) >= case when is_single_valued(pred) then 0.9 else 0.75 end) then
      dropped := dropped + 1; continue;
    end if;
    claims := claims || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'subject', subj, 'predicate', pred, 'value', val, 'value_entity', brain_sub_ref(c->>'value_ref', refmap),
      'kind', coalesce(c->>'kind', 'fact'), 'class', coalesce(c->>'class', 'observed'),
      'confidence', coalesce((c->>'confidence')::real, 0.8), 'evidence', c->>'evidence', 'change_reason', c->>'change_reason')));
  end loop;

  -- 3. pursuits: firm:<ref> becomes firm:<org id>; a new firm pursuit gets its standard shape
  for p in select * from jsonb_array_elements(coalesce(p_ex->'pursuit_updates', '[]')) loop
    pid := brain_sub_ref(p->>'id', refmap);
    if pid is null then continue; end if;
    if not exists (select 1 from pursuits where id = pid) then
      if pid like 'firm:%' then
        org := substr(pid, 6);
        pups := pups || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', pid, 'kind', 'firm', 'parent_id', 'recruiting',
          'goal_id', 'box:career', 'org_entity', org,
          'title', coalesce(p->>'title', (select name from entities where id = org),
                            (select ne->>'name' from jsonb_array_elements(newents) ne where ne->>'id' = org), org),
          'stage', p->>'stage', 'summary', p->>'summary', 'deadline', p->>'deadline', 'status', p->>'status')));
        newp := newp || pid;
      elsif coalesce(p->>'title', '') <> '' then
        pups := pups || jsonb_build_array(jsonb_strip_nulls(p || jsonb_build_object('id', pid, 'kind', coalesce(p->>'kind', 'project'))));
        newp := newp || pid;
      else dropped := dropped + 1;
      end if;
    else
      pups := pups || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id', pid, 'stage', p->>'stage', 'summary', p->>'summary',
        'deadline', p->>'deadline', 'status', p->>'status')));
    end if;
  end loop;

  -- 4. commitments: owners and pursuits by ref; unknown pursuit or goal ids fall back safely
  for c in select * from jsonb_array_elements(coalesce(p_ex->'commitments', '[]')) loop
    pid := brain_sub_ref(c->>'pursuit_id', refmap);
    if pid is not null and not exists (select 1 from pursuits where id = pid) and not (pid = any(newp)) then pid := null; end if;
    gid := c->>'goal_id';
    if gid is not null and not exists (select 1 from goals where id = gid) then gid := null; end if;
    if brain_sub_ref(c->>'owner', refmap) = 'me' and pid is null and gid is null and c->>'pursuit_id' like 'firm:%' then gid := 'box:career'; end if;
    comms := comms || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'owner', coalesce(brain_sub_ref(c->>'owner', refmap), 'me'), 'beneficiary', brain_sub_ref(c->>'beneficiary', refmap),
      'action', c->>'action', 'due_at', nullif(c->>'due_at', ''), 'evidence', c->>'evidence', 'pursuit_id', pid, 'goal_id', gid,
      'estimate_min', c->'estimate_min', 'is_event', c->'is_event', 'depends_on', c->'depends_on')));
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p_ex->'contacts', '[]')) loop
    id_ := brain_sub_ref(x->>'ref', refmap);
    if id_ is null or id_ = 'me' then continue; end if;
    contacts_ := contacts_ || jsonb_build_array(jsonb_build_object('entity', id_, 'kind', coalesce(x->>'kind', 'email'), 'value', x->>'value'));
  end loop;
  for x in select * from jsonb_array_elements(coalesce(p_ex->'edges', '[]')) loop
    edges_ := edges_ || jsonb_build_array(jsonb_build_object('src', brain_sub_ref(x->>'src', refmap), 'rel', x->>'rel',
                                                             'dst', brain_sub_ref(x->>'dst', refmap)));
  end loop;

  return jsonb_build_object('ambiguous', '[]'::jsonb, 'dropped', dropped, 'refmap', refmap, 'diff', jsonb_build_object(
    'entities', newents, 'claims', claims, 'commitments', comms,
    'commitment_updates', coalesce(p_ex->'commitment_updates', '[]'), 'pursuit_updates', pups,
    'contacts', contacts_, 'stories', coalesce(p_ex->'stories', '[]'), 'edges', edges_));
end $$;

revoke execute on function brain_match_entity(text, text, text, text[]), brain_resolve(bigint, jsonb, jsonb),
  brain_extract_static(), brain_extract_event(bigint) from public, anon, authenticated;
