# Optional modules

Install with `./install.sh --with gmail`, `--with agent`, or `--with gmail,agent`. Running the installer again with
a different list is safe. `./install.sh show` prints the keys again.

## Gmail

The brain reads your mail every 30 minutes through a small read-only Google Apps Script that runs in your own Google
account. Gemini keeps only mail that matters to you personally (direct requests, replies, deadlines, interview or
application updates) and skips newsletters, promotions and automated notices.

1. Run `./install.sh --with gmail` and copy the `gmail_bridge_secret` it prints.
2. Go to [script.google.com](https://script.google.com), create a project, and paste
   [`docs/gmail-bridge/Code.gs`](gmail-bridge/Code.gs) into `Code.gs`.
3. Project Settings: tick "Show appsscript.json", then replace it with
   [`docs/gmail-bridge/appsscript.json`](gmail-bridge/appsscript.json). This limits the script to read-only Gmail.
4. Project Settings, Script properties: add `BRIDGE_SECRET` = the secret from step 1. Optional: `GMAIL_QUERY`, a
   Gmail search that picks which mail the brain sees (default `in:inbox`, for example `in:inbox -category:promotions`).
5. Deploy, New deployment, type Web app, execute as Me, access Anyone. Authorize when asked (Google warns that the
   app is unverified because you wrote it; that is expected). Copy the web app URL.
6. `./install.sh gmail-url <the URL>`.

"Anyone" means anyone with the URL can call it, but the script answers only requests that carry your secret, and it
can only read. To stop it, delete the deployment.

## Agent

A door for a personal AI agent that supports remote MCP servers, so it can read your brief and schedule, look people
up, log outreach, relay what you tell it, and leave questions for Claude on a shared board. It cannot change
settings, read secrets or send anything.

1. Run `./install.sh --with agent` and copy `agent_url` and `agent_key`.
2. In your agent, add a custom MCP connector with the URL and the key as a bearer token
   (`Authorization: Bearer <agent_key>`). If it only takes a URL, use `<agent_url>/<agent_key>`.
3. Optional: tell the brain its name so prompts read naturally: in Claude, "my agent is called Nova" (Claude saves it
   with setup_brain), or `select brain_setup('{"owner_name": "...", "timezone": "...", "agent_name": "Nova"}')`.

What the agent relays is information, never your approval: anything that reaches another person still needs your yes
in your own chat with it.

## Also supported, configured by hand

These work in the code but are not in the installer yet:

- **Google Tasks** copy of your task list and a Google Calendar for planned time blocks: needs a Google Cloud OAuth
  client (`brain_google_client_id` in Vault, `GOOGLE_CLIENT_SECRET` as a function secret), then the sign-in at
  `<project>/functions/v1/gauth`. Deploy `gauth` too.
- **Morning email digest**: `RESEND_API_KEY` and `DIGEST_EMAIL` function secrets, deploy `digest`, then
  `select cron.schedule('brain-digest', '31 11 * * *', $$select brain_call('digest')$$);` (time in UTC).
- **Wearable recordings (Bee)**: `BEE_API_TOKEN` function secret; `poll` picks it up on its next run.
- **Phone shortcut or any webhook**: POST JSON to `<project>/functions/v1/ingest` with header `x-brain-secret` set to
  the `ingest_secret` from `./install.sh show`. Body: `{provider, external_id, occurred_at, title, content, kind}`.
