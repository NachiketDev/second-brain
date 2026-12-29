-- Second Brain baseline schema. Generated from a running install; apply to an empty Supabase project.


-- Extensions (Supabase has these available; enable them on a new project).
create extension if not exists pg_trgm schema extensions;
create extension if not exists pgcrypto schema extensions;
create extension if not exists "uuid-ossp" schema extensions;
do $$ begin create extension if not exists pg_net; exception when others then raise notice 'pg_net: %', sqlerrm; end $$;
do $$ begin create extension if not exists pg_cron; exception when others then raise notice 'pg_cron: %', sqlerrm; end $$;
set check_function_bodies = off;


-- ===== settings =====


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


-- ===== seqs =====


-- ===== tables =====

create table public.agent_asks (
  id bigserial not null,
  at timestamp with time zone default now() not null,
  from_agent text default 'instinct'::text not null,
  kind text not null,
  subject text,
  text text not null,
  due date,
  status text default 'open'::text not null,
  answer text,
  answered_at timestamp with time zone,
  answered_by text,
  run_id text
);

create table public.agent_flags (
  key text not null,
  at timestamp with time zone default now() not null,
  text text not null,
  emailed_at timestamp with time zone
);

create table public.calendar_events (
  uid text not null,
  title text,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone,
  attendees jsonb default '[]'::jsonb not null,
  location text,
  description text,
  updated_at timestamp with time zone default now() not null
);

create table public.change_log (
  id bigserial not null,
  at timestamp with time zone default now() not null,
  table_name text not null,
  row_id text not null,
  op text not null,
  summary text,
  before jsonb,
  after jsonb,
  raw_event_id bigint,
  run_id text,
  reason text,
  seen_by_agents boolean default false not null
);

create table public.commitments (
  id bigserial not null,
  owner text not null,
  beneficiary text,
  action text not null,
  due_at date,
  status text default 'open'::text not null,
  raw_event_id bigint not null,
  evidence text not null,
  run_id text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  pursuit_id text,
  goal_id text,
  source text default 'compiler'::text not null,
  gtask_id text,
  gtask_state text,
  estimate_min integer,
  completed_at timestamp with time zone,
  gtask_list text,
  is_event boolean default false not null,
  estimate_source text,
  context text,
  clarified_at timestamp with time zone
);

create table public.contacts (
  id bigserial not null,
  entity_id text not null,
  kind text not null,
  value text not null,
  raw_event_id bigint,
  created_at timestamp with time zone default now() not null
);

create table public.day_priorities (
  day date not null,
  rank smallint not null,
  commitment_id bigint not null,
  set_by text default 'checkin'::text not null,
  set_at timestamp with time zone default now() not null
);

create table public.dependencies (
  commitment_id bigint not null,
  fact_key text not null,
  fact_id bigint
);

create table public.diary_entries (
  day date not null,
  body text not null,
  mood text,
  quotes jsonb default '[]'::jsonb not null,
  people text[] default '{}'::text[] not null,
  pursuits text[] default '{}'::text[] not null,
  boxes text[] default '{}'::text[] not null,
  source_ids bigint[] default '{}'::bigint[] not null,
  written_by text default 'compiler'::text not null,
  compiled_at timestamp with time zone,
  his_edited_at timestamp with time zone,
  run_id text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.diary_revisions (
  id bigserial not null,
  day date not null,
  body text not null,
  mood text,
  written_by text not null,
  at timestamp with time zone default now() not null
);

create table public.edges (
  src text not null,
  rel text not null,
  dst text not null,
  raw_event_id bigint not null
);

create table public.entities (
  id text not null,
  type text not null,
  name text not null,
  aliases jsonb default '[]'::jsonb not null,
  summary text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.fact_decay (
  predicate text not null,
  days integer not null
);

create table public.facts (
  id bigserial not null,
  subject text not null,
  predicate text not null,
  value text not null,
  value_entity text,
  kind text not null,
  class text not null,
  confidence real default 0.8 not null,
  valid_from timestamp with time zone not null,
  valid_to timestamp with time zone,
  learned_at timestamp with time zone default now() not null,
  status text default 'current'::text not null,
  raw_event_id bigint not null,
  evidence text not null,
  supersedes bigint,
  run_id text
);

create table public.goal_progress (
  id bigint generated always as identity not null,
  goal_id text not null,
  day date not null,
  count integer not null,
  source text default 'checkin'::text not null,
  raw_event_id bigint,
  note text,
  created_at timestamp with time zone default now() not null
);

create table public.goals (
  id text not null,
  kind text not null,
  parent_id text,
  box_key text,
  title text not null,
  weekly_target numeric,
  unit text,
  sort integer default 0 not null,
  status text default 'active'::text not null,
  source_fact_id bigint,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  tracker text
);

create table public.gtd_review_steps (
  week_start date not null,
  step text not null,
  done_at timestamp with time zone default now() not null
);

create table public.kv (
  key text not null,
  value jsonb,
  updated_at timestamp with time zone default now()
);

create table public.mirror_reviews (
  month date not null,
  answers jsonb default '{}'::jsonb not null,
  decisions jsonb default '{}'::jsonb not null,
  commitment_ids bigint[] default '{}'::bigint[] not null,
  opened_at timestamp with time zone default now() not null,
  closed_at timestamp with time zone,
  summary_event bigint
);

create table public.outreach_log (
  id bigserial not null,
  at timestamp with time zone default now() not null,
  person text not null,
  firm text,
  title text,
  event text not null,
  channel text default 'linkedin'::text not null,
  note text,
  linkedin_url text,
  follow_up date,
  source text default 'instinct'::text not null,
  raw_event_id bigint,
  over_cap boolean default false not null,
  note_version text,
  crm_stage text,
  next_action_due date
);

create table public.patterns (
  id text not null,
  title text not null,
  description text not null,
  class text not null,
  raw_event_ids jsonb not null,
  updated_at timestamp with time zone default now() not null,
  first_seen timestamp with time zone,
  last_seen timestamp with time zone,
  status text default 'active'::text not null,
  pursuit_id text
);

create table public.proposals (
  id bigserial not null,
  agent text not null,
  kind text not null,
  title text not null,
  body text,
  payload jsonb default '{}'::jsonb not null,
  priority integer default 2 not null,
  status text default 'pending'::text not null,
  dedupe_key text,
  related jsonb default '{}'::jsonb not null,
  token text default replace((gen_random_uuid())::text, '-'::text, ''::text) not null,
  created_at timestamp with time zone default now() not null,
  decided_at timestamp with time zone,
  result jsonb,
  feedback jsonb
);

create table public.pursuits (
  id text not null,
  parent_id text,
  kind text not null,
  title text not null,
  goal_id text,
  stage text,
  deadline date,
  status text default 'active'::text not null,
  summary text,
  summary_at timestamp with time zone,
  story_id text,
  org_entity text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.raw_events (
  id bigserial not null,
  provider text not null,
  external_id text not null,
  content_hash text not null,
  kind text default 'meeting'::text not null,
  occurred_at timestamp with time zone not null,
  title text,
  content text,
  payload jsonb default '{}'::jsonb not null,
  consent_scope text default 'full'::text not null,
  received_at timestamp with time zone default now() not null,
  status text default 'pending'::text not null,
  attempts integer default 0 not null,
  error text,
  compiled_at timestamp with time zone,
  revision_of bigint,
  claimed_at timestamp with time zone
);

create table public.runs (
  id text not null,
  agent text not null,
  prompt_version text,
  model text,
  raw_event_id bigint,
  started_at timestamp with time zone default now() not null,
  finished_at timestamp with time zone,
  status text,
  input_tokens integer,
  output_tokens integer,
  error text
);

create table public.stories (
  id text not null,
  title text not null,
  status text default 'active'::text not null,
  summary text,
  importance real default 0.5 not null,
  updated_at timestamp with time zone default now() not null
);

create table public.story_events (
  story_id text not null,
  raw_event_id bigint not null,
  note text
);

create table public.time_blocks (
  id bigserial not null,
  commitment_id bigint,
  pursuit_id text,
  goal_id text,
  title text,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  kind text default 'planned'::text not null,
  gcal_event_id text,
  gcal_state text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  gcal_error text,
  gcal_tries integer default 0 not null
);


-- ===== cons_nonfk =====

alter table public.goal_progress add constraint goal_progress_count_check CHECK ((count >= 0));

alter table public.goal_progress add constraint goal_progress_goal_id_day_source_key UNIQUE (goal_id, day, source);

alter table public.goal_progress add constraint goal_progress_pkey PRIMARY KEY (id);

alter table public.goal_progress add constraint goal_progress_source_check CHECK ((source = ANY (ARRAY['checkin'::text, 'voice'::text, 'desk'::text])));

alter table public.diary_entries add constraint diary_entries_pkey PRIMARY KEY (day);

alter table public.diary_entries add constraint diary_entries_written_by_check CHECK ((written_by = ANY (ARRAY['compiler'::text, 'his'::text])));

alter table public.diary_revisions add constraint diary_revisions_pkey PRIMARY KEY (id);

alter table public.mirror_reviews add constraint mirror_reviews_pkey PRIMARY KEY (month);

alter table public.outreach_log add constraint outreach_log_channel_check CHECK ((channel = ANY (ARRAY['linkedin'::text, 'email'::text, 'phone'::text, 'video_call'::text, 'in_person'::text, 'event'::text, 'intro'::text])));

alter table public.outreach_log add constraint outreach_log_crm_stage_check CHECK (((crm_stage IS NULL) OR (crm_stage = ANY (ARRAY['universe'::text, 'target'::text, 'contacted'::text, 'connected'::text, 'conversation'::text, 'champion'::text, 'opportunity'::text, 'offer'::text, 'closed'::text]))));

alter table public.outreach_log add constraint outreach_log_event_check CHECK ((event = ANY (ARRAY['target'::text, 'invite_sent'::text, 'accepted'::text, 'message_sent'::text, 'nudge_sent'::text, 'replied'::text, 'call_booked'::text, 'call_done'::text, 'thanks_sent'::text, 'blocked'::text, 'declined'::text, 'note'::text])));

alter table public.outreach_log add constraint outreach_log_pkey PRIMARY KEY (id);

alter table public.agent_flags add constraint agent_flags_pkey PRIMARY KEY (key);

alter table public.agent_asks add constraint agent_asks_from_agent_check CHECK ((from_agent = ANY (ARRAY['instinct'::text, 'muse'::text, 'agent'::text, 'claude'::text])));

alter table public.agent_asks add constraint agent_asks_kind_check CHECK ((kind = ANY (ARRAY['brief'::text, 'qa'::text, 'lookup'::text, 'question'::text, 'prep'::text, 'plan'::text, 'flag'::text])));

alter table public.agent_asks add constraint agent_asks_pkey PRIMARY KEY (id);

alter table public.agent_asks add constraint agent_asks_status_check CHECK ((status = ANY (ARRAY['open'::text, 'answered'::text, 'closed'::text])));

alter table public.entities add constraint entities_pkey PRIMARY KEY (id);

alter table public.entities add constraint entities_type_check CHECK ((type = ANY (ARRAY['self'::text, 'person'::text, 'org'::text, 'office'::text, 'topic'::text, 'goal'::text, 'project'::text])));

alter table public.facts add constraint facts_class_check CHECK ((class = ANY (ARRAY['observed'::text, 'declared'::text, 'inferred'::text])));

alter table public.facts add constraint facts_kind_check CHECK ((kind = ANY (ARRAY['fact'::text, 'preference'::text, 'plan'::text, 'decision'::text, 'advice'::text, 'feedback'::text, 'hypothesis'::text])));

alter table public.facts add constraint facts_pkey PRIMARY KEY (id);

alter table public.facts add constraint facts_status_check CHECK ((status = ANY (ARRAY['current'::text, 'superseded'::text, 'retracted'::text])));

alter table public.facts add constraint inferred_is_not_fact CHECK ((NOT ((class = 'inferred'::text) AND (kind = 'fact'::text))));

alter table public.raw_events add constraint raw_events_consent_scope_check CHECK ((consent_scope = ANY (ARRAY['full'::text, 'restricted'::text, 'exclude'::text])));

alter table public.raw_events add constraint raw_events_pkey PRIMARY KEY (id);

alter table public.raw_events add constraint raw_events_provider_external_id_content_hash_key UNIQUE (provider, external_id, content_hash);

alter table public.raw_events add constraint raw_events_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'processing'::text, 'compiled'::text, 'failed'::text, 'skipped'::text])));

alter table public.commitments add constraint commitments_context_check CHECK ((context = ANY (ARRAY['calls'::text, 'computer'::text, 'errands'::text, 'campus'::text, 'home'::text, 'anywhere'::text])));

alter table public.commitments add constraint commitments_estimate_min_check CHECK ((estimate_min > 0));

alter table public.commitments add constraint commitments_estimate_source_check CHECK ((estimate_source = ANY (ARRAY['default'::text, 'compiler'::text, 'his'::text])));

alter table public.commitments add constraint commitments_gtask_state_check CHECK ((gtask_state = ANY (ARRAY['to_create'::text, 'to_update'::text, 'synced'::text, 'to_complete'::text, 'to_reopen'::text, 'error'::text])));

alter table public.commitments add constraint commitments_pkey PRIMARY KEY (id);

alter table public.commitments add constraint commitments_raw_event_id_action_key UNIQUE (raw_event_id, action);

alter table public.commitments add constraint commitments_source_check CHECK ((source = ANY (ARRAY['compiler'::text, 'checkin'::text, 'voice'::text, 'desk'::text, 'google'::text, 'backfill'::text])));

alter table public.commitments add constraint commitments_status_check CHECK ((status = ANY (ARRAY['open'::text, 'done'::text, 'dropped'::text, 'needs_review'::text, 'unknown'::text, 'someday'::text])));

alter table public.calendar_events add constraint calendar_events_pkey PRIMARY KEY (uid);

alter table public.dependencies add constraint dependencies_pkey PRIMARY KEY (commitment_id, fact_key);

alter table public.stories add constraint stories_pkey PRIMARY KEY (id);

alter table public.story_events add constraint story_events_pkey PRIMARY KEY (story_id, raw_event_id);

alter table public.edges add constraint edges_pkey PRIMARY KEY (src, rel, dst, raw_event_id);

alter table public.change_log add constraint change_log_pkey PRIMARY KEY (id);

alter table public.runs add constraint runs_pkey PRIMARY KEY (id);

alter table public.gtd_review_steps add constraint gtd_review_steps_pkey PRIMARY KEY (week_start, step);

alter table public.gtd_review_steps add constraint gtd_review_steps_step_check CHECK ((step = ANY (ARRAY['inbox'::text, 'past'::text, 'next'::text, 'waiting'::text, 'projects'::text, 'someday'::text])));

alter table public.kv add constraint kv_pkey PRIMARY KEY (key);

alter table public.proposals add constraint proposals_dedupe_key_key UNIQUE (dedupe_key);

alter table public.proposals add constraint proposals_kind_check CHECK ((kind = ANY (ARRAY['task'::text, 'calendar'::text, 'briefing'::text, 'followup'::text, 'review'::text, 'info'::text])));

alter table public.proposals add constraint proposals_pkey PRIMARY KEY (id);

alter table public.proposals add constraint proposals_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'dismissed'::text, 'executed'::text, 'failed'::text, 'expired'::text])));

alter table public.patterns add constraint pattern_needs_two CHECK ((jsonb_array_length(raw_event_ids) >= 2));

alter table public.patterns add constraint patterns_class_check CHECK ((class = ANY (ARRAY['observed'::text, 'inferred'::text])));

alter table public.patterns add constraint patterns_pkey PRIMARY KEY (id);

alter table public.patterns add constraint patterns_status_check CHECK ((status = ANY (ARRAY['active'::text, 'resolved'::text, 'retired'::text])));

alter table public.pursuits add constraint pursuits_kind_check CHECK ((kind = ANY (ARRAY['area'::text, 'firm'::text, 'project'::text, 'workstream'::text])));

alter table public.pursuits add constraint pursuits_pkey PRIMARY KEY (id);

alter table public.pursuits add constraint pursuits_stage_check CHECK ((stage = ANY (ARRAY['researching'::text, 'networking'::text, 'applied'::text, 'test'::text, 'first round'::text, 'final round'::text, 'offer'::text, 'closed'::text])));

alter table public.pursuits add constraint pursuits_status_check CHECK ((status = ANY (ARRAY['active'::text, 'paused'::text, 'done'::text, 'dropped'::text])));

alter table public.day_priorities add constraint day_priorities_pkey PRIMARY KEY (day, rank);

alter table public.day_priorities add constraint day_priorities_rank_check CHECK (((rank >= 1) AND (rank <= 3)));

alter table public.contacts add constraint contacts_entity_id_kind_value_key UNIQUE (entity_id, kind, value);

alter table public.contacts add constraint contacts_kind_check CHECK ((kind = ANY (ARRAY['email'::text, 'linkedin'::text, 'phone'::text])));

alter table public.contacts add constraint contacts_pkey PRIMARY KEY (id);

alter table public.fact_decay add constraint fact_decay_days_check CHECK ((days > 0));

alter table public.fact_decay add constraint fact_decay_pkey PRIMARY KEY (predicate);

alter table public.goals add constraint goals_kind_check CHECK ((kind = ANY (ARRAY['center'::text, 'box'::text, 'action'::text])));

alter table public.goals add constraint goals_pkey PRIMARY KEY (id);

alter table public.goals add constraint goals_status_check CHECK ((status = ANY (ARRAY['active'::text, 'paused'::text, 'retired'::text])));

alter table public.time_blocks add constraint time_blocks_check CHECK ((ends_at > starts_at));

alter table public.time_blocks add constraint time_blocks_gcal_state_check CHECK ((gcal_state = ANY (ARRAY['to_create'::text, 'to_update'::text, 'to_delete'::text, 'synced'::text, 'error'::text])));

alter table public.time_blocks add constraint time_blocks_kind_check CHECK ((kind = ANY (ARRAY['planned'::text, 'actual'::text])));

alter table public.time_blocks add constraint time_blocks_pkey PRIMARY KEY (id);


-- ===== cons_fk =====

alter table public.goal_progress add constraint goal_progress_goal_id_fkey FOREIGN KEY (goal_id) REFERENCES goals(id);

alter table public.goal_progress add constraint goal_progress_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.facts add constraint facts_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.facts add constraint facts_subject_fkey FOREIGN KEY (subject) REFERENCES entities(id);

alter table public.facts add constraint facts_supersedes_fkey FOREIGN KEY (supersedes) REFERENCES facts(id);

alter table public.facts add constraint facts_value_entity_fkey FOREIGN KEY (value_entity) REFERENCES entities(id);

alter table public.raw_events add constraint raw_events_revision_of_fkey FOREIGN KEY (revision_of) REFERENCES raw_events(id);

alter table public.commitments add constraint commitments_beneficiary_fkey FOREIGN KEY (beneficiary) REFERENCES entities(id);

alter table public.commitments add constraint commitments_goal_id_fkey FOREIGN KEY (goal_id) REFERENCES goals(id);

alter table public.commitments add constraint commitments_owner_fkey FOREIGN KEY (owner) REFERENCES entities(id);

alter table public.commitments add constraint commitments_pursuit_id_fkey FOREIGN KEY (pursuit_id) REFERENCES pursuits(id);

alter table public.commitments add constraint commitments_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.dependencies add constraint dependencies_commitment_id_fkey FOREIGN KEY (commitment_id) REFERENCES commitments(id) ON DELETE CASCADE;

alter table public.dependencies add constraint dependencies_fact_id_fkey FOREIGN KEY (fact_id) REFERENCES facts(id);

alter table public.story_events add constraint story_events_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.story_events add constraint story_events_story_id_fkey FOREIGN KEY (story_id) REFERENCES stories(id);

alter table public.edges add constraint edges_dst_fkey FOREIGN KEY (dst) REFERENCES entities(id);

alter table public.edges add constraint edges_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.edges add constraint edges_src_fkey FOREIGN KEY (src) REFERENCES entities(id);

alter table public.patterns add constraint patterns_pursuit_id_fkey FOREIGN KEY (pursuit_id) REFERENCES pursuits(id);

alter table public.pursuits add constraint pursuits_goal_id_fkey FOREIGN KEY (goal_id) REFERENCES goals(id);

alter table public.pursuits add constraint pursuits_org_entity_fkey FOREIGN KEY (org_entity) REFERENCES entities(id);

alter table public.pursuits add constraint pursuits_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES pursuits(id);

alter table public.pursuits add constraint pursuits_story_id_fkey FOREIGN KEY (story_id) REFERENCES stories(id);

alter table public.day_priorities add constraint day_priorities_commitment_id_fkey FOREIGN KEY (commitment_id) REFERENCES commitments(id);

alter table public.contacts add constraint contacts_entity_id_fkey FOREIGN KEY (entity_id) REFERENCES entities(id);

alter table public.contacts add constraint contacts_raw_event_id_fkey FOREIGN KEY (raw_event_id) REFERENCES raw_events(id);

alter table public.goals add constraint goals_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES goals(id);

alter table public.goals add constraint goals_source_fact_id_fkey FOREIGN KEY (source_fact_id) REFERENCES facts(id);

alter table public.time_blocks add constraint time_blocks_commitment_id_fkey FOREIGN KEY (commitment_id) REFERENCES commitments(id);

alter table public.time_blocks add constraint time_blocks_goal_id_fkey FOREIGN KEY (goal_id) REFERENCES goals(id);

alter table public.time_blocks add constraint time_blocks_pursuit_id_fkey FOREIGN KEY (pursuit_id) REFERENCES pursuits(id);


-- ===== indexes =====

CREATE INDEX facts_subject ON public.facts USING btree (subject, predicate, status);

CREATE INDEX change_log_unseen ON public.change_log USING btree (seen_by_agents, at);

CREATE INDEX raw_events_pending ON public.raw_events USING btree (status, received_at);

CREATE INDEX outreach_log_person ON public.outreach_log USING btree (lower(person), at DESC);

CREATE INDEX pursuits_parent ON public.pursuits USING btree (parent_id);

CREATE UNIQUE INDEX commitments_gtask ON public.commitments USING btree (gtask_id) WHERE (gtask_id IS NOT NULL);

CREATE INDEX agent_asks_open ON public.agent_asks USING btree (status, at);

CREATE INDEX diary_revisions_day ON public.diary_revisions USING btree (day, at DESC);

CREATE INDEX commitments_pursuit ON public.commitments USING btree (pursuit_id);

CREATE INDEX time_blocks_start ON public.time_blocks USING btree (starts_at);


-- ===== functions =====

