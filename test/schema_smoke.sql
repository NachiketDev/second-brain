\set ON_ERROR_STOP 0
select brain_setup('{"owner_name": "Alex Rivera", "owner_aliases": ["alex"], "timezone": "America/Chicago", "school_entity": "state-u", "school_names": ["State University"]}');
\pset pager off
-- settings via setup




select 'tz' t, brain_tz(), brain_owner_name(), brain_owner_aliases(), ny_today();
select 'ingest' t, ingest_raw('checkin', 'smoke-1', now(), 'Evening check-in',
  'Met Priya Shah from Acme Robotics for coffee. I promised to send her my deck by Friday.', null, 'checkin', '{}'::jsonb);
select 'task' t, brain_add_task('Send Priya the deck', current_date + 3, null, null, null, 'desk', null, 30);
select 'claim' t, claim_raw_events(5);
select 'static' t, length(brain_extract_static()::text);
select 'event' t, left(brain_extract_event((select max(id) from raw_events))::text, 200);
select 'resolve' t, left(brain_resolve((select max(id) from raw_events),
  '{"people":[{"ref":"p1","name":"Priya Shah"}],"orgs":[{"ref":"o1","name":"Acme Robotics"}],
    "claims":[{"subject":"p1","predicate":"role","value":"works at Acme Robotics"}],
    "edges":[{"src":"p1","rel":"works_at","dst":"o1"}],
    "commitments":[{"owner":"me","action":"Send Priya the deck","due":null}]}'::jsonb, '{}'::jsonb)::text, 400);
select 'brief' t, left(brain_daily_brief(current_date)::text, 300);
select 'control' t, left(desk_control(now())::text, 300);
select 'gtd' t, left(desk_gtd('next_actions', null)::text, 200);
select 'health' t, left(brain_compiler_health()::text, 200);
select 'mirror' t, left(desk_mirror(date_trunc('month', now())::date)::text, 200);
select 'asks' t, left(brain_open_asks()::text, 200);
select 'search' t, left(brain_search('Priya', 5)::text, 200);
