-- End-to-end check of a blank install: install, setup, goals, pursuits, demo data, screens, demo-clear.
-- Run with: python3 test/run.py  (needs a local Postgres 16; see test/README.md)
\set ON_ERROR_STOP 1
do $$ declare r jsonb; begin
  r := brain_install('https://abcdefghijkl.supabase.co', array['agent']::text[]);
  assert r ? 'connector_url' and r ? 'agent_key', 'install returns the connector url and agent key';
  assert (brain_install('https://abcdefghijkl.supabase.co', array['agent']::text[]))->>'connector_url' = r->>'connector_url', 'install is idempotent';
end $$;
do $$ begin
  assert not (brain_doctor()->>'ok')::boolean, 'doctor flags a brain with no owner';
  perform brain_setup('{"owner_name":"Alex Rivera","timezone":"America/Chicago","owner_pronouns":"she","owner_emails":["alex@example.com"],"school_entity":"state-u","school_names":["State University"]}');
  assert brain_tz() = 'America/Chicago' and brain_owner_name() = 'Alex Rivera', 'setup stores owner and timezone';
  assert 'alex rivera' = any(brain_owner_aliases()), 'owner name counts as an alias';
  perform brain_upsert_goal('{"id":"center","kind":"center","title":"Land a product role and stay healthy"}');
  perform brain_upsert_goal('{"id":"box:career","kind":"box","title":"Career","parent_id":"center","box_key":"career"}');
  perform brain_upsert_goal('{"id":"action:career:1","kind":"action","title":"Two coffee chats a week","parent_id":"box:career","weekly_target":2,"unit":"chats"}');
  perform brain_upsert_pursuit('{"id":"job-search","kind":"area","title":"Summer internship search","goal_id":"box:career"}');
  perform brain_upsert_pursuit('{"id":"firm:acme","kind":"firm","title":"Acme Robotics","parent_id":"job-search","stage":"networking"}');
end $$;
\i supabase/demo.sql
do $$ declare n int; begin
  select count(*) into n from commitments where status = 'open'; assert n > 0, 'demo creates open tasks';
  assert desk_control(now()) ? 'tasks', 'control screen renders';
  assert jsonb_array_length(desk_workbench()) >= 2, 'workbench lists pursuits';
  assert desk_goals() ? 'boxes', 'goals screen renders';
  assert desk_people() ? 'orgs', 'people screen renders';
  assert desk_gtd('projects', null) ? 'items', 'GTD projects renders';
  assert brain_daily_brief(current_date) is not null, 'daily brief renders';
  assert (brain_extract_static())::text like '%ALEX RIVERA%', 'compiler context names the owner';
end $$;
\i supabase/demo_clear.sql
do $$ declare n int; begin
  select count(*) into n from raw_events; assert n = 0, 'demo-clear removes demo sources';
  select count(*) into n from entities where id not in ('me', 'state-u'); assert n = 0, 'demo-clear removes demo people';
  select count(*) into n from pursuits; assert n = 2, 'demo-clear keeps the owner''s pursuits';
end $$;
select 'e2e passed' as result;
