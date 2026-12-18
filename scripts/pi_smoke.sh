#!/usr/bin/env bash
# Smoke test for a Mission Control deployment (Pi or anywhere).
#   OCC_INGEST_TOKEN=... bash scripts/pi_smoke.sh [base_url]
# Reads the token from ./.env when it is not in the environment.
# Every event it posts is marked synthetic, so the console shows it as "demo".
set -euo pipefail

BASE="${1:-http://127.0.0.1:${OCC_PORT:-8081}}"
if [[ -z "${OCC_INGEST_TOKEN:-}" && -f .env ]]; then
  OCC_INGEST_TOKEN="$(grep -E '^OCC_INGEST_TOKEN=' .env | cut -d= -f2-)"
fi
: "${OCC_INGEST_TOKEN:?set OCC_INGEST_TOKEN or put it in .env}"

pass=0; fail=0
check() { # name, expected, actual
  if [[ "$2" == "$3" ]]; then echo "PASS  $1"; pass=$((pass+1));
  else echo "FAIL  $1 (expected $2, got $3)"; fail=$((fail+1)); fi
}
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }

check "API is ready"                 200 "$(code "$BASE/ready")"
check "console page loads"           200 "$(code "$BASE/console")"
check "fleet roster loads"           200 "$(code "$BASE/fleet")"
check "ingest refuses a missing token" 401 "$(code -X POST "$BASE/fleet/events" \
  -H 'Content-Type: application/json' -d '{"kind":"heartbeat"}')"

stamp="pi-smoke $(date -u +%Y-%m-%dT%H:%M:%SZ)"
check "ingest accepts the real token" 202 "$(code -X POST "$BASE/fleet/events" \
  -H 'Content-Type: application/json' -H "Authorization: Bearer $OCC_INGEST_TOKEN" \
  -d "{\"agent\":\"home-nas-ops\",\"kind\":\"heartbeat\",\"summary\":\"$stamp\",\"synthetic\":true}")"

if curl -s "$BASE/fleet/events?limit=20" | grep -q "$stamp"; then
  check "event shows up in the feed" yes yes
else
  check "event shows up in the feed" yes no
fi

echo "---"
echo "$pass passed, $fail failed. Console: $BASE/console"
[[ $fail -eq 0 ]]
