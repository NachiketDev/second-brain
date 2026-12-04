-- 4 Dec, after the first gemini-v2 run: Gemini claimed 8 events, never called apply_diffs, and still reported
-- "8 events compiled". So: wrapup also takes the diffs (p.diffs), writes the run note from what the database did
-- ("db: ... | model: ..."), marks the run 'partial' when anything was left, and puts claimed-but-unapplied events
-- back in the queue. compile_batch also returns the follow-up inputs (brain_followups_bundle) so a run is 6 calls.

create or replace function brain_release_claims(p_since timestamptz) returns jsonb
language plpgsql set search_path = public, pg_temp as $$
declare ids bigint[];
begin
  with r as (
    update raw_events set status = 'pending', claimed_at = null
    where status = 'processing' and claimed_at >= p_since
    returning id)
  select array_agg(id order by id) into ids from r;
  return to_jsonb(coalesce(ids, '{}'));
end $$;

-- brain_compile_batch_core = the 20261204030000 brain_compile_batch body, renamed live.
-- brain_compile_batch(n) = brain_compile_batch_core(n) || {followups: brain_followups_bundle()}.
-- brain_wrapup(p, run): see live definition (pg_get_functiondef); adds p.diffs via brain_apply_diffs,
-- brain_release_claims(run started_at), server-written note and 'partial' status.
