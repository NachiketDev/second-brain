-- Fixes from the first dry run on the golden set (5 Dec 2026).
-- 1. "Last, First" names match "First Last" entities.
-- 2. Only mentions the output actually uses are resolved (no entity per name on an attendee list).
-- 3. Predicates and edges written with a pursuit prefix (stage:firm:x, dst firm:x) are normalized to the entity id.
-- 4. Edges must join real entities (or me).

create or replace function brain_match_entity(p_name text, p_type text default null, p_email text default null,
                                              p_ro text[] default '{}')
returns jsonb language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare
  n text := lower(btrim(coalesce(p_name, '')));
  alt text;
  is_person boolean := coalesce(p_type, 'person') = 'person';
  cands jsonb; cnt int; top real; second real; hit text;
begin
  if n ~ '^[^,]+,\s*[^,]+$' then
    alt := btrim(split_part(n, ',', 2)) || ' ' || btrim(split_part(n, ',', 1));
  end if;
  if n in ('me', 'i', 'myself', 'nachiket', 'nachiket dev', 'dev, nachiket') or alt = 'nachiket dev' then
    return jsonb_build_object('status', 'match', 'id', 'me');
  end if;
  if n = '' then return jsonb_build_object('status', 'new'); end if;
  if alt is not null then n := alt; end if;   -- work with "first last" from here on

  if nullif(btrim(p_email), '') is not null then
    select entity_id into hit from contacts where kind = 'email' and lower(value) = lower(btrim(p_email)) limit 1;
    if hit is not null then return jsonb_build_object('status', 'match', 'id', hit); end if;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'type', type, 'summary', left(summary, 120))), '[]'), count(*)
    into cands, cnt
  from entities e
  where (p_type is null or (e.type = 'person') = is_person)
    and (lower(e.name) = n or lower(e.name) = lower(btrim(p_name))
         or exists (select 1 from jsonb_array_elements_text(e.aliases) a where lower(a) in (n, lower(btrim(p_name)))));
  if cnt = 1 then return jsonb_build_object('status', 'match', 'id', cands->0->>'id'); end if;
  if cnt > 1 then return jsonb_build_object('status', 'ambiguous', 'candidates', cands); end if;

  if is_person and position(' ' in n) = 0 then
    select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'type', type, 'summary', left(summary, 120))), '[]'), count(*)
      into cands, cnt
    from entities e
    where e.type = 'person' and not (e.id = any(p_ro)) and lower(split_part(e.name, ' ', 1)) = n;
    if cnt = 1 then return jsonb_build_object('status', 'match', 'id', cands->0->>'id'); end if;
    if cnt > 1 then return jsonb_build_object('status', 'ambiguous', 'candidates', cands); end if;
  end if;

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

-- Refs and ids: "o1" -> id; "stage:o1" -> "stage:<id>"; "stage:firm:o1" or "stage:firm:x" -> "stage:<id>"/"stage:x".
-- For entity slots (edges, value_ref) a "firm:x" pursuit id is turned into the entity x.
create or replace function brain_sub_ref(t text, refmap jsonb) returns text
language plpgsql immutable set search_path = public, pg_temp as $$
declare head text; tail text;
begin
  if t is null then return null; end if;
  t := btrim(t);
  if refmap ? t then return refmap->>t; end if;
  if position(':' in t) = 0 then return t; end if;
  head := split_part(t, ':', 1);
  tail := substr(t, length(head) + 2);
  if head <> 'firm' and tail like 'firm:%' then tail := substr(tail, 6); end if;
  if refmap ? tail then tail := refmap->>tail; end if;
  return head || ':' || tail;
end $$;

create or replace function brain_ent_ref(t text, refmap jsonb) returns text
language sql immutable set search_path = public, pg_temp as $$
  select case when t like 'firm:%' then brain_sub_ref(substr(t, 6), refmap) else brain_sub_ref(t, refmap) end
$$;

-- Which refs does the output use? (mentions only named on a list are not filed)
create or replace function brain_used_refs(p_ex jsonb) returns text[]
language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_agg(distinct r), '{}') from (
    select regexp_replace(v, '^(?:[a-z_]+:)?(?:firm:)?', '') r from (
      select c->>'subject' v from jsonb_array_elements(coalesce(p_ex->'claims', '[]')) c
      union all select c->>'value_ref' from jsonb_array_elements(coalesce(p_ex->'claims', '[]')) c
      union all select c->>'predicate' from jsonb_array_elements(coalesce(p_ex->'claims', '[]')) c
      union all select c->>'owner' from jsonb_array_elements(coalesce(p_ex->'commitments', '[]')) c
      union all select c->>'beneficiary' from jsonb_array_elements(coalesce(p_ex->'commitments', '[]')) c
      union all select c->>'pursuit_id' from jsonb_array_elements(coalesce(p_ex->'commitments', '[]')) c
      union all select p->>'id' from jsonb_array_elements(coalesce(p_ex->'pursuit_updates', '[]')) p
      union all select x->>'ref' from jsonb_array_elements(coalesce(p_ex->'contacts', '[]')) x
      union all select x->>'src' from jsonb_array_elements(coalesce(p_ex->'edges', '[]')) x
      union all select x->>'dst' from jsonb_array_elements(coalesce(p_ex->'edges', '[]')) x) a
    where v is not null) b