CREATE OR REPLACE FUNCTION public.decide_commitment(p_id bigint, p_status text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  perform set_config('brain.reason', p_reason, true);
  perform set_config('brain.run_id', 'user-decision', true);
  update commitments set status = p_status, updated_at = now() where id = p_id;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_ctx(k text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$ select nullif(current_setting('brain.' || k, true), '') $function$
;

CREATE OR REPLACE FUNCTION public.fail_raw_event(p_id bigint, p_error text)
 RETURNS void
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  update raw_events set status = 'failed', error = left(p_error, 2000) where id = p_id
$function$
;

CREATE OR REPLACE FUNCTION public.save_briefing(p_calendar_uid text, p_starts_at timestamp with time zone, p_title text, p_body text, p_entities jsonb DEFAULT '[]'::jsonb)
 RETURNS bigint
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  insert into proposals (agent, kind, title, body, priority, dedupe_key, related)
  values ('prep', 'briefing', p_title, p_body, 1, 'prep:' || p_calendar_uid || ':' || p_starts_at,
          jsonb_build_object('calendar_uid', p_calendar_uid, 'entities', p_entities, 'prompt_version', 'briefing-v1'))
  on conflict (dedupe_key) do nothing
  returning id
$function$
;

CREATE OR REPLACE FUNCTION public.log_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  rid text; summ text; o text;
begin
  if tg_table_name = 'facts' then
    rid := new.id::text;
    if tg_op = 'INSERT' then
      o := 'insert'; summ := format('%s · %s = %s', new.subject, new.predicate, new.value);
    elsif old.status = 'current' and new.status = 'superseded' then
      o := 'supersede'; summ := format('%s · %s: "%s" replaced', new.subject, new.predicate, new.value);
    elsif old.status is distinct from new.status then
      o := 'update'; summ := format('%s · %s now %s', new.subject, new.predicate, new.status);
    else return new; end if;
  elsif tg_table_name = 'commitments' then
    rid := new.id::text;
    if tg_op = 'INSERT' then o := 'insert'; summ := format('new commitment (%s): %s', new.owner, new.action);
    elsif old.status is distinct from new.status then
      o := case when new.status = 'needs_review' then 'flag' else 'update' end;
      summ := format('commitment %s -> %s: %s', old.status, new.status, new.action);
    elsif old.due_at is distinct from new.due_at then
      o := 'update'; summ := format('deadline %s -> %s: %s', old.due_at, new.due_at, new.action);
    else return new; end if;
  elsif tg_table_name = 'entities' then
    rid := new.id;
    if tg_op = 'INSERT' then o := 'insert'; summ := format('new %s: %s', new.type, new.name);
    elsif old.summary is distinct from new.summary or old.aliases is distinct from new.aliases then
      o := 'update'; summ := format('updated %s', new.name);
    else return new; end if;
  elsif tg_table_name = 'stories' then
    rid := new.id;
    o := lower(tg_op); summ := format('story %s: %s', lower(tg_op), new.title);
  else
    return new;
  end if;
  insert into change_log (table_name, row_id, op, summary, before, after, raw_event_id, run_id, reason)
  values (tg_table_name, rid, o, summ,
          case when tg_op = 'UPDATE' then to_jsonb(old) end, to_jsonb(new),
          brain_ctx('raw_event_id')::bigint, brain_ctx('run_id'),
          coalesce(brain_ctx('reason'), case when tg_op = 'INSERT' then 'extracted from source' end));
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.apply_diff(p_raw_event_id bigint, p_diff jsonb, p_run_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  ev raw_events; e jsonb; c jsonb; m jsonb; s jsonb; x jsonb; p jsonb; k text; a jsonb;
  known text[]; n_facts int := 0; n_comm int := 0; n_ent int := 0; n_upd int := 0; n_purs int := 0; n_cont int := 0;
  cid bigint; fid bigint; vf timestamptz; est int;
begin
  select * into ev from raw_events where id = p_raw_event_id for update;
  if not found then raise exception 'raw event % not found', p_raw_event_id; end if;
  if ev.status = 'compiled' then return jsonb_build_object('result', 'already_compiled'); end if;

  perform set_config('brain.raw_event_id', p_raw_event_id::text, true);
  perform set_config('brain.run_id', coalesce(p_run_id, ''), true);

  select array_agg(id) into known from entities;
  known := known || coalesce(array(select jsonb_array_elements(coalesce(p_diff->'entities','[]'))->>'id'), '{}');
  for c in select * from jsonb_array_elements(coalesce(p_diff->'claims','[]')) loop
    if not (c->>'subject' = any(known)) then raise exception 'claim subject unknown: %', c->>'subject'; end if;
    if c ? 'value_entity' and c->>'value_entity' is not null and not (c->>'value_entity' = any(known))
      then raise exception 'claim value_entity unknown: %', c->>'value_entity'; end if;
    if coalesce(c->>'evidence','') = '' then raise exception 'claim without evidence: %', c->>'predicate'; end if;
    if ev.consent_scope = 'restricted' and c->>'subject' <> 'me'
      then raise exception 'restricted source may only carry claims about the user'; end if;
  end loop;
  for m in select * from jsonb_array_elements(coalesce(p_diff->'commitments','[]') || coalesce(p_diff->'commitment_updates','[]')) loop
    if m ? 'owner' and not (m->>'owner' = any(known)) then raise exception 'commitment owner unknown: %', m->>'owner'; end if;
    if m ? 'action' and coalesce(m->>'evidence','') = '' then raise exception 'commitment without evidence'; end if;
    if nullif(m->>'pursuit_id','') is not null and not exists (select 1 from pursuits where id = m->>'pursuit_id')
       and not exists (select 1 from jsonb_array_elements(coalesce(p_diff->'pursuit_updates','[]')) pu where pu->>'id' = m->>'pursuit_id')
      then raise exception 'pursuit unknown: % (use an id from context.pursuits)', m->>'pursuit_id'; end if;
    if nullif(m->>'goal_id','') is not null and not exists (select 1 from goals where id = m->>'goal_id')
      then raise exception 'goal unknown: % (use an id from context.goals)', m->>'goal_id'; end if;
  end loop;
  for p in select * from jsonb_array_elements(coalesce(p_diff->'pursuit_updates','[]')) loop
    if nullif(p->>'id','') is null then raise exception 'pursuit update without id'; end if;
    if not exists (select 1 from pursuits where id = p->>'id') and coalesce(p->>'title','') = ''
      then raise exception 'new pursuit % needs a title and kind', p->>'id'; end if;
    if p ? 'stage' and nullif(p->>'stage','') is not null and p->>'stage' not in
       ('researching','networking','applied','test','first round','final round','offer','closed')
      then raise exception 'stage must be one of researching, networking, applied, test, first round, final round, offer, closed'; end if;
  end loop;
  for x in select * from jsonb_array_elements(coalesce(p_diff->'contacts','[]')) loop
    if not (x->>'entity' = any(known)) then raise exception 'contact for unknown entity: %', x->>'entity'; end if;
  end loop;

  for e in select * from jsonb_array_elements(coalesce(p_diff->'entities','[]')) loop
    insert into entities (id, type, name, aliases, summary)
    values (e->>'id', e->>'type', e->>'name', coalesce(e->'aliases','[]'), e->>'summary')
    on conflict (id) do update set
      aliases = (select coalesce(jsonb_agg(distinct a2), '[]') from jsonb_array_elements(entities.aliases || excluded.aliases) a2),
      summary = coalesce(excluded.summary, entities.summary),
      updated_at = now();
    n_ent := n_ent + 1;
  end loop;

  for p in select * from jsonb_array_elements(coalesce(p_diff->'pursuit_updates','[]')) loop
    perform brain_upsert_pursuit((select jsonb_object_agg(key, value) from jsonb_each(p)
      where key in ('id','summary','stage','deadline','status','title','kind','parent_id','goal_id','org_entity')
        and not (key = 'org_entity' and not exists (select 1 from entities where id = value #>> '{}'))));
    n_purs := n_purs + 1;
  end loop;

  for c in select * from jsonb_array_elements(coalesce(p_diff->'claims','[]')) loop
    vf := coalesce((c->>'valid_from')::timestamptz, ev.occurred_at);
    if not is_single_valued(c->>'predicate') and exists (
         select 1 from facts where subject = c->>'subject' and predicate = c->>'predicate'
         and value = c->>'value' and status = 'current') then
      continue;
    end if;
    perform set_config('brain.reason', coalesce(c->>'change_reason', 'extracted from source'), true);
    insert into facts (subject, predicate, value, value_entity, kind, class, confidence, valid_from,
                       raw_event_id, evidence, run_id, status)
    values (c->>'subject', c->>'predicate', c->>'value', nullif(c->>'value_entity',''), c->>'kind', c->>'class',
            coalesce((c->>'confidence')::real, 0.8), vf, p_raw_event_id, c->>'evidence', p_run_id,
            case when is_single_valued(c->>'predicate') then 'superseded' else 'current' end);
    if is_single_valued(c->>'predicate') then
      perform set_config('brain.reason', coalesce(c->>'change_reason', 'newer information'), true);
      perform rechain(c->>'subject', c->>'predicate');
      perform refresh_dependents((c->>'subject') || '|' || (c->>'predicate'));
    end if;
    for a in select * from jsonb_array_elements(coalesce(c->'affects_commitments','[]')) loop
      select id into fid from facts where subject = c->>'subject' and predicate = c->>'predicate' and status = 'current'
        order by valid_from desc limit 1;
      insert into dependencies values ((a #>> '{}')::bigint, (c->>'subject') || '|' || (c->>'predicate'), fid)
        on conflict do nothing;
    end loop;
    n_facts := n_facts + 1;
  end loop;

  perform set_config('brain.reason', 'explicit commitment in source', true);
  for m in select * from jsonb_array_elements(coalesce(p_diff->'commitments','[]')) loop
    cid := null;
    est := nullif(m->>'estimate_min','')::int;
    if coalesce(m->>'status','open') = 'open'
       and brain_dup_commitment(m->>'owner', m->>'action', nullif(m->>'due_at','')::date) is not null then
      continue;
    end if;
    insert into commitments (owner, beneficiary, action, due_at, status, raw_event_id, evidence, run_id,
                             pursuit_id, goal_id, estimate_min, estimate_source, is_event, source, gtask_state)
    values (m->>'owner', nullif(m->>'beneficiary',''), m->>'action', nullif(m->>'due_at','')::date,
            coalesce(m->>'status','open'), p_raw_event_id, m->>'evidence', p_run_id,
            nullif(m->>'pursuit_id',''), nullif(m->>'goal_id',''),
            case when m->>'owner' = 'me' then coalesce(est, 30) end,
            case when m->>'owner' = 'me' then case when est is null then 'default' else 'compiler' end end,
            coalesce((m->>'is_event')::boolean, false),
            case when ev.provider in ('checkin', 'correction') then 'checkin' else 'compiler' end,
            case when m->>'owner' = 'me' and coalesce(m->>'status','open') = 'open' then 'to_create' end)
    on conflict (raw_event_id, action) do nothing
    returning id into cid;
    if cid is not null then
      n_comm := n_comm + 1;
      for k in select jsonb_array_elements_text(coalesce(m->'depends_on','[]')) loop
        select id into fid from facts where subject || '|' || predicate = k and status = 'current'
          order by valid_from desc limit 1;
        insert into dependencies values (cid, k, fid) on conflict do nothing;
        perform refresh_dependents(k);
      end loop;
    end if;
  end loop;

  for m in select * from jsonb_array_elements(coalesce(p_diff->'commitment_updates','[]')) loop
    perform set_config('brain.reason', coalesce(m->>'reason', 'status update from source'), true);
    perform set_config('brain.estimate_by', 'compiler', true);
    update commitments set
      status       = coalesce(m->>'status', status),
      due_at       = coalesce(nullif(m->>'due_at','')::date, due_at),
      pursuit_id   = case when m ? 'pursuit_id' then nullif(m->>'pursuit_id','') else pursuit_id end,
      goal_id      = case when m ? 'goal_id' then nullif(m->>'goal_id','') else goal_id end,
      estimate_min = case when m ? 'estimate_min' and coalesce(estimate_source, '') <> 'his' then nullif(m->>'estimate_min','')::int else estimate_min end,
      is_event     = coalesce((m->>'is_event')::boolean, is_event),
      gtask_state  = case when gtask_id is not null and nullif(m->>'due_at','') is not null
                          and coalesce(gtask_state,'') not in ('to_complete', 'to_reopen') then 'to_update' else gtask_state end,
      updated_at = now()
    where id = (m->>'id')::bigint;
    perform set_config('brain.estimate_by', '', true);
    n_upd := n_upd + 1;
  end loop;

  for x in select * from jsonb_array_elements(coalesce(p_diff->'contacts','[]')) loop
    perform brain_add_contact(x->>'entity', coalesce(x->>'kind', 'email'), x->>'value', p_raw_event_id);
    n_cont := n_cont + 1;
  end loop;

  perform set_config('brain.reason', 'story touched by source', true);
  for s in select * from jsonb_array_elements(coalesce(p_diff->'stories','[]')) loop
    insert into stories (id, title, summary, importance)
    values (s->>'id', coalesce(s->>'title', s->>'id'), s->>'summary', coalesce((s->>'importance')::real, 0.5))
    on conflict (id) do update set summary = coalesce(excluded.summary, stories.summary), updated_at = now();
    insert into story_events values (s->>'id', p_raw_event_id, s->>'note') on conflict do nothing;
  end loop;
  for x in select * from jsonb_array_elements(coalesce(p_diff->'edges','[]')) loop
    insert into edges values (x->>'src', x->>'rel', x->>'dst', p_raw_event_id) on conflict do nothing;
  end loop;
  for p in select * from jsonb_array_elements(coalesce(p_diff->'patterns','[]')) loop
    insert into patterns (id, title, description, class, raw_event_ids, first_seen, last_seen, pursuit_id)
    values (p->>'id', p->>'title', p->>'description', p->>'class', p->'raw_event_ids', ev.occurred_at, ev.occurred_at,
            nullif(p->>'pursuit_id', ''))
    on conflict (id) do update set description = excluded.description, raw_event_ids = excluded.raw_event_ids,
                                   last_seen = greatest(patterns.last_seen, excluded.last_seen), updated_at = now();
  end loop;

  update raw_events set status = 'compiled', compiled_at = now(), error = null where id = p_raw_event_id;
  return jsonb_build_object('result','applied','entities',n_ent,'facts',n_facts,'commitments',n_comm,
    'commitment_updates',n_upd,'pursuits',n_purs,'contacts',n_cont);
end $function$
;

CREATE OR REPLACE FUNCTION public.claim_raw_events(n integer DEFAULT 3)
 RETURNS SETOF raw_events
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  update raw_events set status = 'processing', attempts = attempts + 1, claimed_at = now()
  where id in (select id from raw_events
               where status = 'pending' or (status = 'failed' and attempts < 3)
                  or (status = 'processing' and coalesce(claimed_at, received_at) < now() - interval '2 hours' and attempts < 4)
               order by occurred_at limit n for update skip locked)
  returning *
$function$
;

CREATE OR REPLACE FUNCTION public.refresh_dependents(p_key text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare d record; f record;
begin
  for d in
    select c.id, r.occurred_at from dependencies dp
    join commitments c on c.id = dp.commitment_id
    join raw_events r on r.id = c.raw_event_id
    where dp.fact_key = p_key and c.status = 'open'
  loop
    select id, status, value into f from facts
      where subject || '|' || predicate = p_key and valid_from <= d.occurred_at and status <> 'retracted'
      order by valid_from desc, id desc limit 1;
    update dependencies set fact_id = f.id where commitment_id = d.id and fact_key = p_key;
    if f.id is not null and f.status = 'superseded' then
      perform set_config('brain.reason',
        format('rests on %s = "%s", which has since changed', p_key, f.value), true);
      update commitments set status = 'needs_review', updated_at = now() where id = d.id;
    end if;
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION public.is_single_valued(p text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select split_part(p, ':', 1) in ('works_at','office','role','title','target_office','case_prep_cadence',
                                   'location','status','relationship','stage','deadline')
$function$
;

CREATE OR REPLACE FUNCTION public.rechain(p_subject text, p_predicate text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r record; prev_id bigint; prev_from timestamptz; last_id bigint;
begin
  select id into last_id from facts where subject = p_subject and predicate = p_predicate and status <> 'retracted'
    order by valid_from desc, id desc limit 1;
  prev_id := null;
  for r in select id, valid_from, status from facts
           where subject = p_subject and predicate = p_predicate and status <> 'retracted'
           order by valid_from, id loop
    update facts set supersedes = prev_id where id = r.id and supersedes is distinct from prev_id;
    if r.id <> last_id and r.status = 'current' then
      update facts set status = 'superseded' where id = r.id;
    elsif r.id = last_id and r.status <> 'current' then
      update facts set status = 'current' where id = r.id;
    end if;
    if prev_id is not null then
      update facts set valid_to = r.valid_from where id = prev_id and valid_to is distinct from r.valid_from;
    end if;
    prev_id := r.id;
  end loop;
  update facts set valid_to = null where id = last_id and valid_to is not null;
end $function$
;

CREATE OR REPLACE FUNCTION public.briefing_candidates()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare out jsonb := '[]'; ev calendar_events; ids text[]; hay text;
begin
  for ev in select * from calendar_events where starts_at between now() and now() + interval '36 hours' order by starts_at loop
    if exists (select 1 from proposals where dedupe_key = 'prep:' || ev.uid || ':' || ev.starts_at) then continue; end if;
    hay := lower(coalesce(ev.title,'') || ' ' || ev.attendees::text || ' ' || coalesce(ev.description,''));
    select array_agg(e.id) into ids from entities e
    where e.type in ('person','org') and exists (
      select 1 from (select e.name as n union all select jsonb_array_elements_text(e.aliases)) names
      where length(n) > 3 and hay ~ ('\m' || regexp_replace(lower(n), '([.*+?^${}()|\[\]\\])', '\\\1', 'g') || '\M'));
    if ids is null or not exists (select 1 from entities where id = any(ids) and type = 'person') then continue; end if;
    out := out || jsonb_build_array(jsonb_build_object(
      'calendar_uid', ev.uid, 'starts_at', ev.starts_at, 'title', ev.title, 'attendees', ev.attendees,
      'people', (select jsonb_agg(to_jsonb(e) - 'created_at' - 'updated_at') from entities e where id = any(ids)),
      'facts', (select coalesce(jsonb_agg(jsonb_build_object('subject',subject,'predicate',predicate,'value',value,
                  'date',source_at,'source',source_title)), '[]') from current_facts where subject = any(ids)),
      'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('owner',owner,'beneficiary',beneficiary,
                  'action',action,'due_at',due_at,'since',source_at)), '[]')
                  from open_loops where owner = any(ids) or beneficiary = any(ids)),
      'past_interactions', (select coalesce(jsonb_agg(distinct jsonb_build_object('title',r.title,'date',r.occurred_at)), '[]')
                  from edges x join raw_events r on r.id = x.raw_event_id where x.src = any(ids) or x.dst = any(ids)),
      'my_priorities', (select coalesce(jsonb_agg(jsonb_build_object('predicate',predicate,'value',value)), '[]')
                  from current_facts where subject = 'me'
                  and (predicate like 'target_office%' or predicate = 'goal' or predicate like 'feedback:improve%'))));
    exit when jsonb_array_length(out) >= 3;
  end loop;
  return out;
end $function$
;

CREATE OR REPLACE FUNCTION public.check_secret(p_name text, p_value text)
 RETURNS boolean
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(p_value <> '' and p_value = (select decrypted_secret from vault.decrypted_secrets where name = p_name), false)
$function$
;

CREATE OR REPLACE FUNCTION public.brain_call(fn text)
 RETURNS bigint
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'brain_project_url') || '/functions/v1/' || fn,
    headers := jsonb_build_object('content-type', 'application/json',
      'authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'brain_cron_secret')),
    body := '{}'::jsonb,
    timeout_milliseconds := 150000)
$function$
;

CREATE OR REPLACE FUNCTION public.get_secret(p_name text)
 RETURNS text
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select decrypted_secret from vault.decrypted_secrets where name = p_name
$function$
;

CREATE OR REPLACE FUNCTION public.set_secret(p_name text, p_value text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare sid uuid;
begin
  select id into sid from vault.secrets where name = p_name;
  if sid is null then perform vault.create_secret(p_value, p_name);
  else perform vault.update_secret(sid, p_value); end if;
end $function$
;

CREATE OR REPLACE FUNCTION public.new_ms_oauth_state()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s text := encode(extensions.gen_random_bytes(18), 'hex');
begin
  insert into kv (key, value) values ('ms_oauth_state', jsonb_build_object('state', s, 'used', false, 'at', now()))
  on conflict (key) do update set value = excluded.value, updated_at = now();
  return s;
end $function$
;

CREATE OR REPLACE FUNCTION public.new_g_oauth_state()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s text := encode(extensions.gen_random_bytes(18), 'hex');
begin
  insert into kv (key, value) values ('g_oauth_state', jsonb_build_object('state', s, 'used', false, 'at', now()))
  on conflict (key) do update set value = excluded.value, updated_at = now();
  return s;
end $function$
;

CREATE OR REPLACE FUNCTION public.calendar_skip_excluded()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from kv, jsonb_array_elements_text(kv.value) pat
             where kv.key = 'calendar_exclude' and new.title ~* pat) then
    return null;   -- silently skip events you've asked the brain to ignore
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.ingest_raw(p_provider text, p_external_id text, p_occurred_at timestamp with time zone, p_title text, p_content text, p_url text DEFAULT NULL::text, p_kind text DEFAULT 'meeting'::text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare h text; prior raw_events; scope text; new_id bigint;
begin
  h := md5(coalesce(p_title,'') || E'\n' || coalesce(p_content,''));
  select * into prior from raw_events where provider = p_provider and external_id = p_external_id
    order by id desc limit 1;
  if found and prior.payload ? 'forgotten' then
    return jsonb_build_object('result','forgotten','id',prior.id);
  end if;
  if found and prior.content_hash = h then
    return jsonb_build_object('result','duplicate','id',prior.id);
  end if;
  if found and p_payload ? 'source_updated_at' and prior.payload ? 'source_updated_at'
     and (p_payload->>'source_updated_at')::timestamptz <= (prior.payload->>'source_updated_at')::timestamptz then
    return jsonb_build_object('result','unchanged','id',prior.id);
  end if;
  scope := case when p_title ~* '\[(private|off.?record|no.?brain)\]' then 'exclude'
                when p_title ~* '\m(nda|confidential)\M' then 'restricted' else 'full' end;
  insert into raw_events (provider, external_id, content_hash, kind, occurred_at, title, content, consent_scope,
                          status, revision_of, payload)
  values (p_provider, p_external_id, h, p_kind, p_occurred_at, p_title, p_content, scope,
          case when scope = 'exclude' then 'skipped' else 'pending' end, prior.id,
          p_payload || jsonb_build_object('url', p_url))
  returning id into new_id;
  return jsonb_build_object('result', case when prior.id is null then 'stored' else 'revision' end,
                            'id', new_id, 'consent_scope', scope);
end $function$
;

CREATE OR REPLACE FUNCTION public.review_queue()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.priority, x.created_at desc), '[]'::jsonb) from (
    select p.id, p.agent, p.kind, p.title, p.body, p.payload, p.priority, p.status, p.created_at,
           p.decided_at, p.feedback, p.result, c.due_at, c.owner, c.status as commitment_status
    from proposals p
    left join commitments c on c.id = nullif(p.related->>'commitment_id', '')::bigint
    where p.status in ('pending', 'queued', 'failed', 'approved')
       or p.decided_at > now() - interval '3 days'
  ) x
$function$
;

CREATE OR REPLACE FUNCTION public.decide_proposal(p_id bigint, p_action text, p_rating text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_edits jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  p proposals; cid bigint; note text := nullif(trim(p_note), ''); pay jsonb; d date;
begin
  select * into p from proposals where id = p_id for update;
  if not found then raise exception 'Suggestion % not found', p_id; end if;
  if p_rating is not null and p_rating not in ('useful', 'not_useful') then
    raise exception 'Rating must be useful or not_useful'; end if;

  if p_rating is not null or note is not null then
    update proposals set feedback = coalesce(feedback, '{}'::jsonb)
      || jsonb_strip_nulls(jsonb_build_object('rating', p_rating, 'note', note, 'at', now()))
    where id = p_id;
  end if;
  if p_action = 'feedback' then return jsonb_build_object('ok', true, 'status', p.status); end if;

  if not (p.status in ('pending', 'failed') or (p.status = 'approved' and p_action in ('done', 'dismiss'))) then
    raise exception 'Already handled: %', p.status; end if;
  cid := nullif(p.related->>'commitment_id', '')::bigint;

  if p_action = 'dismiss' then
    update proposals set status = 'dismissed', decided_at = now() where id = p_id;
    return jsonb_build_object('ok', true, 'status', 'dismissed');

  elsif p_action = 'done' then
    if cid is not null then perform decide_commitment(cid, 'done', coalesce('Marked done in review page: ' || note, 'Marked done in review page')); end if;
    update proposals set status = 'executed', decided_at = now(), result = jsonb_build_object('done', true) where id = p_id;
    return jsonb_build_object('ok', true, 'status', 'executed');

  elsif p_action in ('keep', 'drop') then
    if p.kind <> 'review' then raise exception 'Keep and drop apply to review suggestions only'; end if;
    if cid is not null then
      perform decide_commitment(cid, case p_action when 'keep' then 'open' else 'dropped' end,
        coalesce(note, case p_action when 'keep' then 'You kept it after review' else 'You dropped it after its premise changed' end));
    end if;
    update proposals set status = 'executed', decided_at = now(),
      result = jsonb_build_object('status', case p_action when 'keep' then 'open' else 'dropped' end) where id = p_id;
    return jsonb_build_object('ok', true, 'status', 'executed');

  elsif p_action = 'approve' then
    if p.kind = 'review' then raise exception 'Use keep or drop for review suggestions'; end if;
    if p.kind = 'task' then
      pay := p.payload;
      if p_edits ? 'content' then
        if nullif(trim(p_edits->>'content'), '') is null then raise exception 'Task text cannot be empty'; end if;
        pay := pay || jsonb_build_object('content', trim(p_edits->>'content'));
      end if;
      if p_edits ? 'due_date' then
        if nullif(p_edits->>'due_date', '') is null then pay := pay || '{"due_date": null}'::jsonb;
        else d := (p_edits->>'due_date')::date; pay := pay || jsonb_build_object('due_date', d::text); end if;
      end if;
      update proposals set status = 'queued', payload = pay, decided_at = now() where id = p_id;
      perform brain_call('act');   -- act's queue mode adds it to Google Tasks after this commits
      return jsonb_build_object('ok', true, 'status', 'queued');
    end if;
    update proposals set status = 'approved', decided_at = now() where id = p_id;
    return jsonb_build_object('ok', true, 'status', 'approved', 'url', p.payload->>'url',
      'draft', case when p.kind = 'followup' then split_part(p.body, E'Draft nudge:\n\n', 2) end);
  end if;
  raise exception 'Unknown action %', p_action;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_confirm_hypothesis(p_fact_id bigint, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare f facts; ev bigint; nid bigint;
begin
  select * into f from facts where id = p_fact_id and class = 'inferred' and status = 'current';
  if not found then raise exception 'no open hypothesis with id %', p_fact_id; end if;
  ev := brain_record('confirmation', 'Confirmed: ' || f.value,
          format('' || brain_owner_name() || ' confirmed the hypothesis "%s" (%s). %s', f.value, f.predicate, coalesce(p_note, '')));
  update raw_events set status = 'compiled', compiled_at = now() where id = ev;
  perform set_config('brain.raw_event_id', ev::text, true);
  perform set_config('brain.run_id', 'user-confirmation', true);
  perform set_config('brain.reason', 'confirmed by ' || brain_owner_name() || '' || coalesce(': ' || p_note, ''), true);
  update facts set status = 'superseded', valid_to = now() where id = f.id;
  insert into facts (subject, predicate, value, value_entity, kind, class, confidence, valid_from, raw_event_id,
                     evidence, supersedes, run_id, status)
  values (f.subject, f.predicate, f.value, f.value_entity,
          case when f.kind = 'hypothesis' then 'fact' else f.kind end, 'declared', 1.0, now(), ev,
          'Confirmed by ' || brain_owner_name() || '' || coalesce(': ' || p_note, ''), f.id, 'user-confirmation', 'current')
  returning id into nid;
  return jsonb_build_object('confirmed', f.value, 'new_fact_id', nid);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_daily_brief_core(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare d date := coalesce(p_day, (now() at time zone brain_tz())::date);
begin
  return jsonb_build_object(
    'date', to_char(d, 'FMDay, Mon FMDD'),
    'schedule', brain_schedule(d, 1),
    'tomorrow_first_events', (select coalesce(jsonb_agg(x), '[]') from
        (select jsonb_array_elements(brain_schedule(d + 1, 1)) x limit 3) t),
    'my_deadlines_next_7_days', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'action', action,
        'due', due_at, 'for', beneficiary, 'source', source_title) order by due_at), '[]')
        from open_loops where owner = 'me' and due_at is not null and due_at <= d + 7),
    'my_open_items_without_date', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'action', action,
        'for', beneficiary, 'since', source_at::date)), '[]')
        from (select * from open_loops where owner = 'me' and due_at is null and status = 'open'
              order by source_at desc limit 8) o),
    'owed_to_me', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'who', owner, 'action', action,
        'due', due_at, 'since', source_at::date)), '[]')
        from open_loops where beneficiary = 'me' and owner <> 'me' and status = 'open'),
    'needs_review', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'action', action)), '[]')
        from open_loops where status = 'needs_review'),
    'meeting_briefings', (select coalesce(jsonb_agg(jsonb_build_object('title', title, 'briefing', body)), '[]')
        from proposals where kind = 'briefing' and status = 'pending' and created_at > now() - interval '2 days'),
    'hypotheses_to_check', brain_hypotheses(3),
    'changed_last_24h', (select coalesce(jsonb_agg(summary), '[]') from
        (select summary from recent_changes where at > now() - interval '24 hours'
           and summary not like '%now current%' limit 15) c));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_evidence(p_event_id bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select case when consent_scope = 'exclude' then jsonb_build_object('error', 'excluded source')
         else jsonb_build_object('source_event', id, 'provider', provider, 'kind', kind, 'title', title,
           'date', occurred_at, 'url', payload->>'url', 'content', left(content, 12000)) end
  from raw_events where id = p_event_id
$function$
;

CREATE OR REPLACE FUNCTION public.brain_hypotheses(p_limit integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('fact_id', f.id, 'about', e.name, 'guess', f.value,
           'predicate', f.predicate, 'why', f.evidence, 'confidence', f.confidence, 'source', r.title)), '[]')
  from (select * from facts where class = 'inferred' and status = 'current'
        order by confidence desc, learned_at desc limit p_limit) f
  join entities e on e.id = f.subject join raw_events r on r.id = f.raw_event_id
