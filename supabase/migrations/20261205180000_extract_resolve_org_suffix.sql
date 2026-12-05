-- "Bain & Company", "Acme, Inc." match "Bain", "Acme": try the name without a legal suffix before creating anything.
create or replace function brain_org_core(n text) returns text
language sql immutable set search_path = public, pg_temp as $$
  select btrim(regexp_replace(lower(coalesce(n, '')),
    '[,\s]+(&|and)\s+(company|co\.?)$|[,\s]+(inc\.?|llc|l\.l\.c\.|ltd\.?|limited|corp\.?|corporation|plc|gmbh|lp|l\.p\.)$', '', 'i'))
$$;

create or replace function brain_match_entity_v2(p_name text, p_type text default null, p_email text default null,
                                                 p_ro text[] default '{}')
returns jsonb language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare r jsonb; core text;
begin
  r := brain_match_entity(p_name, p_type, p_email, p_ro);
  if r->>'status' <> 'new' or coalesce(p_type, 'person') = 'person' then return r; end if;
  core := brain_org_core(p_name);
  if core = lower(btrim(p_name)) or core = '' then return r; end if;
  return brain_match_entity(core, p_type, null, p_ro);
end $$;
revoke execute on function brain_match_entity_v2(text, text, text, text[]) from public, anon, authenticated;

-- brain_resolve calls the v2 matcher
do $$
declare d text;
begin
  d := pg_get_functiondef('brain_resolve(bigint, jsonb, jsonb)'::regprocedure);
  d := replace(d, 'r := brain_match_entity(nm, m->>''type'', m->>''email'', ro);', 'r := brain_match_entity_v2(nm, m->>''type'', m->>''email'', ro);');
  if position('brain_match_entity_v2' in d) = 0 then raise exception 'patch point not found'; end if;
  execute d;
end $$;

-- Config: meetings, conversations and check-ins use this model (the rest use gemini_model or flash-lite).
insert into kv (key, value, updated_at) values ('gemini_model_rich', '"gemini-3.5-flash"', now())
on conflict (key) do update set value = excluded.value, updated_at = now();
