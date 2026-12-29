"""Apply the baseline to a blank local Postgres (with stand-ins for Supabase's vault, cron and net) and run the checks.

Needs Postgres 16 listening on /tmp:5499 as user postgres (see test/README.md) and: pip install psycopg2-binary
"""
import pathlib, subprocess, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tools"))
import load_local as L  # noqa: E402
import psycopg2  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
DB = "brain_test"
L.fresh(DB)
c = psycopg2.connect(host="/tmp", port=5499, user="postgres", dbname=DB)
c.autocommit = True
c.cursor().execute(L.STUBS.replace("alter database test", f"alter database {DB}"))
c.close()
psql = ["psql", "-At", "-h", "/tmp", "-p", "5499", "-U", "postgres", "-d", DB, "-v", "ON_ERROR_STOP=1", "-q"]
for f in ["supabase/migrations/00000000000000_baseline.sql", "test/e2e.sql"]:
    r = subprocess.run(psql + ["-f", f], cwd=ROOT, capture_output=True, text=True)
    errs = [l for l in r.stderr.splitlines() if "ERROR" in l or "assert" in l.lower()]
    if r.returncode or errs:
        print(f"FAIL in {f}:\n" + "\n".join(errs or r.stderr.splitlines()[-5:]))
        sys.exit(1)
    print(f"ok  {f}")
print(r.stdout.strip().splitlines()[-1] if r.stdout.strip() else "")