$function$
;

CREATE OR REPLACE FUNCTION public.brain_open_commitments(p_who text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'owner', owner, 'beneficiary', beneficiary,
           'action', action, 'due', due_at, 'status', status, 'since', source_at::date, 'source', source_title)
         order by due_at nulls last, source_at desc), '[]')
  from open_loops
  where case p_who when 'me' then owner = 'me' when 'others' then owner <> 'me' else true end
$function$
;

CREATE OR REPLACE FUNCTION public.brain_record(p_kind text, p_title text, p_content text, p_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r jsonb;
begin
  if p_kind not in ('checkin', 'correction', 'confirmation') then raise exception 'bad kind %', p_kind; end if;
  r := ingest_raw(p_kind, p_kind || '-' || gen_random_uuid()::text, now(), p_title, p_content, null, p_kind,
                  p_payload || jsonb_build_object('via', 'brain-connector'));
  return (r->>'id')::bigint;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_reject_hypothesis(p_fact_id bigint, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare f facts; ev bigint;
begin
  select * into f from facts where id = p_fact_id and class = 'inferred' and status = 'current';
  if not found then raise exception 'no open hypothesis with id %', p_fact_id; end if;
  ev := brain_record('confirmation', 'Rejected: ' || f.value,
          format('' || brain_owner_name() || ' rejected the hypothesis "%s" (%s). %s', f.value, f.predicate, coalesce(p_note, '')));
  update raw_events set status = 'compiled', compiled_at = now() where id = ev;
  perform set_config('brain.raw_event_id', ev::text, true);
  perform set_config('brain.run_id', 'user-confirmation', true);
  perform set_config('brain.reason', 'rejected by ' || brain_owner_name() || '' || coalesce(': ' || p_note, ''), true);
  update facts set status = 'retracted', valid_to = now() where id = f.id;
  return jsonb_build_object('rejected', f.value);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_person(p_name text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare e entities; n int; others jsonb;
begin
  with m as (
    select *, case when id = lower(p_name) then 0
                   when name ilike p_name then 1
                   when exists (select 1 from jsonb_array_elements_text(aliases) a where a ilike p_name) then 2
                   when name ilike p_name || ' %' then 3
                   else 4 end as rank
    from entities
    where id = lower(p_name) or name ilike '%' || p_name || '%'
       or exists (select 1 from jsonb_array_elements_text(aliases) a where a ilike '%' || p_name || '%'))
  select count(*), jsonb_agg(jsonb_build_object('id', id, 'name', name) order by rank, length(name)) into n, others from m;
  select * into e from entities x where x.id = (
    select id from (
      select id, case when id = lower(p_name) then 0 when name ilike p_name then 1
                      when exists (select 1 from jsonb_array_elements_text(aliases) a where a ilike p_name) then 2
                      when name ilike p_name || ' %' then 3 else 4 end rank, length(name) l
      from entities
      where id = lower(p_name) or name ilike '%' || p_name || '%'
         or exists (select 1 from jsonb_array_elements_text(aliases) a where a ilike '%' || p_name || '%')) z
    order by rank, l limit 1);
  if not found then return jsonb_build_object('found', false); end if;
  return jsonb_build_object('found', true,
    'also_matching', case when n > 1 then (select jsonb_agg(o) from jsonb_array_elements(others) o where o->>'id' <> e.id) end,
    'entity', to_jsonb(e) - 'created_at',
    'facts', (select coalesce(jsonb_agg(jsonb_build_object('fact_id', id, 'predicate', predicate, 'value', value,
        'class', class, 'since', valid_from::date, 'source', source_title) order by valid_from desc), '[]')
        from current_facts where subject = e.id),
    'history', (select coalesce(jsonb_agg(jsonb_build_object('predicate', predicate, 'old_value', value,
        'until', valid_to::date) order by valid_to desc), '[]')
        from facts where subject = e.id and status = 'superseded'),
    'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'owner', owner,
        'beneficiary', beneficiary, 'action', action, 'due', due_at, 'status', status)), '[]')
        from open_loops where owner = e.id or beneficiary = e.id),
    'connections', (select coalesce(jsonb_agg(distinct jsonb_build_object('rel', rel,
        'with', case when src = e.id then dst else src end)), '[]')
        from edges where src = e.id or dst = e.id),
    'interactions', (select coalesce(jsonb_agg(jsonb_build_object('source_event', id, 'title', title,
        'date', occurred_at::date, 'kind', kind) order by occurred_at desc), '[]')
        from raw_events where id in (select raw_event_id from edges where src = e.id or dst = e.id
                                     union select raw_event_id from facts where subject = e.id
                                     union select raw_event_id from commitments where owner = e.id or beneficiary = e.id)));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_schedule(p_start date, p_days integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'day', to_char(starts_at at time zone brain_tz(), 'Dy Mon DD'),
           'start', to_char(starts_at at time zone brain_tz(), 'FMHH12:MI am'),
           'end', to_char(ends_at at time zone brain_tz(), 'FMHH12:MI am'),
           'title', title, 'location', location,
           'clashes_with', (select jsonb_agg(o.title) from calendar_events o
                            where o.uid <> c.uid and o.starts_at < coalesce(c.ends_at, c.starts_at + interval '30 min')
                              and coalesce(o.ends_at, o.starts_at + interval '30 min') > c.starts_at))
         order by starts_at), '[]')
  from calendar_events c
  where starts_at >= ((p_start::timestamp) at time zone brain_tz())
    and starts_at <  (((p_start + greatest(p_days, 1))::timestamp) at time zone brain_tz())
$function$
;

CREATE OR REPLACE FUNCTION public.brain_search(p_query text, p_limit integer DEFAULT 12)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare q text := '%' || replace(replace(trim(p_query), '%', ''), '_', '') || '%';
begin
  if length(trim(p_query)) < 2 then raise exception 'query too short'; end if;
  return jsonb_build_object(
    'people_and_orgs', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'type', type, 'name', name,
        'summary', summary)), '[]') from (select * from entities
        where name ilike q or aliases::text ilike q or summary ilike q limit p_limit) e),
    'facts', (select coalesce(jsonb_agg(jsonb_build_object('fact_id', id, 'subject', subject, 'predicate', predicate,
        'value', value, 'class', class, 'since', valid_from::date, 'source', source_title, 'source_event', raw_event_id)), '[]')
        from (select * from current_facts where value ilike q or evidence ilike q or predicate ilike q or subject ilike q
              order by valid_from desc limit p_limit) f),
    'commitments', (select coalesce(jsonb_agg(jsonb_build_object('commitment_id', id, 'owner', owner,
        'beneficiary', beneficiary, 'action', action, 'due', due_at, 'status', status)), '[]')
        from (select * from commitments where action ilike q or evidence ilike q or owner ilike q
              order by created_at desc limit p_limit) c),
    'stories', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'summary', summary)), '[]')
        from (select * from stories where title ilike q or summary ilike q limit 5) s),
    'sources', (select coalesce(jsonb_agg(jsonb_build_object('source_event', id, 'title', title, 'date', occurred_at::date,
        'kind', kind)), '[]')
        from (select * from raw_events where consent_scope <> 'exclude' and (title ilike q or content ilike q)
              order by occurred_at desc limit 8) r));
end $function$
;

CREATE OR REPLACE FUNCTION public.ny_day(p_day date)
 RETURNS tstzrange
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select tstzrange((p_day::timestamp) at time zone brain_tz(),
                   ((p_day + 1)::timestamp) at time zone brain_tz())
$function$
;

CREATE OR REPLACE FUNCTION public.is_class_time(p_at timestamp with time zone)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select c.title from calendar_events c, kv, jsonb_array_elements_text(kv.value) pat
  where kv.key = 'bee_skip_calendar' and c.title ~ pat
    and p_at between c.starts_at - interval '15 min' and coalesce(c.ends_at, c.starts_at + interval '90 min')
  limit 1
$function$
;

CREATE OR REPLACE FUNCTION public.brain_forget_event(p_id bigint, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare nf int; nc int; ne int; k text;
begin
  perform set_config('brain.raw_event_id', p_id::text, true);
  perform set_config('brain.run_id', 'forget', true);
  perform set_config('brain.reason', p_reason, true);
  update facts set status = 'retracted', valid_to = now() where raw_event_id = p_id and status <> 'retracted';
  get diagnostics nf = row_count;
  for k in select distinct subject || '|' || predicate from facts where raw_event_id = p_id loop
    perform rechain(split_part(k, '|', 1), split_part(k, '|', 2));
  end loop;
  update commitments set status = 'dropped', updated_at = now() where raw_event_id = p_id and status <> 'dropped';
  get diagnostics nc = row_count;
  delete from edges where raw_event_id = p_id; get diagnostics ne = row_count;
  delete from story_events where raw_event_id = p_id;
  update raw_events set content = null, consent_scope = 'exclude', status = 'skipped',
    payload = payload || jsonb_build_object('forgotten', p_reason, 'forgotten_at', now())
  where id = p_id;
  return jsonb_build_object('facts_retracted', nf, 'commitments_dropped', nc, 'edges_removed', ne);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_desk(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
with
d as (select coalesce(p_day, (now() at time zone brain_tz())::date) as day),
w as (select day, day - (extract(isodow from day)::int - 1) as wk from d),
self_ppl as (
  select e.id, e.name,
    (select x.dst from edges x where x.src = e.id and x.rel = 'works_at' limit 1) as org,
    (select x.dst from edges x where x.src = e.id and x.rel in ('teammate_on','member_of') limit 1) as grp,
    (select count(*) from edges x where (x.src = 'me' and x.dst = e.id) or (x.dst = 'me' and x.src = e.id)) as direct,
    (select count(distinct x.raw_event_id) from edges x where x.src = e.id or x.dst = e.id) as mentions,
    (select max(r.occurred_at) from edges x join raw_events r on r.id = x.raw_event_id where x.src = e.id or x.dst = e.id) as last_at
  from entities e where e.type = 'person'
)
select jsonb_build_object(
  'day', (select day from d),
  'week_start', (select wk from w),
  'generated_at', now(),
  'goals', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'predicate', predicate, 'value', value, 'kind', kind) order by predicate, id), '[]')
            from current_facts where subject = 'me' and (predicate in ('center_goal','core_value','sub_goal') or predicate like 'goal_plan:%')),
  'events', (select coalesce(jsonb_agg(jsonb_build_object('title', title, 'start', starts_at, 'end', ends_at, 'location', location) order by starts_at), '[]')
             from calendar_events, w where starts_at >= (w.wk::timestamp at time zone brain_tz())
               and starts_at < ((w.wk + 14)::timestamp at time zone brain_tz())),
  'commitments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'owner', c.owner, 'for', c.beneficiary,
                    'for_name', (select name from entities where id = c.beneficiary), 'owner_name', (select name from entities where id = c.owner),
                    'action', c.action, 'due', c.due_at, 'status', c.status, 'created', c.created_at, 'updated', c.updated_at) order by c.id), '[]') from commitments c where c.status in ('open','needs_review') or c.updated_at > now() - interval '45 days'),
  'people', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'org', p.org,
                 'org_name', (select name from entities where id = p.org), 'parent', coalesce((select x.dst from edges x where x.src = p.org and x.rel = 'office_of' limit 1), p.org), 'parent_name', (select name from entities where id = coalesce((select x.dst from edges x where x.src = p.org and x.rel = 'office_of' limit 1), p.org)), 'group', p.grp, 'group_name', (select name from entities where id = p.grp),
                 'direct', p.direct, 'mentions', p.mentions, 'last', p.last_at)), '[]') from self_ppl p where p.mentions > 0),
  'stories', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'title', s.title, 'status', s.status, 'summary', left(s.summary, 220),
                 'importance', s.importance, 'updated', s.updated_at,
                 'events', (select count(*) from story_events se where se.story_id = s.id),
                 'notes', (select coalesce(jsonb_agg(jsonb_build_object('note', q.note, 'at', q.occurred_at, 'title', q.title)), '[]') from
                    (select se.note, r.occurred_at, r.title from story_events se join raw_events r on r.id = se.raw_event_id
                     where se.story_id = s.id order by r.occurred_at desc limit 2) q)) order by s.importance desc), '[]') from stories s where s.status = 'active'),
  'skills', (select coalesce(jsonb_agg(jsonb_build_object('predicate', predicate, 'value', value, 'at', coalesce(source_at, learned_at)) order by coalesce(source_at, learned_at)), '[]')
             from current_facts where subject = 'me' and predicate like 'feedback:%'),
  'needs_yes', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'body', left(body, 300), 'created', created_at) order by priority desc, created_at desc), '[]')
                from proposals where status = 'pending' and kind = 'followup'),
  'brief', (select jsonb_build_object('meeting_briefings', b->'meeting_briefings', 'changed_last_24h', b->'changed_last_24h') from (select brain_daily_brief((select day from d))::jsonb b) bb),
  'hypotheses', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'about', subject, 'guess', value, 'confidence', confidence, 'source', source_title)), '[]')
                 from current_facts where kind = 'hypothesis' and status is distinct from 'retracted'),
  'patterns', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'description', left(description, 240), 'class', class)), '[]') from patterns),
  'corrections', (select coalesce(jsonb_agg(jsonb_build_object('title', title, 'at', occurred_at) order by occurred_at desc), '[]')
                  from (select title, occurred_at from raw_events where provider = 'correction' order by occurred_at desc limit 6) q),
  'stale', (select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'subject', coalesce(e.name, f.subject), 'predicate', f.predicate, 'value', left(f.value, 120),
               'age_days', (now()::date - coalesce(f.source_at, f.learned_at)::date))), '[]')
            from (select * from current_facts where kind in ('fact','plan','preference') and predicate in ('role','works_at','priority','plan','interest','relationship','offers_help')
                  and coalesce(source_at, learned_at) < now() - interval '21 days' order by coalesce(source_at, learned_at) limit 6) f
            left join entities e on e.id = f.subject),
  'counts', jsonb_build_object('people', (select count(*) from entities where type = 'person'), 'facts', (select count(*) from current_facts),
               'links', (select count(*) from edges), 'patterns', (select count(*) from patterns),
               'sources', (select count(*) from raw_events), 'hypotheses', (select count(*) from current_facts where kind = 'hypothesis')),
  'health', jsonb_build_object('last_compile', (select max(finished_at) from runs where status is distinct from 'error'),
               'last_source', (select max(received_at) from raw_events),
               'waiting', (select count(*) from raw_events where compiled_at is null and coalesce(status, '') not in ('skipped','error')))
);
$function$
;

CREATE OR REPLACE FUNCTION public.brain_desk_health()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('last_compiled', (select max(compiled_at) from raw_events), 'last_source', (select max(received_at) from raw_events),
    'waiting', (select count(*) from raw_events where compiled_at is null and coalesce(status,'') not in ('skipped','error')));
$function$
;