$$;

create or replace function brain_resolve(p_id bigint, p_ex jsonb, p_choices jsonb default '{}')
returns jsonb language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare
  ro text[] := roster_only_ids();
  used text[] := brain_used_refs(p_ex);
  refmap jsonb := '{}'; newents jsonb := '[]'; amb jsonb := '[]'; m jsonb; r jsonb; c jsonb; p jsonb; x jsonb;
  id_ text; base text; i int; dropped int := 0; ref text; nm text; s text; d text;
  claims jsonb := '[]'; comms jsonb := '[]'; pups jsonb := '[]'; contacts_ jsonb := '[]'; edges_ jsonb := '[]';
  subj text; pred text; val text; org text; pid text; gid text; newp text[] := '{}';
begin
  for m in select * from jsonb_array_elements(coalesce(p_ex->'mentions', '[]')) loop
    ref := m->>'ref'; nm := btrim(coalesce(m->>'name', ''));
    if ref is null or nm = '' or not (ref = any(used)) then continue; end if;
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
      if nm ~ '^[^,]+,\s*[^,]+$' then nm := btrim(split_part(nm, ',', 2)) || ' ' || btrim(split_part(nm, ',', 1)); end if;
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

  for c in select * from jsonb_array_elements(coalesce(p_ex->'claims', '[]')) loop
    subj := coalesce(brain_ent_ref(c->>'subject', refmap), 'me');
    pred := brain_sub_ref(c->>'predicate', refmap);
    val := c->>'value';
    if pred is null or val is null then dropped := dropped + 1; continue; end if;
    if exists (select 1 from current_facts f where f.subject = subj and f.predicate = pred
               and similarity(lower(f.value), lower(val)) >= case when is_single_valued(pred) then 0.9 else 0.75 end) then
      dropped := dropped + 1; continue;
    end if;
    claims := claims || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'subject', subj, 'predicate', pred, 'value', val, 'value_entity', brain_ent_ref(c->>'value_ref', refmap),
      'kind', coalesce(c->>'kind', 'fact'), 'class', coalesce(c->>'class', 'observed'),
      'confidence', coalesce((c->>'confidence')::real, 0.8), 'evidence', c->>'evidence', 'change_reason', c->>'change_reason')));
  end loop;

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

  for c in select * from jsonb_array_elements(coalesce(p_ex->'commitments', '[]')) loop
    pid := brain_sub_ref(c->>'pursuit_id', refmap);
    if pid is not null and not exists (select 1 from pursuits where id = pid) and not (pid = any(newp)) then pid := null; end if;
    gid := c->>'goal_id';
    if gid is not null and not exists (select 1 from goals where id = gid) then gid := null; end if;
    if brain_ent_ref(c->>'owner', refmap) = 'me' and pid is null and gid is null and c->>'pursuit_id' like 'firm:%' then gid := 'box:career'; end if;
    comms := comms || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'owner', coalesce(brain_ent_ref(c->>'owner', refmap), 'me'), 'beneficiary', brain_ent_ref(c->>'beneficiary', refmap),
      'action', c->>'action', 'due_at', nullif(c->>'due_at', ''), 'evidence', c->>'evidence', 'pursuit_id', pid, 'goal_id', gid,
      'estimate_min', c->'estimate_min', 'is_event', c->'is_event', 'depends_on', c->'depends_on')));
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p_ex->'contacts', '[]')) loop
    id_ := brain_ent_ref(x->>'ref', refmap);
    if id_ is null or id_ = 'me' then continue; end if;
    contacts_ := contacts_ || jsonb_build_array(jsonb_build_object('entity', id_, 'kind', coalesce(x->>'kind', 'email'), 'value', x->>'value'));
  end loop;
  for x in select * from jsonb_array_elements(coalesce(p_ex->'edges', '[]')) loop
    s := brain_ent_ref(x->>'src', refmap); d := brain_ent_ref(x->>'dst', refmap);
    if s is null or d is null or s = d
       or not (s = 'me' or exists (select 1 from entities where id = s) or exists (select 1 from jsonb_array_elements(newents) ne where ne->>'id' = s))
       or not (d = 'me' or exists (select 1 from entities where id = d) or exists (select 1 from jsonb_array_elements(newents) ne where ne->>'id' = d))
    then dropped := dropped + 1; continue; end if;
    edges_ := edges_ || jsonb_build_array(jsonb_build_object('src', s, 'rel', x->>'rel', 'dst', d));
  end loop;

  return jsonb_build_object('ambiguous', '[]'::jsonb, 'dropped', dropped, 'refmap', refmap, 'diff', jsonb_build_object(
    'entities', newents, 'claims', claims, 'commitments', comms,
    'commitment_updates', coalesce(p_ex->'commitment_updates', '[]'), 'pursuit_updates', pups,
    'contacts', contacts_, 'stories', coalesce(p_ex->'stories', '[]'), 'edges', edges_));
end $$;

revoke execute on function brain_match_entity(text, text, text, text[]), brain_resolve(bigint, jsonb, jsonb),
  brain_used_refs(jsonb) from public, anon, authenticated;
