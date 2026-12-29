# Tests

`test/run.py` applies the baseline migration to a blank local Postgres, with small stand-ins for Supabase's
Vault, pg_cron and pg_net, then runs `test/e2e.sql`: install, setup, goals, pursuits, the demo data, every desk
screen and demo-clear. No Supabase account is needed.

```bash
# Postgres 16 on a local socket (any way you like), for example:
initdb -D /tmp/pg -U postgres -A trust && pg_ctl -D /tmp/pg -o "-p 5499 -k /tmp" start
pip install psycopg2-binary
python3 test/run.py
```

Edge functions are type-checked with `deno check supabase/functions/*/index.ts`.