CREATE OR REPLACE FUNCTION public.brain_add_contact(p_entity text, p_kind text, p_value text, p_raw_event_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  insert into contacts (entity_id, kind, value, raw_event_id) values (p_entity, p_kind, trim(p_value), p_raw_event_id)
  on conflict (entity_id, kind, value) do nothing
  returning jsonb_build_object('id', id)
$function$
;

CREATE OR REPLACE FUNCTION public.brain_add_task(p_title text, p_due date DEFAULT NULL::date, p_pursuit_id text DEFAULT NULL::text, p_goal_id text DEFAULT NULL::text, p_notes text DEFAULT NULL::text, p_source text DEFAULT 'voice'::text, p_gtask_id text DEFAULT NULL::text, p_estimate_min integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ev bigint; cid bigint; t text := nullif(trim(p_title), ''); dup bigint;
begin
  if t is null then raise exception 'Task title cannot be empty'; end if;
  if p_source not in ('checkin', 'voice', 'desk', 'google', 'backfill') then raise exception 'bad source %', p_source; end if;
  if p_gtask_id is not null then
    select id into cid from commitments where gtask_id = p_gtask_id;
    if found then return jsonb_build_object('id', cid, 'result', 'exists'); end if;
  else
    dup := brain_dup_commitment('me', t, p_due);
    if dup is not null then
      return jsonb_build_object('id', dup, 'result', 'exists', 'note', 'already on the list as: ' || (select action from commitments where id = dup));
    end if;
  end if;
  ev := (ingest_raw(p_source, coalesce('gtask-' || p_gtask_id, p_source || '-task-' || gen_random_uuid()::text), now(),
                    'Task: ' || t, coalesce(p_notes, t), null, 'task', jsonb_build_object('via', 'brain_add_task'))->>'id')::bigint;
  update raw_events set status = 'compiled', compiled_at = now() where id = ev and status = 'pending';
  perform set_config('brain.raw_event_id', ev::text, true);
  perform set_config('brain.run_id', 'task-' || p_source, true);
  perform set_config('brain.reason', 'task added by ' || brain_owner_name() || ' (' || p_source || ')', true);
  insert into commitments (owner, beneficiary, action, due_at, status, raw_event_id, evidence, run_id,
                           pursuit_id, goal_id, source, gtask_id, gtask_state, estimate_min)
  values ('me', null, t, p_due, 'open', ev, coalesce(p_notes, 'Added by ' || brain_owner_name() || ' via ' || p_source), 'task-' || p_source,
          p_pursuit_id, p_goal_id, p_source, p_gtask_id,
          case when p_gtask_id is null then 'to_create' else 'synced' end, p_estimate_min)
  returning id into cid;
  if coalesce(p_notes, '') like 'Inbox capture%' then
    update commitments set clarified_at = null where id = cid;
  end if;
  return jsonb_build_object('id', cid, 'result', 'created');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_delete_block(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare b time_blocks;
begin
  select * into b from time_blocks where id = p_id;
  if not found then raise exception 'Block % not found', p_id; end if;
  if b.gcal_event_id is not null then
    update time_blocks set gcal_state = 'to_delete', updated_at = now() where id = p_id;
    return jsonb_build_object('id', p_id, 'result', 'removing from calendar');
  end if;
  delete from time_blocks where id = p_id;
  return jsonb_build_object('id', p_id, 'result', 'deleted');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_dismiss_proposal(p_id bigint, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update proposals set status = 'dismissed', decided_at = now(),
    feedback = case when nullif(trim(p_note), '') is null then feedback
               else coalesce(feedback, '{}'::jsonb) || jsonb_build_object('note', trim(p_note), 'at', now()) end
  where id = p_id and status in ('pending', 'failed', 'approved');
  if not found then raise exception 'No open suggestion with id %', p_id; end if;
  return jsonb_build_object('id', p_id, 'status', 'dismissed');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_move_block(p_id bigint, p_starts timestamp with time zone, p_ends timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update time_blocks set starts_at = p_starts, ends_at = p_ends, updated_at = now(),
    gcal_state = case when gcal_event_id is not null then 'to_update' else gcal_state end
  where id = p_id;
  if not found then raise exception 'Block % not found', p_id; end if;
  return jsonb_build_object('id', p_id, 'starts_at', p_starts, 'ends_at', p_ends);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_complete(p_id bigint, p_status text DEFAULT 'done'::text, p_source text DEFAULT 'desk'::text, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c commitments;
begin
  select * into c from commitments where id = p_id;
  if not found then raise exception 'Commitment % not found', p_id; end if;
  if p_status not in ('done', 'dropped', 'open', 'someday') then raise exception 'Status must be done, dropped, open or someday'; end if;
  if c.status = p_status then return jsonb_build_object('id', p_id, 'status', p_status, 'result', 'unchanged'); end if;
  perform set_config('brain.via', p_source, true);
  perform decide_commitment(p_id, p_status,
    coalesce(p_note, format('' || brain_owner_name() || ' marked it %s (%s)', p_status, p_source)));
  return jsonb_build_object('id', p_id, 'status', p_status, 'result', 'changed');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_plan_block(p_starts timestamp with time zone, p_ends timestamp with time zone, p_commitment_id bigint DEFAULT NULL::bigint, p_pursuit_id text DEFAULT NULL::text, p_goal_id text DEFAULT NULL::text, p_title text DEFAULT NULL::text, p_kind text DEFAULT 'planned'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare bid bigint; c commitments;
begin
  if p_commitment_id is not null then select * into c from commitments where id = p_commitment_id; end if;
  insert into time_blocks (commitment_id, pursuit_id, goal_id, title, starts_at, ends_at, kind, gcal_state)
  values (p_commitment_id, coalesce(p_pursuit_id, c.pursuit_id), coalesce(p_goal_id, c.goal_id),
          coalesce(nullif(trim(p_title), ''), c.action), p_starts, p_ends, p_kind,
          case when p_kind = 'planned' then 'to_create' end)
  returning id into bid;
  return jsonb_build_object('id', bid);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_run_finish(p_run_id text, p_status text DEFAULT 'ok'::text, p_note text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  update runs set finished_at = now(), status = p_status, error = p_note where id = p_run_id returning id
$function$
;

CREATE OR REPLACE FUNCTION public.brain_run_start(p_run_id text, p_agent text DEFAULT 'compiler'::text, p_prompt_version text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  insert into runs (id, agent, prompt_version, started_at, status) values (p_run_id, p_agent, p_prompt_version, now(), 'running')
  on conflict (id) do update set started_at = now(), status = 'running'
  returning id
$function$
;

CREATE OR REPLACE FUNCTION public.desk_commitment_json(c commitments)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('id', c.id, 'action', c.action, 'status', c.status, 'due', c.due_at,
    'overdue', c.due_at is not null and c.due_at < (now() at time zone brain_tz())::date
               and c.status in ('open', 'needs_review', 'unknown') and not coalesce(c.is_event, false),
    'to_confirm', coalesce(c.is_event, false) and c.due_at is not null
               and c.due_at < (now() at time zone brain_tz())::date and c.status in ('open', 'needs_review', 'unknown'),
    'owner', c.owner, 'owner_name', (select name from entities where id = c.owner),
    'for', c.beneficiary, 'for_name', (select name from entities where id = c.beneficiary),
    'pursuit_id', c.pursuit_id, 'pursuit', (select title from pursuits where id = c.pursuit_id),
    'goal_id', coalesce(c.goal_id, (select goal_id from pursuits where id = c.pursuit_id)),
    'estimate_min', c.estimate_min, 'estimate_source', c.estimate_source, 'is_event', c.is_event,
    'source', c.source, 'in_google', c.gtask_id is not null,
    'completed_at', c.completed_at, 'created', c.created_at)
$function$
;

CREATE OR REPLACE FUNCTION public.brain_set_priorities(p_day date, p_ids bigint[], p_set_by text DEFAULT 'checkin'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare i int;
begin
  if coalesce(array_length(p_ids, 1), 0) > 3 then raise exception 'At most 3 priorities'; end if;
  delete from day_priorities where day = p_day;
  for i in 1 .. coalesce(array_length(p_ids, 1), 0) loop
    insert into day_priorities (day, rank, commitment_id, set_by) values (p_day, i, p_ids[i], p_set_by);
  end loop;
  return jsonb_build_object('day', p_day, 'priorities', to_jsonb(p_ids));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_backfill_completed_at()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n int;
begin
  update commitments set completed_at = coalesce(updated_at, created_at)
  where status in ('done', 'dropped') and completed_at is null;
  get diagnostics n = row_count;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_clear_suggestions(p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ne int; nd int;
begin
  update proposals p set status = 'expired', decided_at = now(),
    result = coalesce(p.result, '{}'::jsonb) || jsonb_build_object('expired', 'commitment ' || c.status)
  from commitments c
  where p.status = 'pending' and c.id::text = p.related->>'commitment_id' and c.status in ('done', 'dropped');
  get diagnostics ne = row_count;
  update proposals set status = 'dismissed', decided_at = now(),
    feedback = coalesce(feedback, '{}'::jsonb) || jsonb_build_object('note', p_note, 'at', now())
  where status = 'pending';
  get diagnostics nd = row_count;
  return jsonb_build_object('expired', ne, 'dismissed', nd);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_set_commitment(p_id bigint, p_fields jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare k text;
begin
  for k in select jsonb_object_keys(p_fields) loop
    if k not in ('pursuit_id', 'goal_id', 'due_at', 'estimate_min', 'action', 'context', 'clarified') then raise exception 'Field % cannot be set', k; end if;
  end loop;
  perform set_config('brain.reason', 'edited by ' || brain_owner_name() || '', true);
  perform set_config('brain.run_id', 'user-edit', true);
  update commitments set
    pursuit_id   = case when p_fields ? 'pursuit_id' then nullif(p_fields->>'pursuit_id', '') else pursuit_id end,
    goal_id      = case when p_fields ? 'goal_id' then nullif(p_fields->>'goal_id', '') else goal_id end,
    due_at       = case when p_fields ? 'due_at' then nullif(p_fields->>'due_at', '')::date else due_at end,
    estimate_min = case when p_fields ? 'estimate_min' then nullif(p_fields->>'estimate_min', '')::int else estimate_min end,
    action       = case when p_fields ? 'action' then coalesce(nullif(trim(p_fields->>'action'), ''), action) else action end,
    context      = case when p_fields ? 'context' then nullif(p_fields->>'context', '') else context end,
    clarified_at = coalesce(clarified_at, now()),
    gtask_state  = case when gtask_id is not null and (p_fields ? 'action' or p_fields ? 'due_at') then 'to_update' else gtask_state end,
    updated_at   = now()
  where id = p_id;
  if not found then raise exception 'Commitment % not found', p_id; end if;
  return jsonb_build_object('id', p_id, 'updated', p_fields);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_gtask_pushed(p_id bigint, p_gtask_id text, p_list_id text, p_error text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update commitments set gtask_id = coalesce(p_gtask_id, gtask_id), gtask_list = coalesce(p_list_id, gtask_list),
    gtask_state = case when p_error is null then 'synced' else 'error' end
  where id = p_id;
  return jsonb_build_object('id', p_id, 'ok', p_error is null);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_upsert_pursuit(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pid text := nullif(trim(p->>'id'), '');
begin
  if pid is null then raise exception 'Pursuit id required'; end if;
  insert into pursuits (id, parent_id, kind, title, goal_id, stage, deadline, status, summary, summary_at, story_id, org_entity)
  values (pid, nullif(p->>'parent_id', ''), coalesce(p->>'kind', 'project'), coalesce(p->>'title', pid), nullif(p->>'goal_id', ''),
          nullif(p->>'stage', ''), nullif(p->>'deadline', '')::date, coalesce(p->>'status', 'active'),
          nullif(p->>'summary', ''), case when p ? 'summary' then now() end, nullif(p->>'story_id', ''), nullif(p->>'org_entity', ''))
  on conflict (id) do update set
    parent_id  = case when p ? 'parent_id' then nullif(p->>'parent_id', '') else pursuits.parent_id end,
    kind       = coalesce(p->>'kind', pursuits.kind),
    title      = coalesce(p->>'title', pursuits.title),
    goal_id    = case when p ? 'goal_id' then nullif(p->>'goal_id', '') else pursuits.goal_id end,
    stage      = case when p ? 'stage' then nullif(p->>'stage', '') else pursuits.stage end,
    deadline   = case when p ? 'deadline' then nullif(p->>'deadline', '')::date else pursuits.deadline end,
    status     = coalesce(p->>'status', pursuits.status),
    summary    = coalesce(nullif(p->>'summary', ''), pursuits.summary),
    summary_at = case when p ? 'summary' then now() else pursuits.summary_at end,
    story_id   = case when p ? 'story_id' then nullif(p->>'story_id', '') else pursuits.story_id end,
    org_entity = case when p ? 'org_entity' then nullif(p->>'org_entity', '') else pursuits.org_entity end,
    updated_at = now();
  return jsonb_build_object('id', pid);
end $function$
;

CREATE OR REPLACE FUNCTION public.commitment_lifecycle_after()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.status in ('done', 'dropped') and old.status not in ('done', 'dropped') then
    update proposals set status = 'expired', decided_at = now(),
      result = coalesce(result, '{}'::jsonb) || jsonb_build_object('expired', 'commitment ' || new.status)
    where status = 'pending' and related->>'commitment_id' = new.id::text;
  end if;
  if new.pursuit_id is not null and (new.status is distinct from old.status or new.pursuit_id is distinct from old.pursuit_id) then
    update pursuits set updated_at = now() where id = new.pursuit_id;
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.commitment_lifecycle_before()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.status in ('done', 'dropped') and old.status not in ('done', 'dropped') then
    new.completed_at := coalesce(new.completed_at, now());
    if new.gtask_id is not null and coalesce(current_setting('brain.via', true), '') <> 'google' and old.status <> 'someday' then
      new.gtask_state := 'to_complete';
    end if;
  elsif new.status = 'someday' and old.status <> 'someday' then
    new.completed_at := null;
    if new.gtask_id is not null and old.status not in ('done', 'dropped') then new.gtask_state := 'to_complete'; end if;
  elsif new.status not in ('done', 'dropped', 'someday') and old.status in ('done', 'dropped', 'someday') then
    new.completed_at := null;
    if new.gtask_id is not null and coalesce(current_setting('brain.via', true), '') <> 'google' then
      new.gtask_state := 'to_reopen';
    end if;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_gtask_seen(p_gtask_id text, p_list_id text, p_title text, p_due date, p_notes text, p_completed boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c commitments; link jsonb; r jsonb;
begin
  select * into c from commitments where gtask_id = p_gtask_id;
  if found then
    if c.gtask_list is null then update commitments set gtask_list = p_list_id where id = c.id; end if;
    if c.gtask_state in ('to_complete', 'to_reopen', 'to_update', 'to_create') then
      return jsonb_build_object('id', c.id, 'result', 'pending push');
    end if;
    if p_completed and c.status not in ('done', 'dropped') then
      perform brain_complete(c.id, 'done', 'google', 'ticked in Google Tasks');
      update commitments set gtask_state = 'synced' where id = c.id;
      return jsonb_build_object('id', c.id, 'result', 'completed');
    elsif not p_completed and c.status = 'done' then
      perform brain_complete(c.id, 'open', 'google', 'reopened in Google Tasks');
      update commitments set gtask_state = 'synced' where id = c.id;
      return jsonb_build_object('id', c.id, 'result', 'reopened');
    end if;
    return jsonb_build_object('id', c.id, 'result', 'same');
  end if;
  if p_completed then return jsonb_build_object('result', 'ignored completed'); end if;
  select value->p_title into link from kv where key = 'gtask_title_links';
  if jsonb_typeof(link) = 'number' then
    update commitments set gtask_id = p_gtask_id, gtask_list = p_list_id, gtask_state = 'synced'
    where id = (link::text)::bigint and gtask_id is null;
    if found then return jsonb_build_object('id', (link::text)::bigint, 'result', 'linked'); end if;
  end if;
  r := brain_add_task(p_title, p_due, link->>'pursuit_id', link->>'goal_id', p_notes, 'google', p_gtask_id);
  update commitments set gtask_list = p_list_id where id = (r->>'id')::bigint;
  return r;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_upsert_goal(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare gid text := nullif(trim(p->>'id'), '');
begin
  if gid is null then raise exception 'Goal id required'; end if;
  insert into goals (id, kind, parent_id, box_key, title, weekly_target, unit, sort, status, source_fact_id)
  values (gid, coalesce(p->>'kind', 'action'), nullif(p->>'parent_id', ''), nullif(p->>'box_key', ''),
          coalesce(p->>'title', gid), nullif(p->>'weekly_target', '')::numeric, nullif(p->>'unit', ''),
          coalesce((p->>'sort')::int, 0), coalesce(p->>'status', 'active'), nullif(p->>'source_fact_id', '')::bigint)
  on conflict (id) do update set
    title         = coalesce(p->>'title', goals.title),
    weekly_target = case when p ? 'weekly_target' then nullif(p->>'weekly_target', '')::numeric else goals.weekly_target end,
    unit          = case when p ? 'unit' then nullif(p->>'unit', '') else goals.unit end,
    sort          = coalesce((p->>'sort')::int, goals.sort),
    status        = coalesce(p->>'status', goals.status),
    updated_at    = now();
  return jsonb_build_object('id', gid);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_gtask_queue()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', action, 'due', due_at, 'notes',
           case when source in ('voice','desk','checkin') and evidence not like 'Added by % via %' then evidence end,
           'status', status, 'state', gtask_state, 'gtask_id', gtask_id, 'list', gtask_list) order by id), '[]')
  from commitments where owner = 'me' and gtask_state in ('to_create', 'to_update', 'to_complete', 'to_reopen')
$function$
;

CREATE OR REPLACE FUNCTION public.desk_control(p_now timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare m jsonb := desk_mode(p_now); d date := (m->>'day')::date;
begin
  return jsonb_build_object(
    'mode', m,
    'events', (select coalesce(jsonb_agg(desk_event_json(c) order by c.starts_at), '[]') from calendar_events c
               where c.starts_at >= (d::timestamp at time zone brain_tz())
                 and c.starts_at < ((d + 1)::timestamp at time zone brain_tz())),
    'big3', (select coalesce(jsonb_agg(desk_commitment_json(c) || jsonb_build_object('rank', p.rank) order by p.rank), '[]')
             from day_priorities p join commitments c on c.id = p.commitment_id where p.day = d),
    'big3_set', exists (select 1 from day_priorities where day = d),
    'tasks', (select coalesce(jsonb_agg(desk_commitment_json(c) order by c.due_at nulls last, c.id), '[]') from commitments c
              where c.owner = 'me' and c.status in ('open', 'needs_review', 'unknown')),
    'owed_to_me', (select coalesce(jsonb_agg(desk_commitment_json(c) order by c.due_at nulls last), '[]') from commitments c
                   where c.beneficiary = 'me' and c.owner <> 'me' and c.status = 'open'),
    'needs_yes', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'kind', p.kind, 'title', p.title, 'body', left(p.body, 1500), 'agent', p.agent, 'payload', p.payload,
                    'commitment_id', p.related->>'commitment_id', 'created', p.created_at) order by p.priority, p.created_at desc), '[]')
                  from proposals p
                  left join commitments c on c.id = nullif(p.related->>'commitment_id', '')::bigint
                  where p.status = 'pending' and p.kind in ('followup', 'calendar', 'review')
                    and not (p.kind = 'followup' and coalesce(c.owner, '') <> 'me' and c.beneficiary = 'me')
                    and not (p.kind = 'calendar' and (c.id is null or c.status <> 'open' or c.due_at < (now() at time zone brain_tz())::date))),
    'briefings', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'body', body)), '[]') from proposals
                  where kind = 'briefing' and status = 'pending'
                    and related->>'calendar_uid' in (select uid from calendar_events where starts_at >= (d::timestamp at time zone brain_tz())
                                                      and starts_at < ((d + 1)::timestamp at time zone brain_tz()))),
    'overdue_count', (select count(*) from commitments where owner = 'me' and status in ('open', 'needs_review', 'unknown')
                      and due_at < (p_now at time zone brain_tz())::date and not coalesce(is_event, false)),
    'attendance_to_confirm', brain_attendance_to_confirm((p_now at time zone brain_tz())::date),
    'health', desk_health());
end $function$
;

CREATE OR REPLACE FUNCTION public.desk_event_json(c calendar_events)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('uid', c.uid, 'title', c.title, 'location', c.location,
    'start', c.starts_at, 'end', coalesce(c.ends_at, c.starts_at + interval '1 hour'), 'end_known', c.ends_at is not null,
    'is_class', c.title ~ '^[A-Z][A-Z0-9]{1,6} B$',
    'clashes_with', (select jsonb_agg(o.title) from calendar_events o
       where o.uid <> c.uid and o.starts_at < coalesce(c.ends_at, c.starts_at + interval '1 hour')
         and coalesce(o.ends_at, o.starts_at + interval '1 hour') > c.starts_at))
$function$
;

CREATE OR REPLACE FUNCTION public.desk_health()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'last_compile', (select max(finished_at) from runs where agent = 'compiler' and status = 'ok'),
    'last_compile_status', (select status from runs where agent = 'compiler' order by started_at desc limit 1),
    'last_compiled_source', (select max(compiled_at) from raw_events),
    'last_source', (select max(received_at) from raw_events),
    'waiting', (select count(*) from raw_events where status in ('pending', 'processing', 'failed')),
    'compiler', brain_compiler_health())
$function$
;

CREATE OR REPLACE FUNCTION public.desk_mode(p_now timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with t as (select (p_now at time zone brain_tz()) as l),
  d as (select l, l::date as today, extract(hour from l)::int as h,
          exists (select 1 from calendar_events where starts_at >= p_now
                  and starts_at < ((l::date + 1)::timestamp at time zone brain_tz())) as more_today
        from t)
  select jsonb_build_object(
    'mode', case when h < 5 or h >= 22 then 'night' when h < 11 then 'morning' when h < 17 then 'day' else 'evening' end,
    'day', case when h >= 21 or (h >= 17 and not more_today) then today + 1 else today end,
    'rolled_to_tomorrow', h >= 21 or (h >= 17 and not more_today),
    'local_time', to_char(l, 'FMHH12:MI am'))
  from d
$function$
;

CREATE OR REPLACE FUNCTION public.desk_person(p_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'entity', (select to_jsonb(e) - 'created_at' from entities e where id = p_id),
    'facts', (select coalesce(jsonb_agg(jsonb_build_object('predicate', predicate, 'value', value, 'since', valid_from::date)
               order by valid_from desc), '[]') from current_facts where subject = p_id),
    'contacts', (select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'value', value)), '[]') from contacts where entity_id = p_id),
    'first_contact', (select jsonb_build_object('at', at, 'channel', channel, 'title', title) from interactions
                      where entity_id = p_id order by at limit 1),
    'last_contact', (select jsonb_build_object('at', at, 'channel', channel, 'title', title) from interactions
                     where entity_id = p_id order by at desc limit 1),
    'timeline', (select coalesce(jsonb_agg(jsonb_build_object('at', at, 'channel', channel, 'title', title, 'source_event', raw_event_id)
                  order by at desc), '[]') from interactions where entity_id = p_id),
    'introduced_by', (select coalesce(jsonb_agg(distinct x.src), '[]') from edges x where x.dst = p_id and x.rel in ('introduced', 'referred')),
    'connections', (select coalesce(jsonb_agg(distinct jsonb_build_object('rel', x.rel, 'with', case when x.src = p_id then x.dst else x.src end)), '[]')
                    from edges x where p_id in (x.src, x.dst) and 'me' not in (x.src, x.dst)),
    'i_owe', (select coalesce(jsonb_agg(desk_commitment_json(c)), '[]') from commitments c
              where c.owner = 'me' and c.beneficiary = p_id and c.status in ('open', 'needs_review', 'unknown')),
    'owes_me', (select coalesce(jsonb_agg(desk_commitment_json(c)), '[]') from commitments c
                where c.owner = p_id and c.beneficiary = 'me' and c.status = 'open'))
$function$
;

CREATE OR REPLACE FUNCTION public.desk_people(p_org text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with ro as (select unnest(roster_only_ids()) as id),
  person_org as (
    select e.id, e.name,
      coalesce((select o.dst from edges w join edges o on o.src = w.dst and o.rel = 'office_of'
                where w.src = e.id and w.rel = 'works_at' limit 1),
               (select w.dst from edges w where w.src = e.id and w.rel = 'works_at' limit 1),
               (select w.dst from edges w where w.src = e.id and w.rel = 'studies_at' limit 1),
               (select kv.value->>lower(split_part(c.value, '@', 2)) from contacts c, kv
                where kv.key = 'org_email_domains' and c.entity_id = e.id and c.kind = 'email'
                  and kv.value ? lower(split_part(c.value, '@', 2)) limit 1)) as org
    from entities e where e.type = 'person' and e.id <> 'me' and e.id not in (select id from ro)
  ),
  last_contact as (select entity_id, max(at) as at, count(*) as n from interactions group by 1),
  org_events as (
    select o.id as org, max(x.at) as at from entities o
    cross join lateral (
      select i.at from interactions i where i.entity_id = o.id
      union all
      select r.occurred_at from pursuits p join story_events se on se.story_id = p.story_id
        join raw_events r on r.id = se.raw_event_id where p.org_entity = o.id) x
    where o.type = 'org' group by o.id
  )
  select case when p_org is null then jsonb_build_object(
      'orgs', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name, 'people', x.n,
                 'active_30d', x.active, 'last', greatest(x.last, oe.at)) order by x.active desc, x.n desc), '[]')
               from (select org, count(*) n, max(lc.at) last,
                       count(*) filter (where lc.at > now() - interval '30 days') active
                     from person_org po left join last_contact lc on lc.entity_id = po.id
                     where org is not null group by org) x join entities o on o.id = x.org
               left join org_events oe on oe.org = x.org),
      'unplaced', (select count(*) from person_org where org is null),
      'roster_only', (select count(*) from ro))
    else jsonb_build_object(
      'org', (select jsonb_build_object('id', id, 'name', name, 'last_contact', (select at from org_events where org = p_org))
              from entities where id = p_org),
      'people', (select coalesce(jsonb_agg(jsonb_build_object('id', po.id, 'name', po.name,
                   'last_contact', lc.at, 'contacts_n', coalesce(lc.n, 0),
                   'i_owe', exists (select 1 from commitments c where c.owner = 'me' and c.beneficiary = po.id and c.status = 'open'),
                   'owes_me', exists (select 1 from commitments c where c.owner = po.id and c.beneficiary = 'me' and c.status = 'open'))
                   order by lc.at desc nulls last), '[]')
                 from person_org po left join last_contact lc on lc.entity_id = po.id where po.org = p_org),
      'links', (select coalesce(jsonb_agg(distinct jsonb_build_object('a', x.src, 'b', x.dst, 'rel', x.rel)), '[]')
                from edges x join person_org a on a.id = x.src join person_org b on b.id = x.dst
                where a.org = p_org and b.org = p_org and x.src <> x.dst))
    end
$function$
;

CREATE OR REPLACE FUNCTION public.desk_week(p_start date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  s date := coalesce(p_start, (now() at time zone brain_tz())::date
                      - (extract(isodow from now() at time zone brain_tz())::int - 1));
  t0 timestamptz := s::timestamp at time zone brain_tz();
  t1 timestamptz := (s + 7)::timestamp at time zone brain_tz();
begin
  return jsonb_build_object(
    'week_start', s,
    'events', (select coalesce(jsonb_agg(desk_event_json(c) order by c.starts_at), '[]') from calendar_events c
               where c.starts_at >= t0 and c.starts_at < t1),
    'events_without_end', (select count(*) from calendar_events where starts_at >= t0 and starts_at < t1 and ends_at is null),
    'blocks', (select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'title', b.title, 'start', b.starts_at, 'end', b.ends_at,
                 'kind', b.kind, 'commitment_id', b.commitment_id, 'pursuit_id', b.pursuit_id,
                 'goal_id', coalesce(b.goal_id, (select goal_id from pursuits where id = b.pursuit_id)),
                 'in_calendar', b.gcal_event_id is not null) order by b.starts_at), '[]')
               from time_blocks b where b.starts_at >= t0 and b.starts_at < t1 and coalesce(b.gcal_state, '') <> 'to_delete'),
    'backlog', (select coalesce(jsonb_agg(desk_commitment_json(c) order by c.due_at nulls last), '[]') from commitments c
                where c.owner = 'me' and c.status = 'open'
                  and not exists (select 1 from time_blocks b where b.commitment_id = c.id and b.starts_at >= t0)),
    'goal_actions', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title, 'box', box_key,
                       'weekly_target', weekly_target, 'unit', unit) order by box_key, sort), '[]')
                     from goals where kind = 'action' and status = 'active'),
    'utilization', jsonb_build_object(
       'awake_hours', 98,
       'event_hours', round((select coalesce(sum(extract(epoch from coalesce(ends_at, starts_at + interval '1 hour') - starts_at)), 0) / 3600
                             from calendar_events where starts_at >= t0 and starts_at < t1)::numeric, 1),
       'planned_hours', round((select coalesce(sum(extract(epoch from ends_at - starts_at)), 0) / 3600
                               from time_blocks where kind = 'planned' and starts_at >= t0 and starts_at < t1)::numeric, 1),
       'actual_hours', round((select coalesce(sum(extract(epoch from ends_at - starts_at)), 0) / 3600
                              from time_blocks where kind = 'actual' and starts_at >= t0 and starts_at < t1)::numeric, 1)),
    'hours_by_box', (select coalesce(jsonb_object_agg(box, hrs), '{}') from (
       select coalesce(g.box_key, 'unassigned') box, round((sum(extract(epoch from b.ends_at - b.starts_at)) / 3600)::numeric, 1) hrs
       from time_blocks b left join goals g on g.id = coalesce(b.goal_id, (select goal_id from pursuits where id = b.pursuit_id))
       where b.starts_at >= t0 and b.starts_at < t1 group by 1) x));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_file_commitment(p_id bigint, p_fields jsonb, p_run_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare k text; c commitments;
begin
  for k in select jsonb_object_keys(p_fields) loop
    if k not in ('pursuit_id', 'goal_id', 'estimate_min', 'is_event') then raise exception 'Field % cannot be set here', k; end if;
  end loop;
  select * into c from commitments where id = p_id;
  if not found then raise exception 'Commitment % not found', p_id; end if;
  if nullif(p_fields->>'pursuit_id','') is not null and not exists (select 1 from pursuits where id = p_fields->>'pursuit_id')
    then raise exception 'pursuit unknown: %', p_fields->>'pursuit_id'; end if;
  if nullif(p_fields->>'goal_id','') is not null and not exists (select 1 from goals where id = p_fields->>'goal_id')
    then raise exception 'goal unknown: %', p_fields->>'goal_id'; end if;
  perform set_config('brain.estimate_by', 'compiler', true);
  perform set_config('brain.run_id', coalesce(p_run_id, 'filing'), true);
  perform set_config('brain.reason', 'filed by the compiler', true);
  update commitments set
    pursuit_id   = case when p_fields ? 'pursuit_id' then nullif(p_fields->>'pursuit_id','') else pursuit_id end,
    goal_id      = case when p_fields ? 'goal_id' then nullif(p_fields->>'goal_id','') else goal_id end,
    estimate_min = case when p_fields ? 'estimate_min' and coalesce(estimate_source,'') <> 'his'
                        then nullif(p_fields->>'estimate_min','')::int else estimate_min end,
    is_event     = coalesce((p_fields->>'is_event')::boolean, is_event),
    updated_at   = now()
  where id = p_id;
  perform set_config('brain.estimate_by', '', true);
  return jsonb_build_object('id', p_id, 'filed', p_fields);
end $function$
;

CREATE OR REPLACE FUNCTION public.desk_goals(p_now timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  today date := (p_now at time zone brain_tz())::date;
  s date := today - (extract(isodow from today)::int - 1);
  t0 timestamptz := s::timestamp at time zone brain_tz();
  t1 timestamptz := (s + 7)::timestamp at time zone brain_tz();
begin
  return jsonb_build_object(
    'week_start', s,
    'center', (select title from goals where id = 'center'),
    'boxes', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', g.id, 'box', g.box_key, 'title', g.title, 'tracker', g.tracker,
        'done_week', (select count(*) from commitments c left join pursuits p on p.id = c.pursuit_id
                      where coalesce(c.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                        and c.status = 'done' and c.completed_at >= t0 and c.completed_at < t1),
        'open', (select count(*) from commitments c left join pursuits p on p.id = c.pursuit_id
                 where coalesce(c.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                   and c.owner = 'me' and c.status in ('open', 'needs_review', 'unknown')),
        'hours_week', (select round((coalesce(sum(extract(epoch from b.ends_at - b.starts_at)), 0) / 3600)::numeric, 1)
                       from time_blocks b left join pursuits p on p.id = b.pursuit_id
                       where coalesce(b.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                         and b.starts_at >= t0 and b.starts_at < t1),
        'targets', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'action', a.title, 'target', a.weekly_target,
                       'unit', a.unit,
                       'done', (select coalesce(sum(sessions), 0) from goal_sessions(a.id, s, s + 6)),
                       'days', (select coalesce(jsonb_agg(jsonb_build_object('day', day, 'sessions', sessions, 'source', source)), '[]')
                                from goal_sessions(a.id, s, s + 6)))), '[]')
                    from goals a where a.parent_id = g.id and a.weekly_target is not null),
        'actions', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'title', a.title) order by a.sort), '[]')
                    from goals a where a.parent_id = g.id and a.status = 'active')
      ) order by g.sort), '[]') from goals g where g.kind = 'box' and g.status = 'active'));
end $function$
;

CREATE OR REPLACE FUNCTION public.desk_trust()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with ro as (select unnest(roster_only_ids()) as id),
  hint as (select e.id, coalesce(substring(e.aliases::text from 'Section ([A-J])'), upper(substring(e.id from '-section-([a-j])$')),
                                 case when e.aliases::text ilike '%section-mate%' then 'B' end) as sec
           from entities e where e.type = 'person' and e.name !~ ' ')
  select jsonb_build_object(
    'stale', (select coalesce(jsonb_agg(jsonb_build_object('fact_id', f.id, 'subject', coalesce(e.name, f.subject),
                'predicate', f.predicate, 'value', left(f.value, 160), 'age_days', now()::date - f.valid_from::date,
                'limit_days', d.days) order by now()::date - f.valid_from::date - d.days desc), '[]')
              from current_facts f join fact_decay d on d.predicate = split_part(f.predicate, ':', 1)
              left join entities e on e.id = f.subject
              where f.valid_from < now() - make_interval(days => d.days)),
    'possible_duplicates', (select coalesce(jsonb_agg(jsonb_build_object('a', a.id, 'a_name', a.name, 'b', b.id, 'b_name', b.name)), '[]')
              from entities a join entities b on a.id < b.id and a.type = b.type and a.type = 'person'
              where (((lower(split_part(a.name, ' ', 1)) = lower(split_part(b.name, ' ', 1)) and (a.name !~ ' ' or b.name !~ ' '))
                       and not exists (select 1 from ro where ro.id in (a.id, b.id)))
                 or (lower(split_part(a.name, ' ', 1)) = lower(split_part(b.name, ' ', 1))
                     and exists (select 1 from ro where ro.id in (a.id, b.id))
                     and exists (select 1 from hint h join current_facts f on f.predicate = 'section' and f.value = 'Section ' || h.sec
                                 where (h.id = a.id and f.subject = b.id) or (h.id = b.id and f.subject = a.id))))
                 or a.summary ilike '%POSSIBLE DUPLICATE OF ' || b.id || '%' or b.summary ilike '%POSSIBLE DUPLICATE OF ' || a.id || '%'),
    'corrections', (select coalesce(jsonb_agg(jsonb_build_object('source_event', r.id, 'title', r.title, 'at', r.occurred_at,
                      'status', r.status,
                      'changed', (select coalesce(jsonb_agg(cl.summary), '[]') from change_log cl where cl.raw_event_id = r.id)) order by r.occurred_at desc), '[]')
                    from (select * from raw_events where provider in ('correction', 'confirmation') order by occurred_at desc limit 10) r),
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'agent', agent, 'started', started_at, 'finished', finished_at,
               'status', status, 'note', error) order by started_at desc), '[]')
             from (select * from runs order by started_at desc limit 10) x),
    'health', desk_health())
$function$
;

CREATE OR REPLACE FUNCTION public.ny_now()
 RETURNS timestamp without time zone
 LANGUAGE sql
 STABLE
AS $function$
  select now() at time zone brain_tz()
$function$
;

