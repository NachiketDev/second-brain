"""Load a DDL bundle into a fresh local Postgres with Supabase stubs; report failures."""
import json, sys, psycopg2

STUBS = """
create schema extensions;
create extension if not exists pg_trgm schema extensions;
create extension if not exists pgcrypto schema extensions;
create extension if not exists "uuid-ossp" schema extensions;
alter database test set search_path = public, extensions;
set search_path = public, extensions;
create schema vault;
create table vault.secrets (id uuid primary key default gen_random_uuid(), name text unique, secret text, description text);
create view vault.decrypted_secrets as select id, name, secret as decrypted_secret, description from vault.secrets;
create function vault.create_secret(new_secret text, new_name text default null, new_description text default '') returns uuid
  language sql as $$ insert into vault.secrets(name, secret, description) values (new_name, new_secret, new_description) returning id $$;
create function vault.update_secret(secret_id uuid, new_secret text default null, new_name text default null, new_description text default null) returns void
  language sql as $$ update vault.secrets set secret = coalesce(new_secret, secret) where id = secret_id $$;
create schema cron;
create table cron.job (jobid bigserial primary key, jobname text unique, schedule text, command text, active boolean default true);
create function cron.schedule(job_name text, schedule text, command text) returns bigint language sql as
  $$ insert into cron.job(jobname, schedule, command) values (job_name, schedule, command)
     on conflict (jobname) do update set schedule = excluded.schedule, command = excluded.command returning jobid $$;
create function cron.unschedule(job_name text) returns boolean language sql as $$ delete from cron.job where jobname = job_name returning true $$;
create schema net;
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint language sql as $$ select 1::bigint $$;
create function net.http_get(url text, params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint language sql as $$ select 1::bigint $$;
"""

ORDER = ["settings", "seqs", "tables", "cons_nonfk", "cons_fk", "indexes", "functions", "views", "triggers", "rls", "setup"]


def fresh(dbname="test"):
    c = psycopg2.connect(host="/tmp", port=5499, user="postgres", dbname="postgres"); c.autocommit = True
    k = c.cursor()
    k.execute(f"drop database if exists {dbname} with (force)"); k.execute(f"create database {dbname}")
    for r in ("anon", "authenticated", "service_role"):
        k.execute(f"do $$ begin create role {r} nologin; exception when duplicate_object then null; end $$")
    c.close()


def run(path, dbname="test", stubs=True):
    fresh(dbname)
    conn = psycopg2.connect(host="/tmp", port=5499, user="postgres", dbname=dbname)
    conn.autocommit = True
    cur = conn.cursor()
    if stubs:
        cur.execute(STUBS)
    cur.execute("set search_path = public, extensions; set check_function_bodies = off;")
    d = json.load(open(path))
    fails = []
    for k in ORDER:
        pending = list(d.get(k) or [])
        for _ in range(6):  # retry views/functions that depend on each other
            nxt = []
            for s in pending:
                try:
                    cur.execute(s)
                except Exception as e:
                    nxt.append((s, str(e).splitlines()[0]))
            if not nxt or len(nxt) == len(pending):
                break
            pending = [s for s, _ in nxt]
        for s, e in (nxt if pending else []):
            fails.append((k, e, s[:120].replace("\n", " ")))
    return fails


if __name__ == "__main__":
    f = run(sys.argv[1])
    for k, e, s in f:
        print(f"[{k}] {e}\n     {s}")
    print(f"{len(f)} failures")
