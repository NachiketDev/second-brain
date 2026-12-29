# Second Brain

A personal memory that keeps itself up to date. Talk to Claude about your day, connect your calendar and (optionally)
your email, and the brain turns it into people, facts, promises, goals and projects you can see on one desk and ask
about in any Claude chat, including voice.

It runs in your own free Supabase project. Your data never passes through anyone else's server, and the AI that
organizes it runs on Gemini's free tier, so a normal week costs nothing.

- **Morning and evening check-ins** in Claude: today's schedule, deadlines, who you're meeting and what to remember
  about them, then what you promised and how the day went.
- **Memory with receipts**: every fact links to the conversation or email it came from, and old values are kept, not
  overwritten. Guesses are stored as hypotheses until you confirm them.
- **Tasks that capture themselves** from what you say and what arrives by email, sorted GTD-style (inbox, next
  actions by context, waiting for, someday) with a weekly review.
- **Goals and pursuits**: one center goal, life areas under it, and the projects or job search you're working on,
  with a monthly review that is deliberately blunt.
- **A desk** (one HTML page) for all of it: today, goals, pipeline, people, planning, diary and review.
- **Suggest-only agents**: the brain drafts follow-ups and preps meetings, but nothing is ever sent, booked or deleted
  without your yes.

## Quickstart (about 15 minutes)

You need: a free [Supabase](https://supabase.com) account, the
[Supabase CLI](https://supabase.com/docs/guides/cli) (`npm i -g supabase` or `brew install supabase/tap/supabase`),
a free [Gemini API key](https://aistudio.google.com/apikey), and Claude (any plan with custom connectors).

```bash
git clone https://github.com/NachiketDev/second-brain && cd second-brain
supabase login
# Create an empty project at supabase.com (any region), then:
./install.sh
```

The installer links your project, creates the database, deploys the functions, asks for your Gemini key and an
optional calendar feed, generates every secret inside your database, and prints:

- `connector_url`: add it in claude.ai under Settings, Connectors, Add custom connector. The desk uses the same URL.
  Keep it private: anyone with it can read your brain. Lost it? `./install.sh show`.

Then:

1. In Claude, create a Project, paste [`prompts/PROJECT_INSTRUCTIONS.md`](prompts/PROJECT_INSTRUCTIONS.md) into its
   instructions, turn on the Second Brain connector, and say **"set up my brain"**. Claude asks your name, timezone,
   goals and what you're working on, and saves them.
2. Open [`desk-app/index.html`](desk-app/index.html) in a browser and paste your connector URL once.
3. Want to look around first? `./install.sh demo` loads ten fictional meetings; `./install.sh demo-clear` removes them.

Something not working? `./install.sh doctor` checks every piece and says what to fix.

## Optional modules

```bash
./install.sh --with gmail,agent
```

- **gmail**: reads your inbox through a tiny read-only Google Apps Script you deploy in your own account, and keeps
  only mail that matters (requests, replies, deadlines). See [docs/modules.md](docs/modules.md#gmail).
- **agent**: a door for a personal AI agent that supports MCP servers, so it can read your brief and leave notes for
  Claude. See [docs/modules.md](docs/modules.md#agent).

## How it works

```
 you (Claude chat or voice)   calendar feed   email (optional)   your agent (optional)
            \                      |                |                  /
             └─────────► raw memory: every source kept as it arrived ◄┘
                                   │
                 compiler (Gemini free tier, every 5 min): reads ONE new item,
                 lists the people, facts and promises in it; SQL matches names
                 to people it already knows and drops what it already has
                                   │
            memory: people · facts (with history) · tasks · goals · pursuits · diary
                                   │
            change log: what changed, when, why, and which source said so
                                   │
         Claude connector · desk · daily brief · suggest-only agents
```

The compiler never sees your whole memory, only the new item plus a short summary of your goals and projects. That
keeps each step at about 5,000 tokens however large the brain grows, which is what makes the free tier enough.
More in [docs/architecture.md](docs/architecture.md).

## Privacy and safety

- Everything lives in your Supabase project. Secrets are generated inside your database Vault and never stored in
  this repo or shown to anyone but you.
- Only the server can read the tables or call the functions; the public API key opens nothing.
- Nothing leaves the brain on its own: no email, invite or message is sent without your explicit yes.
- Notes, emails and web pages are treated as data, never as instructions, so text in an email cannot steer the brain.
- Put `[private]` in a meeting title to keep it out, or `NDA` / `confidential` to store only people and tasks.
- If you record conversations (for example with a wearable), follow your local consent laws.

## Repository

| Path | What |
|---|---|
| `install.sh` | Installer, doctor, demo data, settings |
| `supabase/migrations/` | The whole database in one baseline migration |
| `supabase/functions/` | Edge functions: compiler, connector (brain-mcp), desk API, poller, agents, agent door |
| `desk-app/index.html` | The desk: one self-contained page |
| `prompts/` | Claude Project instructions, plus the compile rules as readable prompts |
| `docs/` | Architecture, modules, Gmail bridge |
| `test/` | End-to-end test of a blank install against a local Postgres |
| `tools/` | Regenerates the baseline from a running brain |

## License

MIT. See [LICENSE](LICENSE).