CREATE OR REPLACE FUNCTION public.desk_workbench()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with recursive tree as (
    select id, id as root from pursuits
    union all select p.id, t.root from pursuits p join tree t on p.parent_id = t.id
  ),
  act as (
    select p.id,
      greatest(
        (select max(greatest(c.created_at, c.completed_at)) from commitments c join tree t on t.id = c.pursuit_id
          where t.root = p.id and c.run_id is distinct from 'backfill'),
        (select max(r.occurred_at) from tree t join pursuits q on q.id = t.id
           join story_events se on se.story_id = q.story_id join raw_events r on r.id = se.raw_event_id
          where t.root = p.id),
        (select max(i.at) from interactions i where p.org_entity is not null and i.entity_id = p.org_entity)) as last_activity
    from pursuits p
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'parent_id', p.parent_id, 'kind', p.kind, 'title', p.title, 'goal_id', p.goal_id,
      'stage', p.stage, 'deadline', p.deadline, 'status', p.status,
      'summary', p.summary, 'summary_at', p.summary_at,
      'summary_stale', p.summary_at is null or p.summary_at < now() - interval '24 hours',
      'last_activity', a.last_activity,
      'quiet_days', (now()::date - a.last_activity::date),
      'open_moves', (select count(*) from commitments c join tree t on t.id = c.pursuit_id
                     where t.root = p.id and c.owner = 'me' and c.status in ('open', 'needs_review', 'unknown')),
      'next_move', (select desk_commitment_json(c) from commitments c join tree t on t.id = c.pursuit_id
                    where t.root = p.id and c.owner = 'me' and c.status = 'open'
                    order by c.due_at nulls last, c.created_at limit 1),
      'ask_close', p.status = 'active' and a.last_activity < now() - interval '14 days'
                   and not exists (select 1 from commitments c join tree t on t.id = c.pursuit_id
                                   where t.root = p.id and c.status = 'open'),
      'people', (select coalesce(jsonb_agg(distinct jsonb_build_object('id', e.id, 'name', e.name)), '[]')
                 from edges x join entities e on e.id = x.src and e.type = 'person'
                 where p.org_entity is not null and x.rel = 'works_at'
                   and (x.dst = p.org_entity or x.dst in (select src from edges where rel = 'office_of' and dst = p.org_entity))),
      'lessons', (select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'title', l.title, 'description', l.description,
                    'last_seen', l.last_seen) order by l.last_seen desc nulls last), '[]')
                  from patterns l where l.pursuit_id = p.id and l.status = 'active'
                    and (l.last_seen is null or l.last_seen > now() - interval '21 days'))
    ) order by p.parent_id nulls first, (p.status = 'active') desc, a.last_activity desc nulls last), '[]')
  from pursuits p join act a on a.id = p.id
$function$
;

CREATE OR REPLACE FUNCTION public.desk_review(p_month date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  m date := date_trunc('month', coalesce(p_month, (now() at time zone brain_tz())::date))::date;
  t0 timestamptz := m::timestamp at time zone brain_tz();
  t1 timestamptz := (m + interval '1 month')::timestamp at time zone brain_tz();
  exact_from date := '2026-11-17';
begin
  return jsonb_build_object(
    'month', m,
    'approximate_before', case when m < exact_from then exact_from end,
    'approximate_note', case when m < exact_from then
       'Completion dates before 17 Nov were backfilled from when each item last changed, so kept, dropped and late counts for that part of the month are approximate.' end,
    'boxes', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'box', g.box_key, 'title', g.title,
       'done', (select count(*) from commitments c left join pursuits p on p.id = c.pursuit_id
                where coalesce(c.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                  and c.status = 'done' and c.completed_at >= t0 and c.completed_at < t1),
       'open', (select count(*) from commitments c left join pursuits p on p.id = c.pursuit_id
                where coalesce(c.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                  and c.owner = 'me' and c.status = 'open'),
       'hours', (select round((coalesce(sum(extract(epoch from b.ends_at - b.starts_at)), 0) / 3600)::numeric, 1) from time_blocks b
                 left join pursuits p on p.id = b.pursuit_id
                 where coalesce(b.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id)
                   and b.starts_at >= t0 and b.starts_at < t1),
       'targets', (select coalesce(jsonb_agg(jsonb_build_object('action', a.title, 'weekly_target', a.weekly_target, 'unit', a.unit,
                     'done_month', (select coalesce(sum(sessions), 0) from goal_sessions(a.id, m, (m + interval '1 month')::date - 1)))), '[]')
                   from goals a where a.parent_id = g.id and a.weekly_target is not null)
      ) order by g.sort), '[]') from goals g where g.kind = 'box'),
    'promises', jsonb_build_object(
       'kept', (select count(*) from commitments where owner = 'me' and status = 'done' and completed_at >= t0 and completed_at < t1),
       'dropped', (select count(*) from commitments where owner = 'me' and status = 'dropped' and completed_at >= t0 and completed_at < t1),
       'late', (select count(*) from commitments where owner = 'me' and status = 'done' and completed_at >= t0 and completed_at < t1
                and due_at is not null and completed_at::date > due_at),
       'late_exact', (select count(*) from commitments where owner = 'me' and status = 'done' and completed_at >= greatest(t0, exact_from::timestamptz)
                and completed_at < t1 and due_at is not null and completed_at::date > due_at),
       'open_overdue', (select count(*) from commitments where owner = 'me' and status in ('open', 'needs_review', 'unknown')
                        and due_at < (now() at time zone brain_tz())::date)));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_backfill_estimates()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n int;
begin
  perform set_config('brain.estimate_by', 'compiler', true);
  update commitments set estimate_min = 30, estimate_source = 'default'
  where owner = 'me' and estimate_min is null and status in ('open','needs_review','unknown');
  get diagnostics n = row_count;
  perform set_config('brain.estimate_by', '', true);
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_context(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ev raw_events; hay text; ids text[]; thread text; ro text[];
begin
  select * into ev from raw_events where id = p_id;
  if not found then raise exception 'raw event % not found', p_id; end if;
  hay := lower(coalesce(ev.title,'') || ' ' || coalesce(ev.content,''));
  thread := ev.payload->>'thread_id';
  ro := roster_only_ids();
  select array_agg(e.id) into ids from entities e
  where e.id = 'me'
    or (not (e.id = any(ro)) and exists (
      select 1 from (select e.name as n union all select jsonb_array_elements_text(e.aliases)) names
      where length(n) > 2 and (position(lower(n) in hay) > 0
        or (length(split_part(n,' ',1)) > 3 and hay ~ ('\m' || lower(split_part(n,' ',1)) || '\M')))))
    or (e.id = any(ro) and position(lower(e.name) in hay) > 0)
    or (e.id = any(ro) and exists (select 1 from contacts c where c.entity_id = e.id and c.kind = 'email'
                                   and position(lower(c.value) in hay) > 0));
  return jsonb_build_object(
    'event', jsonb_build_object('id', ev.id, 'provider', ev.provider, 'date', ev.occurred_at, 'title', ev.title, 'kind', ev.kind,
                                'consent_scope', ev.consent_scope, 'is_revision_of', ev.revision_of,
                                'thread_id', thread, 'from', ev.payload->>'from',
                                'content', left(ev.content, 150000)),
    'entities', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'type',type,'name',name,'aliases',aliases)), '[]')
                 from entities where not (id = any(ro)) or id = any(ids)),
    'mentioned_entity_details', (select coalesce(jsonb_agg(to_jsonb(e) - 'created_at' - 'updated_at'), '[]') from entities e where e.id = any(ids)),
    'current_facts', (select coalesce(jsonb_agg(jsonb_build_object('subject',subject,'predicate',predicate,'value',value,
                        'valid_from',valid_from,'source',source_title)), '[]')
                      from (select * from current_facts where subject = any(ids) order by valid_from desc limit 400) f),
    'stories', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title)), '[]') from stories where status = 'active'),
    'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'owner',owner,'beneficiary',beneficiary,
                           'action',action,'due_at',due_at,'status',status,'pursuit_id',pursuit_id,'goal_id',goal_id,
                           'is_event',is_event)), '[]')
                         from commitments where status in ('open','needs_review','unknown')),
    'pursuits', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'parent_id',parent_id,
                    'goal_id',goal_id,'stage',stage,'deadline',deadline,'org_entity',org_entity,'story_id',story_id)
                    order by parent_id nulls first, id), '[]') from pursuits where status in ('active','paused')),
    'goals', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'box',box_key,'title',title) order by box_key, sort), '[]')
              from goals where status = 'active' and kind in ('box','action')),
    'thread_open_commitments', case when thread is null then '[]'::jsonb else
      (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'owner',c.owner,'action',c.action,'from_event',c.raw_event_id,
                 'event_date',r.occurred_at)), '[]')
       from commitments c join raw_events r on r.id = c.raw_event_id
       where r.payload->>'thread_id' = thread and r.id <> ev.id and c.status in ('open','needs_review','unknown')) end);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_rewrite_fact(p_fact_id bigint, p_predicate text, p_value text, p_run_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare f facts; nid bigint;
begin
  select * into f from facts where id = p_fact_id and status = 'current' and class = 'declared' and predicate like 'hypothesis:%';
  if not found then raise exception 'Fact % is not a confirmed hypothesis waiting for a rewrite', p_fact_id; end if;
  if coalesce(trim(p_predicate), '') = '' or p_predicate like 'hypothesis:%' then raise exception 'Give a plain predicate'; end if;
  if coalesce(trim(p_value), '') = '' then raise exception 'Give the plain wording'; end if;
  perform set_config('brain.raw_event_id', coalesce(f.raw_event_id::text, ''), true);
  perform set_config('brain.run_id', coalesce(p_run_id, 'rewrite'), true);
  perform set_config('brain.reason', 'confirmed hypothesis rewritten as a plain fact', true);
  update facts set status = 'superseded', valid_to = now() where id = f.id;
  insert into facts (subject, predicate, value, value_entity, kind, class, confidence, valid_from, raw_event_id,
                     evidence, supersedes, run_id, status)
  values (f.subject, trim(p_predicate), trim(p_value), f.value_entity, 'fact', 'declared', 1.0, f.valid_from, f.raw_event_id,
          f.evidence, f.id, coalesce(p_run_id, 'rewrite'), 'current')
  returning id into nid;
  return jsonb_build_object('old', f.id, 'new', nid);
end $function$
;

CREATE OR REPLACE FUNCTION public.commitment_estimate_defaults()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if tg_op = 'INSERT' then
    if new.owner = 'me' and new.estimate_min is null then new.estimate_min := 30; new.estimate_source := 'default';
    elsif new.estimate_min is not null and new.estimate_source is null then
      new.estimate_source := case when coalesce(current_setting('brain.estimate_by', true), '') = 'compiler' then 'compiler' else 'his' end;
    end if;
  elsif new.estimate_min is distinct from old.estimate_min and new.estimate_source is not distinct from old.estimate_source then
    new.estimate_source := case when coalesce(current_setting('brain.estimate_by', true), '') = 'compiler' then 'compiler' else 'his' end;
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_log_progress(p_goal_id text, p_day date, p_count integer, p_raw_event_id bigint DEFAULT NULL::bigint, p_note text DEFAULT NULL::text, p_source text DEFAULT 'checkin'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not exists (select 1 from goals where id = p_goal_id) then raise exception 'goal unknown: %', p_goal_id; end if;
  insert into goal_progress (goal_id, day, count, source, raw_event_id, note)
  values (p_goal_id, p_day, p_count, coalesce(p_source, 'checkin'), p_raw_event_id, p_note)
  on conflict (goal_id, day, source) do update set count = excluded.count, raw_event_id = excluded.raw_event_id,
    note = excluded.note, created_at = now();
  return jsonb_build_object('goal', p_goal_id, 'day', p_day, 'count', p_count);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_release_claims(p_since timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ids bigint[];
begin
  with r as (
    update raw_events set status = 'pending', claimed_at = null
    where status = 'processing' and claimed_at >= p_since
    returning id)
  select array_agg(id order by id) into ids from r;
  return to_jsonb(coalesce(ids, '{}'));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_wrapup(p jsonb, p_run_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare it jsonb; errs jsonb := '[]'; n jsonb := '{}'; k text; started timestamptz; applied jsonb := null;
  released jsonb; n_ok int := 0; n_bad int := 0; note text; st text;
begin
  select started_at into started from runs where id = p_run_id;
  if started is null then raise exception 'Unknown run %: call brain_run_start first', p_run_id; end if;
  -- the compiled diffs, if sent here
  if jsonb_typeof(p->'diffs') = 'array' and jsonb_array_length(p->'diffs') > 0 then
    applied := brain_apply_diffs(p->'diffs', p_run_id);
    n_ok := (applied->>'applied')::int; n_bad := (applied->>'errors')::int;
  end if;
  foreach k in array array['files','summaries','rewrites','briefings','diary','progress','answers'] loop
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
          when 'answers' then perform brain_answer_ask(it || jsonb_build_object('run_id', p_run_id));
          when 'progress' then perform brain_log_progress(it->>'goal_id', (it->>'day')::date, (it->>'count')::int,
                                                          nullif(it->>'raw_event_id', '')::bigint, it->>'note', 'compiler');
        end case;
        n := jsonb_set(n, array[k], to_jsonb((n->>k)::int + 1));
      exception when others then
        errs := errs || jsonb_build_array(jsonb_build_object('part', k, 'item', it, 'error', sqlerrm));
      end;
    end loop;
  end loop;
  -- anything claimed in this run and not compiled goes back to the queue for the next run
  released := brain_release_claims(started);
  -- the run note is what the database did, not what the model says it did
  note := format('db: %s diffs applied, %s diff errors, %s claimed but not applied (back in queue), files %s, summaries %s, rewrites %s, briefings %s, diary %s, answers %s, wrapup errors %s',
    n_ok, n_bad, jsonb_array_length(released), n->>'files', n->>'summaries', n->>'rewrites', n->>'briefings', n->>'diary', n->>'answers',
    jsonb_array_length(errs)) || coalesce(' | model: ' || nullif(p->>'note', ''), '');
  st := case when jsonb_array_length(released) > 0 or n_bad > 0 then 'partial' else coalesce(p->>'status', 'ok') end;
  perform brain_run_finish(p_run_id, st, note);
  return jsonb_build_object('status', st, 'note', note, 'applied', applied, 'released_to_queue', released, 'done', n, 'errors', errs,
    'remaining', (select count(*) from raw_events where status = 'pending'));
end $function$
;

CREATE OR REPLACE FUNCTION public.goal_sessions(p_goal_id text, p_from date, p_to date)
 RETURNS TABLE(day date, sessions integer, source text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with cal as (
    select (c.starts_at at time zone brain_tz())::date d, count(*)::int n
    from calendar_events c, kv
    where kv.key = 'goal_session_patterns' and kv.value ? p_goal_id
      and c.title ~* (kv.value->>p_goal_id)
      and coalesce(c.ends_at, c.starts_at + interval '1 hour') < now()
      and (c.starts_at at time zone brain_tz())::date between p_from and p_to
    group by 1
  ), act as (
    select (b.starts_at at time zone brain_tz())::date d, count(*)::int n
    from time_blocks b where b.goal_id = p_goal_id and b.kind = 'actual'
      and (b.starts_at at time zone brain_tz())::date between p_from and p_to
    group by 1
  ), rep as (
    select g.day d, max(g.count)::int n from goal_progress g
    where g.goal_id = p_goal_id and g.day between p_from and p_to group by 1
  ), days as (select d from cal union select d from act union select d from rep)
  select days.d,
         coalesce(rep.n, coalesce(cal.n, 0) + coalesce(act.n, 0)),
         case when rep.n is not null then 'reported' else 'calendar' end
  from days left join cal on cal.d = days.d left join act on act.d = days.d left join rep on rep.d = days.d
  order by 1
$function$
;

CREATE OR REPLACE FUNCTION public.brain_confirm_summaries()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n int;
begin
  update pursuits p set summary_at = now()
  where p.status in ('active','paused') and p.summary is not null
    and p.summary_at < now() - interval '12 hours'
    and not pursuit_changed_since(p.id, p.summary_at);
  get diagnostics n = row_count;
  return n;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_compile_followups(p_limit integer DEFAULT 15)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'unfiled', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'action',action,'due_at',due_at,
                  'pursuit_id',pursuit_id,'goal_id',goal_id,'estimate_min',estimate_min,'estimate_source',estimate_source,
                  'is_event',is_event) order by id), '[]')
                from commitments where owner = 'me' and status in ('open','needs_review','unknown')
                  and ((pursuit_id is null and goal_id is null) or estimate_min is null
                       or coalesce(estimate_source, 'default') = 'default')),
    'summaries', (select coalesce(jsonb_agg(x order by x->>'summary_at' nulls first), '[]') from (
        select jsonb_build_object(
          'id', p.id, 'title', p.title, 'kind', p.kind, 'stage', p.stage, 'deadline', p.deadline, 'status', p.status,
          'parent', p.parent_id, 'summary', p.summary, 'summary_at', p.summary_at,
          'open', (select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'action',c.action,'due',c.due_at,'status',c.status)), '[]')
                   from commitments c where c.pursuit_id = p.id and c.status in ('open','needs_review','unknown')),
          'closed_14d', (select coalesce(jsonb_agg(jsonb_build_object('action',c.action,'status',c.status,'at',c.completed_at)), '[]')
                         from commitments c where c.pursuit_id = p.id and c.status in ('done','dropped')
                           and c.completed_at > now() - interval '14 days'),
          'children', (select coalesce(jsonb_agg(jsonb_build_object('title',k.title,'stage',k.stage,'summary',left(k.summary,200))), '[]')
                       from pursuits k where k.parent_id = p.id and k.status = 'active'),
          'story_notes', (select coalesce(jsonb_agg(jsonb_build_object('date',r.occurred_at::date,'note',se.note) order by r.occurred_at desc), '[]')
                          from (select * from story_events where story_id = p.story_id) se
                          join raw_events r on r.id = se.raw_event_id
                          where r.occurred_at > now() - interval '60 days'),
          'org_facts', (select coalesce(jsonb_agg(jsonb_build_object('predicate',f.predicate,'value',f.value,'since',f.valid_from::date)), '[]')
                        from (select * from current_facts where subject = p.org_entity
                              or predicate in ('stage:' || coalesce(p.org_entity,'-'), 'target_office:' || coalesce(p.org_entity,'-'))
                              order by valid_from desc limit 12) f),
          'people', (select count(*) from edges ed where ed.rel = 'works_at' and ed.dst = p.org_entity)
        ) x
        from pursuits p
        where p.status in ('active','paused') and (p.summary is null or pursuit_changed_since(p.id, p.summary_at))
        order by p.summary_at nulls first, p.id
        limit p_limit) s),
    'rewrites', (select coalesce(jsonb_agg(jsonb_build_object('fact_id',id,'subject',subject,'predicate',predicate,
                   'value',value,'confirmed_note',evidence)), '[]')
                 from facts where status = 'current' and class = 'declared' and predicate like 'hypothesis:%'));
$function$
;

CREATE OR REPLACE FUNCTION public.pursuit_changed_since(p_id text, p_since timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with recursive tree as (select id from pursuits where id = p_id
                          union all select p.id from pursuits p join tree t on p.parent_id = t.id)
  select p_since is null
    or exists (select 1 from commitments c where c.pursuit_id in (select id from tree)
               and greatest(c.created_at, c.completed_at, c.updated_at) > p_since)
    or exists (select 1 from tree t join pursuits q on q.id = t.id join story_events se on se.story_id = q.story_id
               join raw_events r on r.id = se.raw_event_id where r.received_at > p_since)
    or exists (select 1 from pursuits q where q.id = p_id and q.org_entity is not null
               and exists (select 1 from facts f where f.subject = q.org_entity and f.learned_at > p_since))
$function$
;

CREATE OR REPLACE FUNCTION public.roster_only_ids()
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(array_agg(e.id), '{}') from entities e
  where e.type = 'person' and e.id <> 'me'
    and e.created_at >= coalesce((select min(received_at) from raw_events where provider = 'roster'), 'infinity')
    and exists (select 1 from facts f join raw_events r on r.id = f.raw_event_id
                where f.subject = e.id and r.provider = 'roster')
    and not exists (select 1 from facts f left join raw_events r on r.id = f.raw_event_id
                    where f.subject = e.id and coalesce(r.provider, '') <> 'roster')
    and not exists (select 1 from edges x left join raw_events r on r.id = x.raw_event_id
                    where (x.src = e.id or x.dst = e.id) and coalesce(r.provider, '') <> 'roster')
    and not exists (select 1 from commitments c where c.owner = e.id or c.beneficiary = e.id)
    and not exists (select 1 from interactions i where i.entity_id = e.id)
$function$
;

CREATE OR REPLACE FUNCTION public.brain_save_diary(p_day date, p_entry jsonb, p_run_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare cur diary_entries; ppl text[]; prs text[]; bxs text[];
begin
  if coalesce(trim(p_entry->>'body'), '') = '' then raise exception 'diary entry needs a body'; end if;
  select * into cur from diary_entries where day = p_day for update;
  if found and cur.his_edited_at is not null then
    return jsonb_build_object('result', 'kept_his_edit', 'day', p_day);
  end if;
  select coalesce(array_agg(x), '{}') into ppl from jsonb_array_elements_text(coalesce(p_entry->'people', '[]')) x
    where exists (select 1 from entities where id = x and type in ('person','self'));
  select coalesce(array_agg(x), '{}') into prs from jsonb_array_elements_text(coalesce(p_entry->'pursuits', '[]')) x
    where exists (select 1 from pursuits where id = x);
  select coalesce(array_agg(x), '{}') into bxs from jsonb_array_elements_text(coalesce(p_entry->'boxes', '[]')) x
    where exists (select 1 from goals where id = x and kind = 'box');
  insert into diary_entries as d (day, body, mood, quotes, people, pursuits, boxes, source_ids, written_by, compiled_at, run_id)
  values (p_day, trim(p_entry->>'body'), nullif(trim(p_entry->>'mood'), ''), coalesce(p_entry->'quotes', '[]'), ppl, prs, bxs,
          coalesce((select array_agg(x::bigint) from jsonb_array_elements_text(coalesce(p_entry->'source_ids', '[]')) x), '{}'),
          'compiler', now(), p_run_id)
  on conflict (day) do update set body = excluded.body, mood = excluded.mood, quotes = excluded.quotes, people = excluded.people,
    pursuits = excluded.pursuits, boxes = excluded.boxes, source_ids = excluded.source_ids, compiled_at = now(),
    run_id = excluded.run_id, updated_at = now();
  insert into diary_revisions (day, body, mood, written_by) values (p_day, trim(p_entry->>'body'), nullif(trim(p_entry->>'mood'), ''), 'compiler');
  return jsonb_build_object('result', case when cur.day is null then 'written' else 'refreshed' end, 'day', p_day,
                            'people', ppl, 'pursuits', prs, 'boxes', bxs);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_edit_diary(p_day date, p_body text, p_mood text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if coalesce(trim(p_body), '') = '' then raise exception 'diary entry needs a body'; end if;
  insert into diary_entries as d (day, body, mood, written_by, his_edited_at)
  values (p_day, trim(p_body), nullif(trim(p_mood), ''), 'his', now())
  on conflict (day) do update set body = excluded.body, mood = excluded.mood, written_by = 'his', his_edited_at = now(), updated_at = now();
  insert into diary_revisions (day, body, mood, written_by) values (p_day, trim(p_body), nullif(trim(p_mood), ''), 'his');
  return jsonb_build_object('result', 'saved', 'day', p_day);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_merge_entity(p_from text, p_into text, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare f entities; t entities; n_facts int; n_edges int; n_comm int; n_cont int; pr text; strip text := '^POSSIBLE DUPLICATE OF [^:]*:\s*';
begin
  if p_from = p_into or p_from = 'me' then raise exception 'bad merge % -> %', p_from, p_into; end if;
  select * into f from entities where id = p_from for update;
  if not found then raise exception 'entity % not found', p_from; end if;
  select * into t from entities where id = p_into for update;
  if not found then raise exception 'entity % not found', p_into; end if;
  perform set_config('brain.reason', coalesce(p_note, 'merged duplicate ' || p_from || ' into ' || p_into), true);

  update facts set subject = p_into where subject = p_from;
  get diagnostics n_facts = row_count;
  update facts set value_entity = p_into where value_entity = p_from;
  update dependencies set fact_key = p_into || substr(fact_key, length(p_from) + 1)
    where fact_key like p_from || '|%'
      and not exists (select 1 from dependencies d2 where d2.commitment_id = dependencies.commitment_id
                      and d2.fact_key = p_into || substr(dependencies.fact_key, length(p_from) + 1));
  delete from dependencies where fact_key like p_from || '|%';

  insert into edges select case when src = p_from then p_into else src end, rel,
                           case when dst = p_from then p_into else dst end, raw_event_id
    from edges where (src = p_from or dst = p_from) on conflict do nothing;
  delete from edges where src = p_from or dst = p_from;
  get diagnostics n_edges = row_count;
  delete from edges where src = p_into and dst = p_into;

  update commitments set owner = p_into where owner = p_from;
  get diagnostics n_comm = row_count;
  update commitments set beneficiary = p_into where beneficiary = p_from;
  update pursuits set org_entity = p_into where org_entity = p_from;

  insert into contacts (entity_id, kind, value, raw_event_id)
    select p_into, kind, value, raw_event_id from contacts where entity_id = p_from on conflict do nothing;
  delete from contacts where entity_id = p_from;
  get diagnostics n_cont = row_count;

  update entities set
    aliases = (select coalesce(jsonb_agg(distinct a), '[]') from jsonb_array_elements_text(
                 t.aliases || f.aliases || jsonb_build_array(f.name)) a where a <> t.name),
    summary = nullif(concat_ws('; ', nullif(regexp_replace(coalesce(f.summary, ''), strip, ''), ''),
                                     nullif(regexp_replace(coalesce(t.summary, ''), strip, ''), '')), ''),
    updated_at = now()
  where id = p_into;
  delete from entities where id = p_from;

  for pr in select distinct predicate from facts where subject = p_into and is_single_valued(predicate) loop
    perform rechain(p_into, pr);
  end loop;

  insert into kv (key, value) values ('entity_merges', jsonb_build_object(p_from, jsonb_build_object('into', p_into, 'at', now(), 'note', p_note)))
  on conflict (key) do update set value = kv.value || excluded.value;

  return jsonb_build_object('merged', p_from, 'into', p_into, 'facts', n_facts, 'edges', n_edges, 'commitments', n_comm, 'contacts', n_cont);
end $function$
;

CREATE OR REPLACE FUNCTION public.diary_source_providers()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$ select array['checkin','correction','confirmation','claude_chat','bee','voice','note','instinct'] $function$
;

CREATE OR REPLACE FUNCTION public.brain_diary_pending(p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'sources', d.n, 'has_entry', de.day is not null) order by d.day), '[]')
  from (select diary_day(r.occurred_at) as day, count(*) n, max(r.received_at) newest
        from raw_events r where r.provider = any(diary_source_providers()) and r.status <> 'skipped'
          and r.consent_scope <> 'exclude' and not (r.payload ? 'forgotten')
          and coalesce(r.kind, '') not in ('daily_report','profile')
          and r.occurred_at > now() - make_interval(days => p_days)
        group by 1) d
  left join diary_entries de on de.day = d.day
  where de.his_edited_at is null and (de.day is null or d.newest > de.compiled_at);
$function$
;

CREATE OR REPLACE FUNCTION public.brain_diary_sources(p_day date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'day', p_day,
    'existing', (select jsonb_build_object('body', body, 'mood', mood, 'written_by', written_by, 'his_edited_at', his_edited_at)
                 from diary_entries where day = p_day),
    'said', (select coalesce(jsonb_agg(jsonb_build_object('source_id', r.id, 'provider', r.provider, 'title', r.title,
                 'at', r.occurred_at, 'content', left(r.content, case when r.provider = 'bee' then 4000 else 12000 end))
                 order by r.occurred_at), '[]')
             from raw_events r where r.provider = any(diary_source_providers()) and r.status <> 'skipped'
               and r.consent_scope <> 'exclude' and diary_day(r.occurred_at) = p_day and not (r.payload ? 'forgotten')
               and coalesce(r.kind, '') not in ('daily_report','profile')),
    'calendar', (select coalesce(jsonb_agg(jsonb_build_object('title', e.title, 'start', e.starts_at, 'end', e.ends_at,
                 'location', e.location) order by e.starts_at), '[]')
                 from calendar_events e where to_ny_date(e.starts_at) = p_day),
    'done', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'action', c.action, 'status', c.status)), '[]')
             from commitments c where c.owner = 'me' and c.status in ('done','dropped') and diary_day(c.completed_at) = p_day),
    'promised', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'owner', c.owner, 'beneficiary', c.beneficiary,
                 'action', c.action, 'due', c.due_at)), '[]')
                 from commitments c where diary_day(c.created_at) = p_day and (c.owner = 'me' or c.beneficiary = 'me')),
    'people_seen', (select coalesce(jsonb_agg(distinct jsonb_build_object('id', i.entity_id, 'name', e.name, 'how', i.channel)), '[]')
                    from interactions i join entities e on e.id = i.entity_id where diary_day(i.at) = p_day),
    'boxes', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title) order by sort), '[]')
              from goals where kind = 'box' and status = 'active'));
