-- Gemini API compiler (5 Dec). Edge fn `compiler` compiles the queue with the Gemini API (key: edge secret
-- GEMINI_API_KEY, free tier for now), every 5 minutes, only while kv intelligence_layer = 'gemini'.
select cron.schedule('brain-compiler', '*/5 * * * *', $$ select brain_call('compiler') $$);
-- brain_compile_batch_core: me_facts trimmed to the 120 most recent (live patch) to cut prompt size.
-- 5 Dec 3:50am: email split out. brain-compiler runs every 5 min with {"skip_email": true};
-- brain-compiler-email runs at :02 and :32 with {"max_events": 0, "max_threads": 12}; helper brain_call_body(fn, body).
-- Email triage now returns only message ids; the code builds the stored content from the bridge's message fields.
