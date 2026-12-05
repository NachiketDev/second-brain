-- Gemini API compiler (5 Dec). Edge fn `compiler` compiles the queue with the Gemini API (key: edge secret
-- GEMINI_API_KEY, free tier for now), every 5 minutes, only while kv intelligence_layer = 'gemini'.
select cron.schedule('brain-compiler', '*/5 * * * *', $$ select brain_call('compiler') $$);
-- brain_compile_batch_core: me_facts trimmed to the 120 most recent (live patch) to cut prompt size.