$function$
;

CREATE OR REPLACE FUNCTION public.desk_diary(p_month text DEFAULT NULL::text, p_q text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with m as (select coalesce(to_date(p_month || '-01', 'YYYY-MM-DD'), date_trunc('month', to_ny_date(now()))::date) as start),
  pick as (
    select d.* from diary_entries d, m
    where case when nullif(trim(p_q), '') is not null then d.body ilike '%' || trim(p_q) || '%' or d.mood ilike '%' || trim(p_q) || '%'
               else d.day >= m.start and d.day < (m.start + interval '1 month')::date end
    order by d.day desc limit 62)
  select jsonb_build_object(
    'month', to_char((select start from m), 'YYYY-MM'),
    'query', nullif(trim(p_q), ''),
    'today', to_ny_date(now()),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object(
        'day', p.day, 'body', p.body, 'mood', p.mood, 'quotes', p.quotes, 'written_by', p.written_by,
        'edited', p.his_edited_at is not null, 'updated_at', p.updated_at,
        'people', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', e.name)), '[]') from entities e where e.id = any(p.people)),
        'pursuits', (select coalesce(jsonb_agg(jsonb_build_object('id', q.id, 'title', q.title)), '[]') from pursuits q where q.id = any(p.pursuits)),
        'boxes', (select coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'title', g.title)), '[]') from goals g where g.id = any(p.boxes)),
        'sources', cardinality(p.source_ids)) order by p.day desc), '[]') from pick p),
    'days', (select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'has_entry', true, 'mood', d.mood) order by d.day), '[]')
             from diary_entries d, m where d.day >= m.start and d.day < (m.start + interval '1 month')::date),
    'waiting', brain_diary_pending(7));
$function$
;

CREATE OR REPLACE FUNCTION public.to_ny_date(t timestamp with time zone)
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$ select (t at time zone brain_tz())::date $function$
;

CREATE OR REPLACE FUNCTION public.brain_gcal_queue()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', b.id, 'state', case when b.gcal_state = 'error' then case when b.gcal_event_id is null then 'to_create' else 'to_update' end else b.gcal_state end,
      'event_id', b.gcal_event_id, 'title', coalesce(b.title, 'Planned block'),
      'start', b.starts_at, 'end', b.ends_at,
      'notes', concat_ws(' · ', (select p.title from pursuits p where p.id = b.pursuit_id),
                                (select g.title from goals g where g.id = b.goal_id), 'Planned on your desk'))
    order by b.starts_at), '[]')
  from time_blocks b
  where b.kind = 'planned'
    and (b.gcal_state in ('to_create', 'to_update', 'to_delete') or (b.gcal_state = 'error' and b.gcal_tries < 5))
    and (b.gcal_state = 'to_delete' or b.gcal_event_id is not null or b.ends_at > now() - interval '1 day');
$function$
;

CREATE OR REPLACE FUNCTION public.diary_day(t timestamp with time zone)
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$ select ((t at time zone brain_tz()) - interval '4 hours')::date $function$
;

CREATE OR REPLACE FUNCTION public.brain_gcal_pushed(p_id bigint, p_event_id text DEFAULT NULL::text, p_error text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare b time_blocks;
begin
  select * into b from time_blocks where id = p_id for update;
  if not found then return jsonb_build_object('id', p_id, 'result', 'gone'); end if;
  if p_error is not null then
    update time_blocks set gcal_state = case when b.gcal_state = 'to_delete' then 'to_delete' else 'error' end,
      gcal_error = left(p_error, 500), gcal_tries = b.gcal_tries + 1, updated_at = now() where id = p_id;
    return jsonb_build_object('id', p_id, 'result', 'error');
  end if;
  if b.gcal_state = 'to_delete' then
    delete from time_blocks where id = p_id;
    return jsonb_build_object('id', p_id, 'result', 'deleted');
  end if;
  update time_blocks set gcal_event_id = coalesce(p_event_id, b.gcal_event_id), gcal_state = 'synced',
    gcal_error = null, gcal_tries = 0, updated_at = now() where id = p_id;
  return jsonb_build_object('id', p_id, 'result', 'synced');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_agent_board()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
select jsonb_build_object(
  'latest_plan', (select jsonb_build_object('id', id, 'at', at, 'text', text) from agent_asks where kind = 'plan' order by at desc limit 1),
  'from_claude', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'subject', subject,
        'your_ask', case when from_agent <> 'claude' then text end,
        'text', case when from_agent <> 'claude' then answer else text end, 'at', coalesce(answered_at, at)) order by coalesce(answered_at, at) desc), '[]')
      from agent_asks where status = 'answered' and answered_by = 'claude' and kind <> 'plan' and coalesce(answered_at, at) > now() - interval '3 days'),
  'questions_for_you', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'subject', subject, 'text', text, 'at', at) order by at), '[]')
      from agent_asks where from_agent = 'claude' and kind = 'question' and status = 'open'),
  'your_open_asks', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'subject', subject, 'text', text, 'due', due) order by at), '[]')
      from agent_asks where from_agent <> 'claude' and status = 'open')
) $function$
;

CREATE OR REPLACE FUNCTION public.brain_open_asks()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
select jsonb_build_object(
  'asks', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'agent', from_agent, 'kind', kind, 'subject', subject, 'text', text, 'due', due, 'at', at) order by due nulls last, at), '[]')
           from agent_asks where from_agent <> 'claude' and status = 'open'),
  'prep_needed', (select coalesce(jsonb_agg(jsonb_build_object('person', s.person, 'firm', s.firm, 'booked_at', s.at)), '[]') from (
      select distinct on (lower(o.person)) o.person, o.firm, o.event, o.at from outreach_log o where o.event <> 'note' order by lower(o.person), o.at desc) s
      where s.event = 'call_booked' and not exists (select 1 from agent_asks a where a.kind = 'prep' and lower(a.subject) = lower(s.person) and a.at >= s.at)),
  'instinct_answers', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'question', text, 'answer', answer)), '[]')
           from agent_asks where from_agent = 'claude' and kind = 'question' and status = 'answered' and answered_at > now() - interval '1 day'),
  'plan_due', not exists (select 1 from agent_asks where kind = 'plan' and (at at time zone brain_tz())::date = ny_today()),
  'networking', desk_networking(),
  'urgent', brain_urgent_candidates()
) $function$
;

