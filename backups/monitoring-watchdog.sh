#!/usr/bin/env bash
# backups/monitoring-watchdog.sh — watch the watchers.
#
# Runs from cron every 5 minutes and checks Prometheus / Grafana / Alertmanager
# over their loopback bindings. Posts to the alert webhook DIRECTLY — NOT via
# Alertmanager — because the whole point is to still work when the alerting
# pipeline is itself the thing that has broken. Prometheus cannot alert you
# that Prometheus is down.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
STATE_DIR="${PROJECT_DIR}/backups/state"
TIMESTAMP="$(date -Iseconds)"
mkdir -p "$STATE_DIR"

# Share the one webhook secret file with Alertmanager — one secret, one place.
WEBHOOK_FILE="${PROJECT_DIR}/monitoring/alertmanager/secrets/webhook-url"
WEBHOOK_URL=""
[ -f "$WEBHOOK_FILE" ] && WEBHOOK_URL="$(tr -d '\n\r' < "$WEBHOOK_FILE")"

json_escape() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}; s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

send_alert() {
  local message="$1"
  echo "[$TIMESTAMP] ALERT: $message"
  [ -n "$WEBHOOK_URL" ] || return 0
  local msg ts payload
  msg=$(json_escape "$message"); ts=$(json_escape "$TIMESTAMP")
  # NOTE: Microsoft Teams via Power Automate IGNORES a plain {"text": ...}
  # payload — an Adaptive Card is required or the message silently vanishes.
  payload=$(cat <<EOF
{"type":"message","attachments":[{"contentType":"application/vnd.microsoft.card.adaptive","content":{"\$schema":"http://adaptivecards.io/schemas/adaptive-card.json","type":"AdaptiveCard","version":"1.4","body":[{"type":"TextBlock","text":"Monitoring Watchdog","weight":"Bolder","size":"Medium"},{"type":"TextBlock","text":"${msg}","wrap":true},{"type":"TextBlock","text":"${ts}","isSubtle":true,"size":"Small","spacing":"Small"}]}}]}
EOF
)
  curl -sf -X POST "$WEBHOOK_URL" -H "Content-Type: application/json" -d "$payload" \
    >/dev/null 2>&1 || echo "[$TIMESTAMP] WARNING: webhook post failed"
}

# Only alert after TWO consecutive failures (~5 min), so a restart during a
# deploy doesn't page anyone.
check() {
  local name="$1" url="$2"
  local state_file="${STATE_DIR}/.watchdog_${name}"
  if curl -sf --max-time 5 "$url" >/dev/null 2>&1; then
    if [ -f "$state_file" ]; then
      rm -f "$state_file"
      send_alert "RECOVERED: ${name} is healthy again"
    fi
    return 0
  fi
  if [ -f "$state_file" ]; then
    send_alert "${name} has been unhealthy for >5 minutes (${url})"
  else
    date +%s > "$state_file"
  fi
}

check prometheus   "http://127.0.0.1:9090/-/healthy"
check grafana      "http://127.0.0.1:3000/api/health"
check alertmanager "http://127.0.0.1:9093/-/healthy"
echo "[$TIMESTAMP] watchdog run complete"
