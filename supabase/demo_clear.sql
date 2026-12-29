-- Removes the fictional demo data loaded by ./install.sh demo. Your own data is not touched:
-- only rows that came from the demo sources (external ids sample-01 to sample-10) and the demo people and firms go.
create temporary table demo_src as select id from raw_events where (provider = 'granola' and external_id like 'sample-%') or (provider = 'reflection' and external_id = 'weekly-sample');
delete from story_events where raw_event_id in (select id from demo_src);
delete from goal_progress where raw_event_id in (select id from demo_src);
delete from commitments where raw_event_id in (select id from demo_src);
delete from edges where raw_event_id in (select id from demo_src);
delete from facts where raw_event_id in (select id from demo_src);
delete from contacts where raw_event_id in (select id from demo_src);
delete from entities e
 where e.id in ('atlas','atlas-ny','dev-patel','jordan-park','leo-grant','maya-torres','meridian','meridian-ny','meridian-sf','nora-ali','priya-shah','riley-chen','theme-adoption')
   and not exists (select 1 from facts f where f.subject = e.id or f.value_entity = e.id)
   and not exists (select 1 from edges g where g.src = e.id or g.dst = e.id)
   and not exists (select 1 from commitments c where c.owner = e.id or c.beneficiary = e.id);
delete from stories s where s.id in ('meridian-recruiting', 'office-decision', 'pitch', 'atlas-recruiting', 'case-prep')
   and not exists (select 1 from story_events x where x.story_id = s.id);
delete from raw_events where id in (select id from demo_src);
select 'demo data removed' as result;