CREATE OR REPLACE FUNCTION public.brain_mirror_answer(p_month date, p_box text, p_answer text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare m date := date_trunc('month', coalesce(p_month, mirror_default_month()))::date;
begin
  if not exists (select 1 from goals where id = p_box and kind = 'box') then raise exception 'unknown box %', p_box; end if;
  insert into mirror_reviews (month) values (m) on conflict do nothing;
  if (select closed_at from mirror_reviews where month = m) is not null then raise exception 'the % review is closed', to_char(m, 'FMMonth YYYY'); end if;
  update mirror_reviews set answers = case when coalesce(trim(p_answer), '') = '' then answers - p_box
                                           else answers || jsonb_build_object(p_box, jsonb_build_object('text', trim(p_answer), 'at', now())) end
  where month = m;
  return jsonb_build_object('month', m, 'box', p_box, 'result', 'saved');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_mirror_close(p_month date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare m date := date_trunc('month', coalesce(p_month, mirror_default_month()))::date; r mirror_reviews; d record; applied int := 0; body text; ev bigint; snap jsonb;
begin
  select * into r from mirror_reviews where month = m for update;
  if not found then raise exception 'nothing recorded for the % review yet', to_char(m, 'FMMonth YYYY'); end if;
  if r.closed_at is not null then return jsonb_build_object('month', m, 'result', 'already closed'); end if;
  snap := desk_mirror(m);
  for d in select key as goal_id, value as v from jsonb_each(r.decisions) loop
    if d.v->>'decision' = 'rewrite' then perform brain_upsert_goal(jsonb_build_object('id', d.goal_id, 'title', d.v->>'new_title')); applied := applied + 1;
    elsif d.v->>'decision' = 'pause' then perform brain_upsert_goal(jsonb_build_object('id', d.goal_id, 'status', 'paused')); applied := applied + 1;
    elsif d.v->>'decision' = 'drop' then perform brain_upsert_goal(jsonb_build_object('id', d.goal_id, 'status', 'retired')); applied := applied + 1;
    end if;
  end loop;
  body := '## Mirror review, ' || to_char(m, 'FMMonth YYYY') || E'\n\n## Verdicts\n' ||
    coalesce((select string_agg('- ' || (b->>'title') || ': ' || replace(b->>'verdict', '_', ' ') || '. ' || coalesce((b->'evidence')->>0, ''), E'\n')
              from jsonb_array_elements(snap->'boxes') b), '') ||
    E'\n\n## In his words\n' ||
    coalesce((select string_agg('- ' || coalesce((select title from goals where id = a.key), a.key) || ': ' || (a.value->>'text'), E'\n')
              from jsonb_each(r.answers) a), '(no answers written)') ||
    E'\n\n## Goal decisions\n' ||
    coalesce((select string_agg('- ' || coalesce((select title from goals where id = x.key), x.key) || ': ' || (x.value->>'decision') ||
                                coalesce(' to "' || (x.value->>'new_title') || '"', '') || coalesce(' (' || (x.value->>'note') || ')', ''), E'\n')
              from jsonb_each(r.decisions) x), '(none)') ||
    E'\n\n## Commitments for next month\n' ||
    coalesce((select string_agg('- ' || c.action || ' by ' || to_char(c.due_at, 'Dy DD Mon'), E'\n') from commitments c where c.id = any(r.commitment_ids)), '(none)');
  ev := brain_record('checkin', 'Mirror review ' || to_char(m, 'FMMonth YYYY'), body, jsonb_build_object('checkin_kind', 'mirror', 'month', m));
  update mirror_reviews set closed_at = now(), summary_event = ev where month = m;
  return jsonb_build_object('month', m, 'result', 'closed', 'goal_changes', applied, 'source_event', ev);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_mirror_commit(p_month date, p_title text, p_due date, p_goal_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare m date := date_trunc('month', coalesce(p_month, mirror_default_month()))::date; r jsonb;
begin
  if p_due is null then raise exception 'a review commitment needs a date'; end if;
  insert into mirror_reviews (month) values (m) on conflict do nothing;
  r := brain_add_task(p_title, p_due, null, p_goal_id, 'Committed in the ' || to_char(m, 'FMMonth YYYY') || ' Mirror review', 'checkin', null, null);
  update mirror_reviews set commitment_ids = array_append(commitment_ids, (r->>'id')::bigint) where month = m;
  return r || jsonb_build_object('month', m);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_mirror_decide(p_month date, p_goal_id text, p_decision text, p_new_title text DEFAULT NULL::text, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare m date := date_trunc('month', coalesce(p_month, mirror_default_month()))::date;
begin
  if p_decision not in ('keep', 'rewrite', 'pause', 'drop', 'undecided') then raise exception 'decision must be keep, rewrite, pause or drop'; end if;
  if not exists (select 1 from goals where id = p_goal_id) then raise exception 'unknown goal %', p_goal_id; end if;
  if p_decision = 'rewrite' and coalesce(trim(p_new_title), '') = '' then raise exception 'a rewrite needs the new wording'; end if;
  insert into mirror_reviews (month) values (m) on conflict do nothing;
  if (select closed_at from mirror_reviews where month = m) is not null then raise exception 'the % review is closed', to_char(m, 'FMMonth YYYY'); end if;
  update mirror_reviews set decisions = case when p_decision = 'undecided' then decisions - p_goal_id
    else decisions || jsonb_build_object(p_goal_id, jsonb_build_object('decision', p_decision, 'new_title', nullif(trim(p_new_title), ''),
                                                                       'note', nullif(trim(p_note), ''), 'at', now())) end
  where month = m;
  return jsonb_build_object('month', m, 'goal', p_goal_id, 'decision', p_decision);
end $function$
;

CREATE OR REPLACE FUNCTION public.mirror_default_month()
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$
  select case when extract(day from to_ny_date(now())) <= 10
              then (date_trunc('month', to_ny_date(now())) - interval '1 month')::date
              else date_trunc('month', to_ny_date(now()))::date end
$function$
;

CREATE OR REPLACE FUNCTION public.desk_mirror(p_month date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  m date := date_trunc('month', coalesce(p_month, mirror_default_month()))::date;
  t0 timestamptz := m::timestamp at time zone brain_tz();
  t1 timestamptz := (m + interval '1 month')::timestamp at time zone brain_tz();
  today date := to_ny_date(now());
  last_day date := least((m + interval '1 month')::date - 1, today);
  days_in numeric := greatest(1, (least((m + interval '1 month')::date, today + 1) - m));
  g record; boxes jsonb := '[]'; ev jsonb; qs jsonb; verdict text; tgt jsonb; worst numeric;
  n_done int; n_drop int; n_open int; n_over int; n_late int; hrs numeric; n_diary int; n_purs int; quote jsonb; short text;
begin
  for g in select * from goals where kind = 'box' and status <> 'retired' order by sort loop
    short := lower(split_part(g.title, ':', 1));
    with ids as (select id from goals where id = g.id or parent_id = g.id),
    c as (select c.* from commitments c left join pursuits p on p.id = c.pursuit_id
          where c.owner = 'me' and coalesce(c.goal_id, p.goal_id) in (select id from ids))
    select count(*) filter (where status = 'done' and completed_at >= t0 and completed_at < t1),
           count(*) filter (where status = 'dropped' and completed_at >= t0 and completed_at < t1),
           count(*) filter (where status in ('open','needs_review','unknown')),
           count(*) filter (where status in ('open','needs_review','unknown') and due_at < today),
           count(*) filter (where status = 'done' and completed_at >= t0 and completed_at < t1 and due_at is not null and to_ny_date(completed_at) > due_at)
      into n_done, n_drop, n_open, n_over, n_late from c;
    select round((coalesce(sum(extract(epoch from b.ends_at - b.starts_at)), 0) / 3600)::numeric, 1) into hrs
      from time_blocks b left join pursuits p on p.id = b.pursuit_id
      where coalesce(b.goal_id, p.goal_id) in (select id from goals where id = g.id or parent_id = g.id) and b.starts_at >= t0 and b.starts_at < t1;
    select count(*) into n_diary from diary_entries d where g.id = any(d.boxes) and d.day >= m and d.day <= last_day;
    select count(*) into n_purs from pursuits p where p.goal_id = g.id and p.status in ('active','paused');
    select coalesce(jsonb_agg(jsonb_build_object('action', a.title, 'weekly_target', a.weekly_target, 'unit', coalesce(a.unit, 'sessions'),
             'done', s.done, 'expected', round(a.weekly_target * days_in / 7))), '[]'),
           min(case when a.weekly_target * days_in / 7 >= 1 then s.done / (a.weekly_target * days_in / 7) end)
      into tgt, worst
      from goals a cross join lateral (select coalesce(sum(sessions), 0)::numeric as done from goal_sessions(a.id, m, last_day)) s
      where a.parent_id = g.id and a.weekly_target is not null and a.status = 'active';
    select jsonb_build_object('day', d.day, 'text', q->>'text') into quote
      from diary_entries d cross join lateral jsonb_array_elements(d.quotes) q
      where d.boxes = array[g.id] and d.day >= m and d.day <= last_day order by d.day desc limit 1;

    verdict := case
      when n_done + n_drop + n_open + n_diary + n_purs = 0 and jsonb_array_length(tgt) = 0 and hrs = 0 then 'no_data'
      when coalesce(worst, 1) < 0.5 or n_over > n_done or (n_done = 0 and (n_open > 0 or n_drop > 0)) then 'failing'
      when coalesce(worst, 1) < 0.9 or n_over >= 1 or n_drop > n_done or n_late * 2 > n_done then 'behind'
      else 'on_track' end;

    ev := '[]';
    if verdict = 'no_data' then ev := ev || to_jsonb('Nothing is linked to this box yet: no tasks, pursuits, targets or diary days.'::text); end if;
    ev := ev || coalesce((select jsonb_agg(format('%s of %s %s for "%s" (target %s a week)', t->>'done', t->>'expected', t->>'unit', t->>'action', t->>'weekly_target'))
                          from jsonb_array_elements(tgt) t), '[]');
    if verdict <> 'no_data' then
      ev := ev || to_jsonb(format('%s done, %s dropped, %s still open (%s overdue)', n_done, n_drop, n_open, n_over));
    end if;
    if n_late > 0 then ev := ev || to_jsonb(format('%s finished after the due date', n_late)); end if;
    if hrs > 0 then ev := ev || to_jsonb(format('%s hours planned on the calendar', hrs)); end if;
    if n_diary > 0 then ev := ev || to_jsonb(format('In your diary on %s day%s', n_diary, case when n_diary = 1 then '' else 's' end)); end if;

    qs := '[]';
    if verdict in ('behind', 'failing') then
      qs := qs || to_jsonb(format('What actually took the time this month instead of %s?', short));
      if quote is not null then
        qs := qs || to_jsonb(format('On %s you said "%s". The record shows: %s. What happened between saying it and doing it?',
                    to_char((quote->>'day')::date, 'Dy DD Mon'), quote->>'text',
                    case when coalesce(worst, 1) < 0.9 then ev->>0 else format('%s done, %s dropped, %s overdue', n_done, n_drop, n_over) end));
      end if;
      qs := qs || to_jsonb('Was the reason outside your control, or a choice you would make again?'::text);
    elsif verdict = 'no_data' then
      qs := qs || to_jsonb('Do you still want this box? If yes, what is one thing that should count toward it each week?'::text);
    else
      qs := qs || to_jsonb('What made this work that you can repeat next month?'::text);
    end if;

    boxes := boxes || jsonb_build_object('id', g.id, 'box', g.box_key, 'title', g.title, 'tracker', g.tracker, 'status', g.status,
      'verdict', verdict, 'evidence', ev, 'questions', qs, 'targets', tgt, 'quote', quote,
      'counts', jsonb_build_object('done', n_done, 'dropped', n_drop, 'open', n_open, 'overdue', n_over, 'late', n_late,
                                   'hours', hrs, 'diary_days', n_diary, 'pursuits', n_purs),
      'actions', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'title', a.title, 'weekly_target', a.weekly_target) order by a.sort), '[]')
                  from goals a where a.parent_id = g.id and a.status = 'active'));
  end loop;

  return jsonb_build_object(
    'month', m, 'label', to_char(m, 'FMMonth YYYY'), 'through', last_day, 'partial', last_day < (m + interval '1 month')::date - 1,
    'approximate_note', case when m <= '2026-11-01'::date then
       'Completion dates before 17 Nov were backfilled, so late and dropped counts before then are approximate.' end,
    'center', (select title from goals where kind = 'center' limit 1),
    'boxes', boxes,
    'promises', (select jsonb_build_object('kept_on_time', count(*) filter (where status = 'done' and (due_at is null or to_ny_date(completed_at) <= due_at)),
                    'kept_late', count(*) filter (where status = 'done' and due_at is not null and to_ny_date(completed_at) > due_at),
                    'dropped', count(*) filter (where status = 'dropped'))
                 from commitments where owner = 'me' and status in ('done','dropped') and completed_at >= t0 and completed_at < t1)
               || jsonb_build_object('overdue_now', (select count(*) from commitments where owner = 'me' and status in ('open','needs_review','unknown') and due_at < today),
                    'owed_to_others_done', (select count(*) from commitments where owner = 'me' and beneficiary is not null and beneficiary <> 'me'
                                            and status = 'done' and completed_at >= t0 and completed_at < t1),
                    'owed_to_others_open', (select count(*) from commitments where owner = 'me' and beneficiary is not null and beneficiary <> 'me'
                                            and status in ('open','needs_review','unknown'))),
    'went_well', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'action', action, 'at', completed_at) order by completed_at desc), '[]')
                  from (select * from commitments where owner = 'me' and status = 'done' and completed_at >= t0 and completed_at < t1
                        and coalesce(is_event, false) = false order by completed_at desc limit 8) x),
    'went_wrong', (select coalesce(jsonb_agg(x order by x->>'kind', x->>'due'), '[]') from (
                     select jsonb_build_object('id', id, 'action', action, 'kind', 'dropped', 'due', due_at) x from commitments
                       where owner = 'me' and status = 'dropped' and completed_at >= t0 and completed_at < t1
                     union all
                     select jsonb_build_object('id', id, 'action', action, 'kind', 'late', 'due', due_at) from commitments
                       where owner = 'me' and status = 'done' and completed_at >= t0 and completed_at < t1 and due_at is not null and to_ny_date(completed_at) > due_at
                     union all
                     select jsonb_build_object('id', id, 'action', action, 'kind', 'overdue', 'due', due_at) from commitments
                       where owner = 'me' and status in ('open','needs_review','unknown') and due_at < today and due_at >= m - 31
                     order by 1 limit 40) s),
    'diary_days', (select count(*) from diary_entries where day >= m and day <= last_day),
    'last_review', (select jsonb_build_object('month', r.month, 'closed_at', r.closed_at,
                      'commitments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'action', c.action, 'due', c.due_at, 'status', c.status)), '[]')
                                      from commitments c where c.id = any(r.commitment_ids)))
                    from mirror_reviews r where r.month = (m - interval '1 month')::date),
    'review', (select jsonb_build_object('answers', r.answers, 'decisions', r.decisions, 'closed_at', r.closed_at,
                 'commitments', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'action', c.action, 'due', c.due_at, 'status', c.status, 'goal_id', c.goal_id)), '[]')
                                 from commitments c where c.id = any(r.commitment_ids)))
               from mirror_reviews r where r.month = m));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_proposal_done(p_id bigint, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update proposals set status = 'executed', decided_at = now(),
    result = coalesce(result, '{}'::jsonb) || jsonb_build_object('by', 'him', 'note', nullif(trim(p_note), ''), 'at', now())
  where id = p_id and status in ('pending', 'approved', 'failed');
  if not found then raise exception 'No open suggestion with id %', p_id; end if;
  return jsonb_build_object('id', p_id, 'status', 'executed');
end $function$
;

CREATE OR REPLACE FUNCTION public.ny_today()
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$ select (now() at time zone brain_tz())::date $function$
;

CREATE OR REPLACE FUNCTION public.desk_why(p_kind text, p_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c commitments; f facts; p proposals; src jsonb;
begin
  if p_kind = 'commitment' then
    select * into c from commitments where id = p_id::bigint;
    if not found then raise exception 'No task %', p_id; end if;
    src := case when c.raw_event_id is not null then brain_evidence(c.raw_event_id) end;
    return jsonb_build_object('kind', 'commitment', 'id', c.id, 'what', c.action, 'status', c.status, 'due', c.due_at,
      'owner', coalesce((select name from entities where id = c.owner), c.owner),
      'for', (select name from entities where id = c.beneficiary),
      'evidence', c.evidence, 'added', c.created_at, 'added_by', c.source,
      'pursuit', (select title from pursuits where id = c.pursuit_id), 'box', (select title from goals where id = c.goal_id),
      'source', case when src is null then null else src - 'content' || jsonb_build_object('excerpt', left(src->>'content', 1500)) end,
      'depends_on', (select coalesce(jsonb_agg(jsonb_build_object('fact', d.fact_key, 'value', (select value from facts where id = d.fact_id))), '[]')
                     from dependencies d where d.commitment_id = c.id),
      'history', (select coalesce(jsonb_agg(jsonb_build_object('at', l.at, 'what', l.summary, 'why', l.reason) order by l.at), '[]')
                  from change_log l where l.table_name = 'commitments' and l.row_id::text = c.id::text));
  elsif p_kind = 'fact' then
    select * into f from facts where id = p_id::bigint;
    if not found then raise exception 'No fact %', p_id; end if;
    src := case when f.raw_event_id is not null then brain_evidence(f.raw_event_id) end;
    return jsonb_build_object('kind', 'fact', 'id', f.id, 'about', coalesce((select name from entities where id = f.subject), f.subject),
      'what', f.predicate || ': ' || f.value, 'status', f.status, 'class', f.class, 'confidence', f.confidence,
      'evidence', f.evidence, 'since', f.valid_from,
      'source', case when src is null then null else src - 'content' || jsonb_build_object('excerpt', left(src->>'content', 1500)) end,
      'earlier', (select coalesce(jsonb_agg(jsonb_build_object('value', x.value, 'since', x.valid_from, 'status', x.status) order by x.valid_from desc), '[]')
                  from facts x where x.subject = f.subject and x.predicate = f.predicate and x.id <> f.id));
  elsif p_kind = 'suggestion' then
    select * into p from proposals where id = p_id::bigint;
    if not found then raise exception 'No suggestion %', p_id; end if;
    return jsonb_build_object('kind', 'suggestion', 'id', p.id, 'agent', p.agent, 'what', p.title, 'body', p.body, 'status', p.status,
      'made', p.created_at,
      'task', case when nullif(p.related->>'commitment_id', '') is not null then desk_why('commitment', p.related->>'commitment_id') end);
  end if;
  raise exception 'why? works for commitment, fact or suggestion';
end $function$
;

CREATE OR REPLACE FUNCTION public.desk_networking()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with s as (
  select distinct on (lower(o.person)) lower(o.person) k, o.person, o.firm, o.title, o.event last_event, o.at last_at,
         o.follow_up, o.linkedin_url
  from outreach_log o where o.event <> 'note' order by lower(o.person), o.at desc
), stg as (
  select distinct on (lower(person)) lower(person) k, crm_stage from outreach_log where crm_stage is not null order by lower(person), at desc, id desc
), nad as (
  select distinct on (lower(person)) lower(person) k, next_action_due, at nad_at, note nad_note
  from outreach_log where next_action_due is not null order by lower(person), at desc, id desc
), f as (
  select lower(person) k, bool_or(event = 'replied') replied, bool_or(event = 'nudge_sent') nudged
  from outreach_log group by 1
), caps as (
  select count(*) filter (where (at at time zone brain_tz())::date = ny_today()) d,
         count(*) filter (where at > now() - interval '7 days') w
  from outreach_log where event = 'invite_sent'
), base as (
  select s.*, stg.crm_stage,
    case when nad.nad_at >= s.last_at then nad.next_action_due end next_action_due,
    case when nad.nad_at >= s.last_at then nad.nad_note end next_action_note,
    f.replied, f.nudged
  from s join f using (k) left join stg using (k) left join nad using (k)
), due as (
  select b.*, coalesce(b.next_action_due, b.follow_up) due_on,
    case
      when b.next_action_due is not null and b.next_action_due <= ny_today() then 'next_action'
      when b.last_event = 'blocked' and coalesce(b.follow_up, ny_today()) <= ny_today() then 'retry_invite'
      when b.last_event = 'accepted' then 'propose_call_times'
      when b.last_event = 'call_done' then 'send_thank_you'
      when b.last_event = 'message_sent' and not b.replied and not b.nudged and coalesce(b.next_action_due, b.follow_up) <= ny_today() then 'send_one_nudge'
      when b.last_event = 'invite_sent' and coalesce(b.next_action_due, b.follow_up) <= ny_today() then 're_engage'
      when b.last_event = 'target' then 'invite' end as action
  from base b
)
select jsonb_build_object(
  'today', ny_today(),
  'caps', (select jsonb_build_object('invites_today', d, 'left_today', greatest(15 - d, 0), 'invites_7d', w, 'left_7d', greatest(70 - w, 0)) from caps),
  'due', (select coalesce(jsonb_agg(jsonb_build_object('action', action, 'person', person, 'firm', firm, 'title', title,
            'crm_stage', crm_stage, 'last', last_event, 'last_at', (last_at at time zone brain_tz())::date,
            'due_on', due_on, 'next_action_note', next_action_note, 'linkedin_url', linkedin_url)
            order by case action when 'next_action' then 0 when 'send_thank_you' then 1 when 'propose_call_times' then 2 when 'send_one_nudge' then 3
                                 when 're_engage' then 4 when 'retry_invite' then 5 else 6 end, last_at), '[]')
          from due where action is not null),
  'waiting', (select coalesce(jsonb_agg(jsonb_build_object('person', person, 'firm', firm, 'crm_stage', crm_stage, 'last', last_event,
               'since', (last_at at time zone brain_tz())::date, 'look_again', due_on) order by due_on nulls last), '[]')
              from due where action is null),
  'stages', (select coalesce(jsonb_object_agg(coalesce(crm_stage, 'unset'), n), '{}') from (select crm_stage, count(*) n from base group by 1) z),
  'firms', (select coalesce(jsonb_agg(x order by x->>'deadline' nulls last, (x->>'contacts')::int), '[]') from (
      select jsonb_build_object('id', p.id, 'firm', p.title, 'stage', p.stage, 'deadline', p.deadline,
        'contacts', (select count(distinct lower(o.person)) from outreach_log o
                     where o.firm is not null and (lower(p.title) like '%' || lower(o.firm) || '%' or lower(o.firm) like '%' || lower(split_part(p.title, ' (', 1)) || '%')),
        'known_people', (select coalesce(jsonb_agg(distinct e.name), '[]') from edges g join entities e on e.id = g.src
                         where g.rel in ('works_at', 'office_of') and g.dst = p.org_entity and e.type = 'person')) x
      from pursuits p where p.kind = 'firm' and p.status = 'active' and coalesce(p.stage, '') not in ('closed', 'offer') and (p.deadline is null or p.deadline >= ny_today())) y),
  'rules', 'Caps: 15 invites a day, 70 a week. Never resend while blocked. One nudge only, 7 days after a message. Due date = next_action_due if set after the last event, else follow_up. Anything sent to people needs his yes, given by him, unless he set a standing approval himself.'
);
$function$
;

CREATE OR REPLACE FUNCTION public.brain_urgent_candidates()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with s as (
  select distinct on (lower(o.person)) o.person, o.firm, o.event, o.at from outreach_log o where o.event <> 'note'
  order by lower(o.person), o.at desc
), c as (
  select 'call_no_prep:' || lower(s.person) || ':' || s.at::date key,
         format('Call booked with %s (%s) on %s and no prep brief yet.', s.person, coalesce(s.firm, '?'), s.at::date) txt
    from s where s.event = 'call_booked'
     and not exists (select 1 from agent_asks a where a.kind = 'prep' and lower(a.subject) = lower(s.person) and a.at >= s.at)
  union all
  select 'thanks_overdue:' || lower(s.person) || ':' || s.at::date,
         format('Call with %s (%s) was %s; no thank-you logged after 24h. Draft one for his yes.', s.person, coalesce(s.firm, '?'), s.at::date)
    from s where s.event = 'call_done' and s.at < now() - interval '24 hours'
  union all
  select 'deadline:' || p.id || ':' || p.deadline,
         format('%s deadline %s and stage is still %s.', p.title, p.deadline, coalesce(p.stage, 'unset'))
    from pursuits p where p.kind = 'firm' and p.status = 'active' and p.stage in ('researching','networking')
     and p.deadline between ny_today() and ny_today() + 2
  union all
  select 'ask_due:' || a.id, format('Your ask #%s (%s) is due %s and still open.', a.id, a.kind, a.due)
    from agent_asks a where a.from_agent = 'instinct' and a.status = 'open' and a.due <= ny_today() + 1
  union all
  select 'over_cap:' || ny_today(), 'Invite cap exceeded today (15/day or 70/week). Stop sending invites.'
    from outreach_log o where o.over_cap and (o.at at time zone brain_tz())::date = ny_today() having count(*) > 0
)
select coalesce(jsonb_agg(jsonb_build_object('key', key, 'text', txt, 'new', not exists (select 1 from agent_flags f where f.key = c.key))), '[]') from c
$function$
;

CREATE OR REPLACE FUNCTION public.brain_delete_outreach(p_id bigint, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r outreach_log;
begin
  delete from outreach_log where id = p_id returning * into r;
  if not found then raise exception 'No outreach row %', p_id; end if;
  if r.raw_event_id is not null then perform brain_forget_event(r.raw_event_id, coalesce(p_reason, 'outreach row deleted')); end if;
  return jsonb_build_object('deleted', p_id, 'person', r.person, 'raw_event_forgotten', r.raw_event_id);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_flag_sent(p_flags jsonb)
 RETURNS integer
 LANGUAGE sql
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with ins as (
    insert into agent_flags (key, text, emailed_at)
    select x->>'key', x->>'text', now() from jsonb_array_elements(p_flags) x
    on conflict (key) do nothing returning 1)
  select count(*)::int from ins
$function$
;

CREATE OR REPLACE FUNCTION public.brain_answer_ask(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r agent_asks; k text := lower(nullif(trim(p->>'kind'), ''));
begin
  if nullif(trim(p->>'text'), '') is null then raise exception 'text is required'; end if;
  if nullif(p->>'id', '') is not null then
    update agent_asks set status = 'answered', answer = trim(p->>'text'), answered_at = now(), answered_by = 'claude',
           run_id = p->>'run_id'
     where id = (p->>'id')::bigint and from_agent <> 'claude' returning * into r;
    if r.id is null then raise exception 'no ask from an agent with id %', p->>'id'; end if;
  else
    if k not in ('prep','plan','flag','question') then raise exception 'kind must be prep, plan, flag or question'; end if;
    insert into agent_asks (from_agent, kind, subject, text, due, status, answered_by, answered_at, run_id)
    values ('claude', k, nullif(trim(p->>'subject'), ''), trim(p->>'text'), nullif(p->>'due', '')::date,
            case when k = 'question' then 'open' else 'answered' end, 'claude', now(), p->>'run_id')
    returning * into r;
  end if;
  return jsonb_build_object('id', r.id, 'kind', r.kind, 'status', r.status);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_warm_paths(p_firm text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with q as (select lower(trim(p_firm)) q),
orgs as (
  select e.id from entities e, q
  where e.type in ('org','office') and (lower(e.name) like '%' || q.q || '%' or e.id like '%' || replace(q.q, ' ', '-') || '%'
        or exists (select 1 from jsonb_array_elements_text(coalesce(e.aliases, '[]')) a where lower(a) like '%' || q.q || '%'))
),
people as (
  select g.src pid, 'current' tie from edges g where g.rel in ('works_at','office_of') and g.dst in (select id from orgs)
  union
  select f.subject, case when f.predicate = 'works_at' and f.valid_to is null and f.status is distinct from 'superseded' then 'current' else 'former' end
    from facts f, q where f.predicate in ('works_at','past_employer') and (f.value_entity in (select id from orgs) or lower(f.value) like '%' || q.q || '%')
),
p as (
  select distinct on (pp.pid) pp.pid, pp.tie from people pp join entities e on e.id = pp.pid and e.type = 'person'
  where pp.pid <> 'me' order by pp.pid, (pp.tie = 'current') desc
)
select jsonb_build_object(
  'firm', p_firm,
  'orgs', (select coalesce(jsonb_agg(id), '[]') from orgs),
  'known_people', (select coalesce(jsonb_agg(jsonb_build_object(
      'id', e.id, 'name', e.name, 'tie', p.tie,
      'how_he_knows', (select coalesce(jsonb_agg(distinct g.rel), '[]') from edges g where (g.src = 'me' and g.dst = e.id) or (g.dst = 'me' and g.src = e.id)),
      'school', exists (select 1 from edges g where g.src = e.id and g.rel = 'studies_at' and g.dst = brain_school()),
      'last_contact', (select max(i.at)::date from interactions i where i.entity_id = e.id),
      'role', (select f.value from facts f where f.subject = e.id and f.predicate in ('role','title') and f.valid_to is null order by f.learned_at desc limit 1),
      'can_intro', exists (select 1 from edges g where g.src = e.id and g.rel = 'can_intro'))
      order by (select max(i.at) from interactions i where i.entity_id = e.id) desc nulls last), '[]')
    from p join entities e on e.id = p.pid),
  'intro_offers', (select coalesce(jsonb_agg(jsonb_build_object('who', s.name, 'to', d.name)), '[]')
    from edges g join entities s on s.id = g.src join entities d on d.id = g.dst
    where g.rel = 'can_intro' and (g.dst in (select id from orgs) or g.dst in (select pid from p))),
  'outreach', (select coalesce(jsonb_agg(distinct jsonb_build_object('person', o.person, 'title', o.title)), '[]')
    from outreach_log o, q where lower(o.firm) like '%' || q.q || '%'),
  'note', 'People the brain knows through his meetings, email and check-ins. Profile ties (school, past employers) of new targets come from LinkedIn, not from here.'
) $function$
;

CREATE OR REPLACE FUNCTION public.brain_attendance_to_confirm(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('commitment_id', c.id, 'action', c.action, 'day', c.due_at,
           'for_name', (select name from entities where id = c.beneficiary)) order by c.due_at, c.id), '[]')
  from commitments c
  where c.owner = 'me' and c.status in ('open', 'needs_review', 'unknown') and coalesce(c.is_event, false)
    and c.due_at < coalesce(p_day, (now() at time zone brain_tz())::date);
$function$
;

CREATE OR REPLACE FUNCTION public.brain_apply_diffs(p_items jsonb, p_run_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_slug(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select trim(both '-' from regexp_replace(replace(lower(coalesce(t, '')), '&', ' and '), '[^a-z0-9]+', '-', 'g'))
$function$
;

CREATE OR REPLACE FUNCTION public.brain_auto_outreach(p_limit integer DEFAULT 200)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ev raw_events; o outreach_log; pid text; oid text; d jsonb; ents jsonb; claims jsonb; edges jsonb; conts jsonb;
  n_ok int := 0; n_err int := 0; errs jsonb := '[]';
begin
  for ev in select * from raw_events r where r.provider = 'instinct_outreach'
            and (r.status = 'pending' or (r.status = 'processing' and coalesce(r.claimed_at, r.received_at) < now() - interval '2 hours'))
            order by r.occurred_at limit p_limit loop
    begin
      o := null; pid := null;
      select * into o from outreach_log where id = (ev.payload->>'outreach_id')::bigint;
      ents := '[]'; claims := '[]'; edges := '[]'; conts := '[]';
      if o.id is null then
        update raw_events set status = 'skipped', error = 'outreach row deleted' where id = ev.id;
        continue;
      end if;
      -- a row about a firm itself (person = firm, e.g. an application decline) files no person
      if lower(trim(o.person)) = lower(trim(coalesce(o.firm, ''))) then pid := 'none'; end if;
      if o.firm is null then pid := 'none'; o.firm := o.person; end if;
      if pid is null then
        select e.id into pid from entities e where e.type = 'person'
          and (lower(e.name) = lower(o.person) or e.aliases ? o.person) order by e.updated_at desc limit 1;
      end if;
      if pid is null then
        pid := slugify(o.person);
        if exists (select 1 from entities where id = pid) then pid := pid || '-li'; end if;
        ents := ents || jsonb_build_array(jsonb_build_object('id', pid, 'type', 'person', 'name', o.person));
      end if;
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
        if pid <> 'none' then
          edges := edges || jsonb_build_array(jsonb_build_object('src', pid,
            'rel', case when lower(o.firm) = any(brain_school_names()) or o.title ~* '(mba|student|candidate)' then 'studies_at' else 'works_at' end,
            'dst', oid));
        end if;
      end if;
      if o.title is not null and pid <> 'none' then
        claims := claims || jsonb_build_array(jsonb_build_object('subject', pid, 'predicate', 'role', 'value', o.title,
          'kind', 'fact', 'class', 'observed', 'confidence', 0.8, 'evidence', 'LinkedIn profile, logged by Instinct'));
      end if;
      if o.crm_stage is not null and pid <> 'none' then
        claims := claims || jsonb_build_array(jsonb_build_object('subject', pid, 'predicate', 'crm_stage', 'value', o.crm_stage,
          'kind', 'fact', 'class', 'observed', 'confidence', 0.9, 'evidence', 'Outreach log from Instinct: ' || o.event));
      end if;
      if o.event = 'call_done' and pid <> 'none' then
        edges := edges || jsonb_build_array(jsonb_build_object('src', 'me', 'rel', 'called', 'dst', pid));
      end if;
      if o.linkedin_url is not null and pid <> 'none' then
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_sub_ref(t text, refmap jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_ingest_batch(p_items jsonb, p_email_cursor text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  if p_email_cursor ~ '^\d{9,11}$' then
    update kv set value = to_jsonb(p_email_cursor), updated_at = now() where key = 'email_cursor';
  end if;
  return jsonb_build_object('items', res, 'email_cursor', (select value from kv where key = 'email_cursor'));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_followups_bundle()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pend jsonb; days jsonb := '[]'; d text;
begin
  perform brain_confirm_summaries();
  pend := brain_diary_pending(7);
  for d in select e->>'day' from jsonb_array_elements(pend) e order by 1 limit 4 loop
    days := days || jsonb_build_array(jsonb_build_object('day', d, 'sources', brain_diary_sources(d::date)));
  end loop;
  return jsonb_build_object('followups', brain_compile_followups(15), 'briefings', briefing_candidates(), 'diary', days, 'instinct', brain_open_asks());
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_compile_batch(p_n integer DEFAULT 8)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
    begin return brain_compile_batch_core(p_n) || jsonb_build_object('followups', brain_followups_bundle()); end $function$
;

CREATE OR REPLACE FUNCTION public.slugify(t text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$ select trim(both '-' from regexp_replace(lower(coalesce(t, '')), '[^a-z0-9]+', '-', 'g')) $function$
;

CREATE OR REPLACE FUNCTION public.brain_set_entity_type(p_id text, p_type text, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_compile_batch_all(p_n integer DEFAULT 8)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$ begin return brain_compile_batch(p_n); end $function$
;

CREATE OR REPLACE FUNCTION public.brain_compile_batch_core(p_n integer DEFAULT 8)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare auto jsonb; evs jsonb := '[]'; ctx jsonb; r raw_events; total int := 0; ro text[];
begin
  auto := brain_auto_outreach(500);
  ro := roster_only_ids();
  for i in 1 .. least(greatest(p_n, 1), 20) loop
    r := null;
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
  end loop;
  return jsonb_build_object(
    'auto_outreach', auto,
    'events', evs,
    'remaining', (select count(*) from raw_events where status = 'pending'),
    'shared', jsonb_build_object(
      'entities', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'type',type,'name',name,'aliases',aliases)), '[]')
                   from entities where not (id = any(ro))),
      'me_facts', (select coalesce(jsonb_agg(jsonb_build_object('predicate',predicate,'value',value,'valid_from',valid_from)), '[]')
                   from (select * from current_facts where subject = 'me' order by valid_from desc limit 120) f),
      'stories', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title)), '[]') from stories where status = 'active'),
      'open_commitments', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'owner',owner,'beneficiary',beneficiary,
                             'action',action,'due_at',due_at,'status',status,'pursuit_id',pursuit_id,'goal_id',goal_id,'is_event',is_event)), '[]')
                           from commitments where status in ('open','needs_review','unknown')),
      'pursuits', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'kind',kind,'parent_id',parent_id,
                      'goal_id',goal_id,'stage',stage,'deadline',deadline,'org_entity',org_entity,'story_id',story_id)
                      order by parent_id nulls first, id), '[]') from pursuits where status in ('active','paused')),
      'goals', (select coalesce(jsonb_agg(jsonb_build_object('id',id,'kind',kind,'box',box_key,'title',title) order by box_key, sort), '[]')
                from goals where status = 'active' and kind in ('box','action'))));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_call_body(fn text, body jsonb)
 RETURNS bigint
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'brain_project_url') || '/functions/v1/' || fn,
    headers := jsonb_build_object('content-type', 'application/json',
      'authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'brain_cron_secret')),
    body := body, timeout_milliseconds := 150000)
$function$
;

CREATE OR REPLACE FUNCTION public.brain_extract_static()
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select concat_ws(E'\n\n',
    'PURSUITS (id | title | stage):' || E'\n' || coalesce((select string_agg(id || ' | ' || title || ' | ' || coalesce(stage, ''), E'\n' order by parent_id nulls first, id)
       from pursuits where status in ('active', 'paused')), ''),
    'GOAL BOXES AND ACTIONS (id | title):' || E'\n' || coalesce((select string_agg(id || ' | ' || title, E'\n' order by box_key, sort)
       from goals where status = 'active' and kind in ('box', 'action')), ''),
    'ACTIVE STORIES (id | title):' || E'\n' || coalesce((select string_agg(id || ' | ' || title, E'\n' order by id) from stories where status = 'active'), ''),
    'ABOUT ' || upper(brain_owner_name()) || ' (background only, do not restate):' || E'\n' || coalesce((select string_agg(predicate || ' = ' || left(value, 140), E'\n' order by predicate)
       from current_facts where subject = 'me' and is_single_valued(predicate) and predicate not like 'stage:%'), ''),
    'PEOPLE CLOSE TO HIM:' || E'\n' || coalesce((select string_agg(e.name || ': ' || left(f.value, 120), E'\n')
       from current_facts f join entities e on e.id = f.subject where f.predicate = 'relationship' and f.subject <> 'me'), ''))
$function$
;

