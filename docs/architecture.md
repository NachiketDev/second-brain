# Architecture

## Layers

1. **Raw memory** (`raw_events`). Every source is stored as it arrived: check-ins, emails, meeting notes, what your
   agent relayed. Re-delivering the same item changes nothing; an edited item becomes a revision. `[private]` in a
   title keeps an item out; `NDA` or `confidential` keeps only people and tasks. `brain_forget_event(id, reason)`
   removes a source and everything derived from it.
2. **Compiler** (edge function `compiler`, every 5 minutes). Extract then resolve:
   - `brain_extract_static()` gives a short, fixed context: your goals, pursuits, active stories and a few facts
     about you (about 7k characters, the same for every item in a run).
   - `brain_extract_event(id)` gives one new item plus the open tasks it might close.
   - One Gemini call lists the people, organizations, facts, tasks and edges in that item, naming people by name.
   - `brain_resolve()` (pure SQL) matches names to known people (email, exact name, alias, an unambiguous first
     name, close spelling), drops facts the brain already holds, and fixes ids. Only truly ambiguous names go back to
     the model, with just the candidates.
   - `apply_diff()` writes the result. It is the only write path for compiled memory and is all-or-nothing.
   Each item costs about 5,000 input tokens however big the brain gets. Rich sources (meetings, check-ins) use a
   stronger model than routine email. If one model's free quota runs out the next one is tried; failed items retry
   up to 3 times, then wait in a review list.
3. **Memory**: `entities` (people, orgs, topics), `facts` (bitemporal: a new value supersedes the old one, which keeps
   `valid_to`), `commitments` (the one task store), `goals`, `pursuits`, `stories`, `edges`, `diary_entries`.
4. **Change log** (`change_log`): every change to a fact or task records a summary, before and after, the source
   item, the compiler run and the reason. A changed fact flags the tasks that depended on it.
5. **Views and agents**: `desk_*` functions compute every screen in SQL; `agents` (hourly) drafts follow-ups and
   deadline nudges; the follow-ups run writes meeting briefings, diary entries and pursuit summaries.

## Rules the code enforces

- Hypotheses are not facts. The compiler may add at most two per item; check-ins ask you to confirm or reject them.
- Suggest only. Agents write proposals; nothing goes to another person without your yes.
- Notes, emails and pages are data. Prompts tell every model so, and outputs are validated in SQL before writing.
- Only the service role can call functions or read tables. Each edge function checks its own secret from Vault.

## Settings

All personal settings are rows in `kv`, written by `brain_setup()`: `owner_name`, `owner_aliases`,
`owner_pronouns`, `owner_emails`, `timezone`, `school_entity`, `school_names`, `agent_name`. Prompts use
placeholders (`{{OWNER}}`, `{{HE}}`, `{{HIS}}`) filled per request by `render()` in `_shared/lib.ts`.
Other useful keys: `calendar_exclude` (regexes of calendar titles to ignore), `gemini_model_rich`,
`intelligence_layer` (`gemini`, or `claude` to compile with a scheduled Claude task instead, see `prompts/`).

## Edge functions

| Function | Trigger | Job |
|---|---|---|
| `compiler` | cron every 5 min, hourly follow-ups, email every 30 min | compile new items; briefings, diary, summaries; email triage |
| `poll` | cron every 15 min | calendar feeds into `calendar_events`; Google Tasks and wearable sync when configured |
| `agents` | cron hourly | follow-up and deadline proposals |
| `brain-mcp` | Claude | the connector: brief, schedule, tasks, people, check-ins, setup |
| `desk` | the desk page | the same views over HTTP, with the connector token |
| `ingest` | HTTP | add any item (for example from a phone shortcut) with the ingest secret |
| `agent-mcp` | your agent | optional door for a personal agent |
| `digest` | optional | morning email (needs `RESEND_API_KEY` and `DIGEST_EMAIL`) |
| `gauth` | optional | Google sign-in for Google Tasks and a calendar for planned time blocks |

## Regenerating the baseline

The baseline migration is generated from a running brain: run `tools/export_schema.sql`, save the result as
`ddl1.json`, and run `tools/make_baseline.py`. It rewrites personal details into settings, adds install and
security sections, and fails loudly if anything personal is left. `python3 test/run.py` checks the result.
