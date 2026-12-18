#!/usr/bin/env bash
# Report one bot event to Mission Control. Meant for cron jobs and shell bots.
#   occ_emit.sh <agent-id> <kind> "<summary>"
#   kind: heartbeat | task_started | task_finished | needs_human | (any kind /fleet/events accepts)
# Needs OCC_INGEST_TOKEN (env, or OCC_ENV_FILE pointing at the stack's .env).
# OCC_URL defaults to http://127.0.0.1:8081. Never fails the calling job:
# if Mission Control is down, the bot keeps working and this prints a warning.
set -uo pipefail
agent="${1:?agent id}"; kind="${2:?kind}"; summary="${3:-}"
url="${OCC_URL:-http://127.0.0.1:8081}"
if [[ -z "${OCC_INGEST_TOKEN:-}" && -n "${OCC_ENV_FILE:-}" && -f "$OCC_ENV_FILE" ]]; then
  OCC_INGEST_TOKEN="$(grep -E '^OCC_INGEST_TOKEN=' "$OCC_ENV_FILE" | cut -d= -f2-)"
fi
[[ -n "${OCC_INGEST_TOKEN:-}" ]] || { echo "occ_emit: no OCC_INGEST_TOKEN" >&2; exit 0; }
body=$(python3 -c 'import json,sys; print(json.dumps({"agent":sys.argv[1],"kind":sys.argv[2],"summary":sys.argv[3]}))' "$agent" "$kind" "$summary")
curl -fsS -m 5 -o /dev/null -X POST "$url/fleet/events" \
  -H 'Content-Type: application/json' -H "Authorization: Bearer $OCC_INGEST_TOKEN" \
  -d "$body" || echo "occ_emit: Mission Control unreachable at $url" >&2
exit 0