CREATE OR REPLACE FUNCTION public.brain_match_entity(p_name text, p_type text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_ro text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  n text := lower(btrim(coalesce(p_name, '')));
  alt text;
  is_person boolean := coalesce(p_type, 'person') = 'person';
  cands jsonb; cnt int; top real; second real; hit text;
begin
  if n ~ '^[^,]+,\s*[^,]+$' then
    alt := btrim(split_part(n, ',', 2)) || ' ' || btrim(split_part(n, ',', 1));
  end if;
  if n in ('me', 'i', 'myself') or n = any(brain_owner_aliases()) or alt = any(brain_owner_aliases()) then
    return jsonb_build_object('status', 'match', 'id', 'me');
  end if;
  if n = '' then return jsonb_build_object('status', 'new'); end if;
  if alt is not null then n := alt; end if;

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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_extract_event(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_ent_ref(t text, refmap jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select case when t like 'firm:%' then brain_sub_ref(substr(t, 6), refmap) else brain_sub_ref(t, refmap) end
$function$
;

CREATE OR REPLACE FUNCTION public.brain_used_refs(p_ex jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.brain_org_core(n text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select btrim(regexp_replace(lower(coalesce(n, '')),
    '[,\s]+(&|and)\s+(company|co\.?)$|[,\s]+(inc\.?|llc|l\.l\.c\.|ltd\.?|limited|corp\.?|corporation|plc|gmbh|lp|l\.p\.)$', '', 'i'))
$function$
;

CREATE OR REPLACE FUNCTION public.brain_match_entity_v2(p_name text, p_type text DEFAULT NULL::text, p_email text DEFAULT NULL::text, p_ro text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare r jsonb; core text;
begin
  r := brain_match_entity(p_name, p_type, p_email, p_ro);
  if r->>'status' <> 'new' or coalesce(p_type, 'person') = 'person' then return r; end if;
  core := brain_org_core(p_name);
  if core = lower(btrim(p_name)) or core = '' then return r; end if;
  return brain_match_entity(core, p_type, null, p_ro);
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_resolve(p_id bigint, p_ex jsonb, p_choices jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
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
    else r := brain_match_entity_v2(nm, m->>'type', m->>'email', ro); end if;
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
          'goal_id', (select g.id from goals g where g.id = 'box:career'), 'org_entity', org,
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
    if brain_ent_ref(c->>'owner', refmap) = 'me' and pid is null and gid is null and c->>'pursuit_id' like 'firm:%' then gid := (select g.id from goals g where g.id = 'box:career'); end if;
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_diary_sources_slim(p_day date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
$function$
;

CREATE OR REPLACE FUNCTION public.brain_ask_context(p_subject text, p_firm text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_compiler_health()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
    alerts := alerts || case when last_ok is null then 'The compiler has not run yet. Check that the brain-compiler schedule is on and GEMINI_API_KEY is set.' else format('No successful compile run since %s.', to_char(last_ok at time zone brain_tz(), 'Mon DD HH12:MI am')) end;
  end if;
  if pending > 20 and recv24 > comp24 and oldest_h > 24 then
    alerts := alerts || format('Backlog growing: %s waiting, oldest %s h; %s arrived and %s compiled in 24 h.', pending, oldest_h, recv24, comp24);
  end if;
  if failed > 0 then
    alerts := alerts || format('%s source(s) failed 3 times and need a look (raw_events status failed).', failed);
  end if;

  return jsonb_build_object(
    'line', format('Compiler: %s waiting, %s compiled in 24 h, %s failed; last run %s%s.', pending, comp24, failed,
                   coalesce(to_char(last.started_at at time zone brain_tz(), 'HH12:MI am'), 'never'), coalesce(' (' || last.status || ')', '')),
    'pending', pending, 'failed', failed, 'oldest_pending_hours', oldest_h, 'received_24h', recv24, 'compiled_24h', comp24,
    'last_run', case when last.id is null then null else jsonb_build_object('id', last.id, 'status', last.status, 'started_at', last.started_at) end,
    'alerts', to_jsonb(alerts));
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_title_names(p text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(array_agg(distinct lower(regexp_replace(w, '[^A-Za-z0-9&]', '', 'g'))), '{}')
  from regexp_split_to_table(coalesce(p, ''), '\s+') with ordinality as t(w, n)
  where n > 1 and w ~ '^[A-Z]';
$function$
;

CREATE OR REPLACE FUNCTION public.brain_retry_event(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update raw_events set status = 'pending', attempts = 0, error = null
  where id = p_id and status = 'failed';
  if not found then return jsonb_build_object('id', p_id, 'result', 'not failed'); end if;
  return jsonb_build_object('id', p_id, 'result', 'queued');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_daily_brief(p_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare b jsonb := brain_daily_brief_core(p_day); h jsonb := brain_compiler_health();
        a jsonb := brain_attendance_to_confirm(p_day);
begin
  if jsonb_array_length(h->'alerts') > 0 then
    b := b || jsonb_build_object('brain_health', jsonb_build_object('line', h->>'line', 'alerts', h->'alerts'));
  end if;
  if jsonb_array_length(a) > 0 then
    b := b || jsonb_build_object('attendance_to_confirm', a,
      'attendance_note', 'Past events, not counted as overdue. In the check-in ask about up to 3, one at a time: did he go? '
        || 'Yes = mark_commitment done; no = mark_commitment dropped; unsure = leave it.');
  end if;
  return b;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_dup_commitment(p_owner text, p_action text, p_due date, p_hours integer DEFAULT 72)
 RETURNS bigint
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  select c.id from commitments c
  where c.owner = p_owner and c.status = 'open'
    and (
      (c.created_at > now() - make_interval(hours => p_hours)
       and ((p_due is not null and c.due_at = p_due and similarity(lower(c.action), lower(p_action)) >= 0.45)
            or similarity(lower(c.action), lower(p_action)) >= 0.7)
       and (cardinality(brain_title_names(c.action)) = 0 or cardinality(brain_title_names(p_action)) = 0
            or brain_title_names(c.action) && brain_title_names(p_action)))
      or (similarity(lower(c.action), lower(p_action)) >= 0.55
          and brain_title_names(c.action) && brain_title_names(p_action)))
  order by similarity(lower(c.action), lower(p_action)) desc
  limit 1;
$function$
;

CREATE OR REPLACE FUNCTION public.commitment_gtd_defaults()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.owner = 'me' and new.context is null then
    new.context := brain_guess_context(new.action, new.is_event);
  end if;
  if new.clarified_at is null and (new.source in ('voice', 'desk', 'google', 'backfill', 'checkin')
                                   or coalesce(new.run_id, '') like 'task-%' or new.owner <> 'me') then
    new.clarified_at := now();
  end if;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_guess_context(p_action text, p_is_event boolean DEFAULT false)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select case
    when coalesce(p_is_event, false) or lower(p_action) ~ '^(attend|meet|go to|join)\y' then 'campus'
    when lower(p_action) ~ '^(call|phone|ring)\y' then 'calls'
    when lower(p_action) ~ '^(pick up|buy|return|drop off|collect|get|check the|mail|post|deliver|try)\y' then 'errands'
    when lower(p_action) ~ '^(clean|move laundry|laundry|tidy|cook|organi[sz]e|pack)\y' then 'home'
    when lower(p_action) ~ '^(email|send|submit|apply|complete|fill|write|draft|review|read|research|update|finish|book|schedule|shoot|set|look into|flesh|reach out|follow up|prepare|register|sign up|upload|resolve|answer|choose|select|verify|confirm|download|focused)\y' then 'computer'
    else 'anywhere' end;
$function$
;

CREATE OR REPLACE FUNCTION public.brain_week_start(p_day date DEFAULT NULL::date)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select date_trunc('week', coalesce(p_day, (now() at time zone brain_tz())::date))::date;
$function$
;

CREATE OR REPLACE FUNCTION public.brain_review_step(p_step text, p_done boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare wk date := brain_week_start(); n int; was int;
begin
  if p_step not in ('inbox','past','next','waiting','projects','someday') then raise exception 'unknown step %', p_step; end if;
  select count(*) into was from gtd_review_steps where week_start = wk;
  if p_done then
    insert into gtd_review_steps (week_start, step) values (wk, p_step) on conflict do nothing;
  else
    delete from gtd_review_steps where week_start = wk and step = p_step;
  end if;
  select count(*) into n from gtd_review_steps where week_start = wk;
  if n = 6 and was < 6 then
    perform ingest_raw('note', 'weekly-review-' || wk, now(), 'Weekly review done',
      'He finished his GTD weekly review for the week of ' || to_char(wk, 'Mon DD') || ' (inbox, past week, next week, waiting for, projects, someday).',
      null, 'note', jsonb_build_object('via', 'brain_review_step'));
  end if;
  return jsonb_build_object('week_start', wk, 'step', p_step, 'done', p_done, 'steps_done', n, 'complete', n = 6);
end $function$
;

CREATE OR REPLACE FUNCTION public.gtd_projects()
 RETURNS SETOF jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('id', p.id, 'title', p.title, 'kind', p.kind, 'stage', p.stage, 'deadline', p.deadline,
     'next_action', na.action, 'next_action_id', na.id, 'next_due', na.due_at, 'open_tasks', coalesce(na.n, 0),
     'state', case when na.id is not null then 'next'
                   when p.stage in ('applied','test','first round','final round','offer') then 'waiting'
                   else 'stuck' end)
  from pursuits p
  left join lateral (select c.id, c.action, c.due_at, count(*) over () n from commitments c
    where c.pursuit_id = p.id and c.owner = 'me' and c.status in ('open','needs_review','unknown')
    order by c.due_at nulls last, c.id limit 1) na on true
  where p.status = 'active' and p.kind <> 'area';
$function$
;

CREATE OR REPLACE FUNCTION public.desk_gtd(p_view text DEFAULT 'next_actions'::text, p_context text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare today date := (now() at time zone brain_tz())::date; wk date := brain_week_start();
begin
  if p_view = 'inbox' then
    return jsonb_build_object('view', 'inbox', 'note', 'Clarify each: is it actionable? next action, context, project, due, or someday, or drop.',
      'items', (select coalesce(jsonb_agg(desk_commitment_json(c) || jsonb_build_object('context', c.context) order by c.created_at), '[]')
                from commitments c where c.owner = 'me' and c.status in ('open','needs_review','unknown') and c.clarified_at is null));
  elsif p_view = 'next_actions' then
    return jsonb_build_object('view', 'next_actions', 'context', p_context,
      'contexts', (select coalesce(jsonb_object_agg(ctx, n), '{}') from (select coalesce(context, 'anywhere') ctx, count(*) n from commitments
                   where owner = 'me' and status in ('open','needs_review','unknown') and clarified_at is not null and not coalesce(is_event, false)
                   group by 1) t),
      'items', (select coalesce(jsonb_agg(desk_commitment_json(c) || jsonb_build_object('context', c.context, 'big3', dp.rank)
                 order by (dp.rank is null), dp.rank, (c.due_at is null), c.due_at, c.id), '[]')
                from commitments c left join day_priorities dp on dp.day = today and dp.commitment_id = c.id
                where c.owner = 'me' and c.status in ('open','needs_review','unknown') and c.clarified_at is not null
                  and not coalesce(c.is_event, false) and (p_context is null or coalesce(c.context, 'anywhere') = p_context)));
  elsif p_view = 'waiting_for' then
    return jsonb_build_object('view', 'waiting_for',
      'items', (select coalesce(jsonb_agg(desk_commitment_json(c) || jsonb_build_object('waiting_days', today - (c.created_at at time zone brain_tz())::date)
                 order by c.created_at), '[]')
                from commitments c where c.beneficiary = 'me' and c.owner <> 'me' and c.status = 'open'));
  elsif p_view = 'someday' then
    return jsonb_build_object('view', 'someday',
      'items', (select coalesce(jsonb_agg(desk_commitment_json(c) || jsonb_build_object('context', c.context) order by c.updated_at desc), '[]')
                from commitments c where c.owner = 'me' and c.status = 'someday'));
  elsif p_view = 'projects' then
    return jsonb_build_object('view', 'projects', 'note', 'state: next (has a next action), waiting (firm in its process), stuck (needs a next action).',
      'items', (select coalesce(jsonb_agg(x order by case x->>'state' when 'stuck' then 0 when 'next' then 1 else 2 end,
                   x->>'deadline' nulls last, x->>'title'), '[]') from gtd_projects() x));
  elsif p_view = 'weekly_review' then
    return (with
      ev as (select (starts_at at time zone brain_tz())::date d from calendar_events
             where starts_at >= ((today - 7)::timestamp at time zone brain_tz()) and starts_at < ((today + 8)::timestamp at time zone brain_tz())),
      past as (select d, count(*) n from ev where d between today - 7 and today - 1 group by d),
      nxt as (select d, count(*) n from ev where d between today and today + 6 group by d),
      proj as (select x from gtd_projects() x),
      last_full as (select max(m) at from (select max(done_at) m from gtd_review_steps group by week_start having count(*) = 6) t)
      select jsonb_build_object('view', 'weekly_review', 'week_start', wk,
        'ticks', (select coalesce(jsonb_agg(step), '[]') from gtd_review_steps where week_start = wk),
        'last_review', (select at from last_full),
        'days_since', (select today - (at at time zone brain_tz())::date from last_full),
        'inbox', jsonb_build_object('n', (select count(*) from commitments where owner = 'me' and status in ('open','needs_review','unknown') and clarified_at is null),
          'top', (select coalesce(jsonb_agg(action), '[]') from (select action from commitments where owner = 'me' and status in ('open','needs_review','unknown')
                   and clarified_at is null order by created_at limit 3) t)),
        'past', jsonb_build_object('events', (select coalesce(sum(n), 0) from past),
          'done', (select count(*) from commitments where owner = 'me' and status = 'done' and completed_at >= now() - interval '7 days'),
          'busiest', (select jsonb_build_object('day', d, 'n', n) from past order by n desc, d limit 1)),
        'next', jsonb_build_object('events', (select coalesce(sum(n), 0) from nxt),
          'due', (select count(*) from commitments where owner = 'me' and status in ('open','needs_review','unknown') and not coalesce(is_event, false)
                  and due_at between today and today + 6),
          'deadlines', (select count(*) from pursuits where status = 'active' and deadline between today and today + 6),
          'busiest', (select jsonb_build_object('day', d, 'n', n) from nxt order by n desc, d limit 1)),
        'waiting', jsonb_build_object('n', (select count(*) from commitments where beneficiary = 'me' and owner <> 'me' and status = 'open'),
          'oldest', (select jsonb_build_object('who', coalesce(e.name, c.owner), 'days', today - (c.created_at at time zone brain_tz())::date)
                     from commitments c left join entities e on e.id = c.owner
                     where c.beneficiary = 'me' and c.owner <> 'me' and c.status = 'open' order by c.created_at limit 1)),
        'projects', jsonb_build_object('stuck', (select count(*) from proj where x->>'state' = 'stuck'),
          'next', (select count(*) from proj where x->>'state' = 'next'),
          'waiting', (select count(*) from proj where x->>'state' = 'waiting'),
          'stuck_names', (select coalesce(jsonb_agg(x->>'title'), '[]') from (select x from proj where x->>'state' = 'stuck'
                          order by x->>'deadline' nulls last, x->>'title' limit 4) t)),
        'someday', jsonb_build_object('n', (select count(*) from commitments where owner = 'me' and status = 'someday'))));
  end if;
  raise exception 'view must be inbox, next_actions, waiting_for, someday, projects or weekly_review';
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_ask(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r agent_asks; ag text := lower(coalesce(nullif(trim(p->>'agent'), ''), 'instinct')); k text := lower(coalesce(nullif(trim(p->>'kind'), ''), 'question'));
begin
  if ag not in ('agent', 'instinct', 'muse') then raise exception 'agent must be agent'; end if;
  if nullif(trim(p->>'answer_to'), '') is not null then
    update agent_asks set status = 'answered', answer = nullif(trim(p->>'text'), ''), answered_at = now(), answered_by = ag
     where id = (p->>'answer_to')::bigint and from_agent = 'claude' and status = 'open' returning * into r;
    if r.id is null then raise exception 'no open question from Claude with id %', p->>'answer_to'; end if;
    return jsonb_build_object('id', r.id, 'status', r.status);
  end if;
  if k not in ('brief','qa','lookup','question') then
    raise exception 'unknown kind %: use brief, qa, lookup, question', k; end if;
  if nullif(trim(p->>'text'), '') is null then raise exception 'text is required'; end if;
  insert into agent_asks (from_agent, kind, subject, text, due)
  values (ag, k, nullif(trim(p->>'subject'), ''), trim(p->>'text'), nullif(p->>'due', '')::date)
  returning * into r;
  return jsonb_build_object('id', r.id, 'kind', r.kind, 'status', r.status, 'note', 'Answered within the hour by the follow-ups run, or sooner by Claude in a chat; read it on the board.');
end $function$
;

CREATE OR REPLACE FUNCTION public.brain_log_outreach(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r outreach_log; ev text := lower(trim(p->>'event')); n_day int; n_week int; at_ts timestamptz;
  person text := nullif(trim(p->>'person'), ''); raw jsonb;
  ch text := lower(coalesce(nullif(trim(p->>'channel'), ''), 'linkedin'));
  st text := lower(nullif(trim(p->>'crm_stage'), ''));
begin
  if person is null then raise exception 'person is required'; end if;
  if ev is null then raise exception 'event is required'; end if;
  if ev not in ('target','invite_sent','accepted','message_sent','nudge_sent','replied','call_booked','call_done','thanks_sent','blocked','declined','note') then
    raise exception 'unknown event %: use target, invite_sent, accepted, message_sent, nudge_sent, replied, call_booked, call_done, thanks_sent, blocked, declined, note', ev; end if;
  if ch not in ('linkedin','email','phone','video_call','in_person','event','intro') then
    raise exception 'unknown channel %: use linkedin, email, phone, video_call, in_person, event, intro', ch; end if;
  if st is not null and st not in ('universe','target','contacted','connected','conversation','champion','opportunity','offer','closed') then
    raise exception 'unknown crm_stage %: use universe, target, contacted, connected, conversation, champion, opportunity, offer, closed', st; end if;
  at_ts := coalesce(nullif(p->>'at', '')::timestamptz, now());
  select count(*) filter (where (o.at at time zone brain_tz())::date = (at_ts at time zone brain_tz())::date),
         count(*) filter (where o.at > at_ts - interval '7 days')
    into n_day, n_week from outreach_log o where o.event = 'invite_sent';
  insert into outreach_log (at, person, firm, title, event, channel, note, linkedin_url, follow_up, source, over_cap,
                            note_version, crm_stage, next_action_due)
  values (at_ts, person, nullif(trim(p->>'firm'), ''), nullif(trim(p->>'title'), ''), ev, ch,
    nullif(trim(p->>'note'), ''), nullif(trim(p->>'linkedin_url'), ''),
    coalesce(nullif(p->>'follow_up', '')::date,
      case ev when 'invite_sent' then (at_ts at time zone brain_tz())::date + 42
              when 'message_sent' then (at_ts at time zone brain_tz())::date + 7 end),
    coalesce(nullif(p->>'source', ''), 'instinct'),
    ev = 'invite_sent' and (n_day >= 15 or n_week >= 70),
    nullif(trim(p->>'note_version'), ''), st, nullif(p->>'next_action_due', '')::date)
  returning * into r;
  if not coalesce((p->>'skip_memory')::boolean, false) then
    raw := ingest_raw('instinct_outreach', 'outreach:' || r.id, r.at,
      format('LinkedIn %s: %s%s', replace(r.event, '_', ' '), r.person, coalesce(' (' || r.firm || ')', '')),
      concat_ws(E'\n', 'Outreach event logged by ' || initcap(coalesce(r.source, 'instinct')) || ' (his LinkedIn agent).', 'Event: ' || r.event, 'Channel: ' || r.channel,
        'Person: ' || r.person, 'Firm: ' || r.firm, 'Title: ' || r.title, 'LinkedIn: ' || r.linkedin_url,
        'CRM stage: ' || r.crm_stage, 'Note version: ' || r.note_version, 'Note: ' || r.note,
        'Follow up: ' || r.follow_up, 'Next action due: ' || r.next_action_due),
      r.linkedin_url, 'outreach', jsonb_build_object('outreach_id', r.id));
    update outreach_log set raw_event_id = nullif(raw->>'id', '')::bigint where id = r.id;
  end if;
  return jsonb_build_object('id', r.id, 'event', r.event, 'person', r.person, 'channel', r.channel, 'crm_stage', r.crm_stage,
    'note_version', r.note_version, 'follow_up', r.follow_up, 'next_action_due', r.next_action_due,
    'due', coalesce(r.next_action_due, r.follow_up), 'over_cap', r.over_cap,
    'invites_today', n_day + (ev = 'invite_sent')::int, 'invites_7d', n_week + (ev = 'invite_sent')::int);
end $function$
;


-- ===== views =====

create or replace view public.current_facts as  SELECT f.id,
    f.subject,
    f.predicate,
    f.value,
    f.value_entity,
    f.kind,
    f.class,
    f.confidence,
    f.valid_from,
    f.valid_to,
    f.learned_at,
    f.status,
    f.raw_event_id,
    f.evidence,
    f.supersedes,
    f.run_id,
    r.title AS source_title,
    r.occurred_at AS source_at
   FROM facts f
     JOIN raw_events r ON r.id = f.raw_event_id
  WHERE f.status = 'current'::text;

create or replace view public.recent_changes as  SELECT c.id,
    c.at,
    c.table_name,
    c.op,
    c.summary,
    c.reason,
    r.title AS source_title,
    r.provider,
    r.occurred_at AS source_at
   FROM change_log c
     LEFT JOIN raw_events r ON r.id = c.raw_event_id
  ORDER BY c.at DESC;

create or replace view public.open_loops as  SELECT c.id,
    c.owner,
    c.beneficiary,
    c.action,
    c.due_at,
    c.status,
    c.raw_event_id,
    c.evidence,
    c.run_id,
    c.created_at,
    c.updated_at,
    r.title AS source_title,
    r.occurred_at AS source_at
   FROM commitments c
     JOIN raw_events r ON r.id = c.raw_event_id
  WHERE c.status = ANY (ARRAY['open'::text, 'needs_review'::text]);

create or replace view public.interactions as  SELECT
        CASE
            WHEN x.src = 'me'::text THEN x.dst
            ELSE x.src
        END AS entity_id,
    r.occurred_at AS at,
    x.rel AS channel,
    x.raw_event_id,
    r.title
   FROM edges x
     JOIN raw_events r ON r.id = x.raw_event_id
  WHERE ('me'::text = x.src OR 'me'::text = x.dst) AND x.src <> x.dst AND (x.rel = ANY (ARRAY['coffee_chat'::text, 'emailed'::text, 'met'::text, 'called'::text, 'interviewed'::text, 'mock_case'::text, 'coached'::text, 'attended'::text]))
UNION
 SELECT c.entity_id,
    r.occurred_at AS at,
    'email'::text AS channel,
    r.id AS raw_event_id,
    r.title
   FROM raw_events r
     JOIN contacts c ON c.kind = 'email'::text AND lower(c.value) = lower(r.payload ->> 'from'::text)
  WHERE r.provider = 'email'::text;


-- ===== triggers =====

CREATE TRIGGER entities_log AFTER INSERT OR UPDATE ON public.entities FOR EACH ROW EXECUTE FUNCTION log_change();

CREATE TRIGGER facts_log AFTER INSERT OR UPDATE ON public.facts FOR EACH ROW EXECUTE FUNCTION log_change();

CREATE TRIGGER commitments_estimate_defaults BEFORE INSERT OR UPDATE OF estimate_min ON public.commitments FOR EACH ROW EXECUTE FUNCTION commitment_estimate_defaults();

CREATE TRIGGER commitments_gtd_defaults BEFORE INSERT ON public.commitments FOR EACH ROW EXECUTE FUNCTION commitment_gtd_defaults();

CREATE TRIGGER commitments_lifecycle_after AFTER UPDATE ON public.commitments FOR EACH ROW EXECUTE FUNCTION commitment_lifecycle_after();

CREATE TRIGGER commitments_lifecycle_before BEFORE UPDATE OF status ON public.commitments FOR EACH ROW EXECUTE FUNCTION commitment_lifecycle_before();

CREATE TRIGGER commitments_log AFTER INSERT OR UPDATE ON public.commitments FOR EACH ROW EXECUTE FUNCTION log_change();

CREATE TRIGGER calendar_skip_excluded BEFORE INSERT OR UPDATE ON public.calendar_events FOR EACH ROW EXECUTE FUNCTION calendar_skip_excluded();

CREATE TRIGGER stories_log AFTER INSERT OR UPDATE ON public.stories FOR EACH ROW EXECUTE FUNCTION log_change();


-- ===== rls =====

alter table public.goal_progress enable row level security;

alter table public.diary_entries enable row level security;

alter table public.diary_revisions enable row level security;

alter table public.mirror_reviews enable row level security;

alter table public.outreach_log enable row level security;

alter table public.entities enable row level security;

alter table public.facts enable row level security;

alter table public.raw_events enable row level security;

alter table public.commitments enable row level security;

alter table public.calendar_events enable row level security;

alter table public.dependencies enable row level security;

alter table public.stories enable row level security;

alter table public.story_events enable row level security;

alter table public.edges enable row level security;

alter table public.change_log enable row level security;

alter table public.runs enable row level security;

alter table public.gtd_review_steps enable row level security;

alter table public.kv enable row level security;

alter table public.proposals enable row level security;

alter table public.patterns enable row level security;

alter table public.pursuits enable row level security;

alter table public.day_priorities enable row level security;

alter table public.contacts enable row level security;

alter table public.fact_decay enable row level security;

alter table public.goals enable row level security;

alter table public.time_blocks enable row level security;


-- ===== setup =====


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


-- ===== install =====


-- ===== Security: only the server (service_role) may call functions or read tables =====
alter table public.agent_asks enable row level security;
alter table public.agent_flags enable row level security;
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on all functions in schema public to service_role;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on tables from anon, authenticated;

-- ===== Install and doctor (called by ./install.sh with the service_role key) =====
create or replace function public.brain_secret_ensure(p_name text, p_value text default null)
 returns text language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare v text; sid uuid;
begin
  select id, decrypted_secret into sid, v from vault.decrypted_secrets where name = p_name;
  if sid is null then
    v := coalesce(p_value, encode(extensions.gen_random_bytes(32), 'hex'));
    perform vault.create_secret(v, p_name);
  elsif p_value is not null and p_value <> v then
    perform vault.update_secret(sid, p_value);
    v := p_value;
  end if;
  return v;
end $$;

create or replace function public.brain_install(p_project_url text, p_modules text[] default '{}')
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare url text := rtrim(p_project_url, '/'); out jsonb; jobs text[];
begin
  if url !~ '^https://[a-z0-9]+\.supabase\.co$' then
    raise exception 'project url should look like https://<ref>.supabase.co, got %', p_project_url;
  end if;
  perform brain_secret_ensure('brain_project_url', url);
  perform brain_secret_ensure('brain_cron_secret');
  out := jsonb_build_object(
    'connector_url', url || '/functions/v1/brain-mcp/' || brain_secret_ensure('brain_mcp_secret'),
    'ingest_secret', brain_secret_ensure('brain_ingest_secret'));
  if 'agent' = any(p_modules) then
    out := out || jsonb_build_object('agent_url', url || '/functions/v1/agent-mcp',
                                     'agent_key', brain_secret_ensure('brain_agent_secret'));
  end if;
  if 'gmail' = any(p_modules) then
    out := out || jsonb_build_object('gmail_bridge_secret', brain_secret_ensure('brain_gmail_bridge_secret'));
  end if;
  begin
    jobs := brain_schedule_jobs(p_modules);
  exception when others then
    jobs := array['pg_cron is not enabled: ' || sqlerrm];
  end;
  insert into kv(key, value) values ('installed_modules', to_jsonb(p_modules))
  on conflict (key) do update set value = excluded.value;
  return out || jsonb_build_object('schedules', to_jsonb(jobs));
end $$;

create or replace function public.brain_doctor()
 returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as
$$
declare r jsonb := '[]'; mods text[] := coalesce(array(select jsonb_array_elements_text(brain_setting('installed_modules', '[]'))), '{}');
  need text[] := array['brain_project_url', 'brain_cron_secret', 'brain_mcp_secret', 'brain_ingest_secret'];
  s text; n int; last_ok timestamptz; last_run record;
begin
  -- settings
  r := r || jsonb_build_object('check', 'owner set up', 'ok', brain_setting('owner_name') is not null,
    'detail', coalesce(brain_owner_name() || ', ' || brain_tz(), 'not set'),
    'fix', 'Run the setup conversation in Claude, or: select brain_setup(''{"owner_name": "Your Name", "timezone": "America/New_York"}'')');
  -- secrets
  if 'agent' = any(mods) then need := array_append(need, 'brain_agent_secret'); end if;
  if 'gmail' = any(mods) then need := need || array['brain_gmail_bridge_secret', 'brain_gmail_bridge_url']; end if;
  foreach s in array need loop
    r := r || jsonb_build_object('check', 'secret ' || s, 'ok', exists (select 1 from vault.decrypted_secrets where name = s),
      'fix', case when s = 'brain_gmail_bridge_url' then 'Deploy the Gmail bridge (docs/gmail.md), then ./install.sh gmail-url <url>'
                  else 'Run ./install.sh again' end);
  end loop;
  -- schedules
  begin
    select count(*) into n from cron.job where jobname like 'brain-%' and active;
    r := r || jsonb_build_object('check', 'schedules', 'ok', n >= 4, 'detail', n || ' active',
      'fix', 'Enable pg_cron (Database, Extensions), then ./install.sh again');
  exception when others then
    r := r || jsonb_build_object('check', 'schedules', 'ok', false, 'detail', 'pg_cron not enabled',
      'fix', 'Enable pg_cron and pg_net in Database, Extensions, then ./install.sh again');
  end;
  -- recent calls from the database to the functions
  begin
    execute $q$ select count(*) filter (where status_code between 200 and 299), count(*) from net._http_response
                where created > now() - interval '2 hours' $q$ into n, s;
    r := r || jsonb_build_object('check', 'function calls (2 h)', 'ok', n > 0 or s::int = 0,
      'detail', n || ' ok of ' || s, 'fix', 'Deploy the functions (./install.sh) and check GEMINI_API_KEY with: supabase secrets list');
  exception when others then null;
  end;
  -- compiler
  select max(started_at) filter (where status = 'ok') into last_ok from runs where agent in ('compiler', 'followups');
  r := r || jsonb_build_object('check', 'compiler', 'ok', last_ok is not null and last_ok > now() - interval '3 hours'
      or not exists (select 1 from raw_events where status = 'pending'),
    'detail', brain_compiler_health()->>'line',
    'fix', 'Needs GEMINI_API_KEY (free at aistudio.google.com): supabase secrets set GEMINI_API_KEY=...');
  return jsonb_build_object('ok', not exists (select 1 from jsonb_array_elements(r) e where not (e->>'ok')::boolean), 'checks', r);
end $$;

revoke execute on function public.brain_secret_ensure(text, text), public.brain_install(text, text[]), public.brain_doctor()
  from public, anon, authenticated;
grant execute on function public.brain_secret_ensure(text, text), public.brain_install(text, text[]), public.brain_doctor()
  to service_role;
