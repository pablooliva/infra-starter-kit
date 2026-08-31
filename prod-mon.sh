#!/usr/bin/env bash
# prod-mon.sh — helper for the MONITORING stack (a separate Compose project,
# so `prod.sh down` never takes your observability down with the app).
#
# Usage: ./prod-mon.sh up -d | ps | logs -f prometheus | restart grafana
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

exec docker compose \
  -f "${SCRIPT_DIR}/monitoring/docker-compose.monitoring.yml" \
  --env-file "${SCRIPT_DIR}/.env.prod" \
  "$@"
