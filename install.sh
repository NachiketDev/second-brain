#!/usr/bin/env bash
# Second Brain installer. Needs the Supabase CLI (https://supabase.com/docs/guides/cli) and an empty Supabase project.
#
#   ./install.sh                     install the core (asks for your project and a Gemini API key)
#   ./install.sh --with agent,gmail  also install optional modules (see docs/modules.md)
#   ./install.sh doctor              check every piece and say what is broken
#   ./install.sh demo                load fictional demo data (people, facts, tasks) to try the screens
#   ./install.sh demo-clear          remove the demo data again (your own data stays)
#   ./install.sh gmail-url <url>     save the address of your deployed Gmail bridge
#   ./install.sh show                print your connector URL and keys again
#
# Safe to run again: it only adds what is missing and never deletes your data.
set -euo pipefail
cd "$(dirname "$0")"

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok() { printf '  \033[32mok\033[0m  %s\n' "$*"; }
warn() { printf '  \033[33m!!\033[0m  %s\n' "$*"; }
die() { printf '\033[31mError:\033[0m %s\n' "$*" >&2; exit 1; }
sql() { supabase db query --remote --yes "$1"; }

FUNCTIONS=(ingest poll compiler agents digest brain-mcp desk)
MODULES=""
CMD="install"
while [ $# -gt 0 ]; do
  case "$1" in
    --with) MODULES="${2:-}"; shift 2 ;;
    --with=*) MODULES="${1#--with=}"; shift ;;
    doctor|demo|demo-clear|show|gmail-url) CMD="$1"; shift; break ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option $1 (try --help)" ;;
  esac
done

command -v supabase >/dev/null || die "the Supabase CLI is not installed. See https://supabase.com/docs/guides/cli (npm i -g supabase, or brew install supabase/tap/supabase)."

has_gemini() { local list; list="$(supabase secrets list 2>/dev/null || true)"; [[ "$list" == *GEMINI_API_KEY* ]]; }

linked_ref() { cat supabase/.temp/project-ref 2>/dev/null || true; }

ensure_link() {
  local ref; ref="$(linked_ref)"
  if [ -z "$ref" ]; then
    bold "Link your Supabase project"
    echo "  Find the project ref in the dashboard URL: https://supabase.com/dashboard/project/<ref>"
    read -r -p "  Project ref: " ref
    [ -n "$ref" ] || die "a project ref is needed"
    supabase link --project-ref "$ref"
  fi
  REF="$(linked_ref)"; [ -n "$REF" ] || die "could not link the project"
  URL="https://$REF.supabase.co"
}

modules_array() {
  local out="" m
  IFS=',' read -r -a list <<< "$MODULES"
  for m in "${list[@]:-}"; do
    m="$(echo "$m" | tr -d ' ')"; [ -z "$m" ] && continue
    case "$m" in agent|gmail) out="$out,'$m'" ;; *) die "unknown module $m (agent, gmail)" ;; esac
  done
  echo "array[${out#,}]::text[]"
}

case "$CMD" in
doctor)
  ensure_link
  bold "Checking $URL"
  sql "select case when (c->>'ok')::boolean then 'ok   ' else 'FIX  ' end || (c->>'check')
              || coalesce('  (' || nullif(c->>'detail', '') || ')', '')
              || case when (c->>'ok')::boolean then '' else E'\n       ' || (c->>'fix') end as result
       from jsonb_array_elements(brain_doctor()->'checks') c;"
  echo
  bold "Edge function secrets"
  if has_gemini; then ok "GEMINI_API_KEY is set"; else warn "GEMINI_API_KEY is missing: supabase secrets set GEMINI_API_KEY=<key from aistudio.google.com>"; fi
  exit 0 ;;
demo)
  ensure_link
  bold "Loading fictional demo data"
  supabase db query --remote --yes --file supabase/demo.sql >/dev/null
  ok "Demo people, facts and tasks added. Remove them any time with: ./install.sh demo-clear"
  exit 0 ;;
demo-clear)
  ensure_link
  supabase db query --remote --yes --file supabase/demo_clear.sql >/dev/null
  ok "Demo data removed"
  exit 0 ;;
gmail-url)
  ensure_link
  [ -n "${1:-}" ] || die "usage: ./install.sh gmail-url https://script.google.com/macros/s/.../exec"
  case "$1" in https://script.google.com/*) ;; *) die "that does not look like an Apps Script web app URL" ;; esac
  case "$1" in *"'"*|*" "*) die "the URL should not contain quotes or spaces" ;; esac
  sql "select brain_secret_ensure('brain_gmail_bridge_url', '$1') is not null as saved;" >/dev/null
  ok "Gmail bridge URL saved. Email is read every 30 minutes."
  exit 0 ;;
show)
  ensure_link
  MODULES="$(sql "select string_agg(m, ',') from jsonb_array_elements_text(coalesce((select value from kv where key = 'installed_modules'), '[]')) m;" | grep -oE '(agent|gmail)(,(agent|gmail))*' | head -1 || true)"
  sql "select key, value from jsonb_each_text(brain_install('$URL', $(modules_array))) where key <> 'schedules';"
  exit 0 ;;
esac

# ----- install -----
bold "Second Brain installer"
ensure_link
ok "Linked to $URL"

bold "1/5  Database"
supabase db push --yes
ok "Schema applied"

bold "2/5  Functions"
fns=("${FUNCTIONS[@]}")
[[ ",$MODULES," == *",agent,"* ]] && fns+=(agent-mcp)
for f in "${fns[@]}"; do
  supabase functions deploy "$f" --no-verify-jwt --use-api >/dev/null && ok "$f"
done

bold "3/5  AI model key"
if has_gemini; then
  ok "GEMINI_API_KEY already set"
else
  echo "  The brain compiles your notes with Gemini's free tier. Get a key at https://aistudio.google.com/apikey"
  read -r -s -p "  Paste your Gemini API key (hidden, Enter to skip): " key; echo
  if [ -n "$key" ]; then supabase secrets set "GEMINI_API_KEY=$key" >/dev/null && ok "Saved"; else warn "Skipped: nothing compiles until you set it"; fi
fi
read -r -p "  Calendar feed (secret iCal URL, Enter to skip; several separated by commas): " ics
[ -n "$ics" ] && supabase secrets set "CALENDAR_ICS_URL=$ics" >/dev/null && ok "Calendar feed saved"

bold "4/5  Secrets and schedules"
sql "select key, value from jsonb_each_text(brain_install('$URL', $(modules_array)));"

bold "5/5  Check"
"$0" doctor || true

cat <<EOF

$(bold "Next")
  1. In Claude (claude.ai): Settings, Connectors, Add custom connector. Paste the connector_url above.
  2. Make a Claude Project called "Second Brain", paste prompts/PROJECT_INSTRUCTIONS.md into its instructions,
     and say "set up my brain". Claude asks your name, timezone and goals and saves them.
  3. Open the desk: desk-app/index.html in your browser and paste the connector_url once.
  Keep connector_url and any key above private: anyone with them can read your brain.
  Lost them? ./install.sh show
EOF
