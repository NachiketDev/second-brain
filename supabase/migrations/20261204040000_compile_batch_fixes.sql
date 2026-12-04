-- Fixes on top of compile_batch (4 Dec), applied live the same night:
-- * auto-outreach: a row whose person equals the firm, or that has no firm (Instinct logs applications this way),
--   files an org only, never a person; HBS / student titles get studies_at, not works_at; crm_stage becomes a claim.
--   17 companies filed as people by the first pass were merged into their orgs or retyped (kv entity_type_fixes,
--   kv entity_merges); EQT event 344 forgotten.
-- * followups_bundle also returns brain_open_asks() (Instinct coordination); wrapup also takes answers[] (brain_answer_ask).
-- * brain_set_entity_type(id, type, note) for entities filed with the wrong type.
-- Final live definitions: see pg_get_functiondef for brain_auto_outreach, brain_followups_bundle, brain_wrapup.

create or replace function brain_set_entity_type(p_id text, p_type text, p_note text) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare old text;
begin
  if p_type not in ('person','org','office','topic','goal','project') then raise exception 'bad type %', p_type; end if;
  select type into old from entities where id = p_id for update;
  if not found then raise exception 'No entity %', p_id; end if;
  update entities set type = p_type, updated_at = now() where id = p_id;
  insert into kv(key, value) values ('entity_type_fixes', '[]'::jsonb) on conflict (key) do nothing;
  update kv set value = value || jsonb_build_array(jsonb_build_object('id', p_id, 'from', old, 'to', p_type, 'note', p_note, 'at', now())),
    updated_at = now() where key = 'entity_type_fixes';
  return jsonb_build_object('id', p_id, 'from', old, 'to', p_type);
end $$;
revoke execute on function brain_set_entity_type(text, text, text) from public, anon, authenticated;
grant execute on function brain_set_entity_type(text, text, text) to service_role;
