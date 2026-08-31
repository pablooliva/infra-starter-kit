#!/usr/bin/env bash
# prod.sh — production Docker Compose helper for the APP stack.
# Contains no secrets — safe to commit.
#
# Usage:
#   ./prod.sh up -d        # start
#   ./prod.sh restart app  # restart one service
#   ./prod.sh logs -f app  # follow logs
#   ./prod.sh ps
#
# File merge order (later wins):
#   1. app/docker-compose.yml       — base definitions
#   2. app/docker-compose.prod.yml  — production overrides (users, caps, limits)
#
# NOTE: when -f flags are used, Compose does NOT auto-load
# docker-compose.override.yml. If you keep a dev override file, either list it
# explicitly here or accept that prod ignores it (usually what you want).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# UID is a bash readonly built-in (always set, cannot be reassigned) — export
# it, don't assign. GID is not a built-in, so set it if missing.
# ⚠️ These exist only to silence "variable not set" warnings. Do NOT use
# ${UID}:${GID} for `user:` in prod — run this script as root and it resolves
# to 0:0, silently re-rooting your "non-root" containers. Pin uids literally.
export UID
export GID="${GID:-$(id -g)}"

# Build metadata for support triage (shown in an About panel, a /version
# endpoint, or a log line at boot). `|| true` so a missing git repo never
# aborts the deploy under `set -e`.
export BUILD_COMMIT="$(git -C "${SCRIPT_DIR}" rev-parse HEAD 2>/dev/null || true)"
export BUILD_BRANCH="$(git -C "${SCRIPT_DIR}" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
export BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

exec docker compose \
  -f "${SCRIPT_DIR}/app/docker-compose.yml" \
  -f "${SCRIPT_DIR}/app/docker-compose.prod.yml" \
  --env-file "${SCRIPT_DIR}/.env.prod" \
  "$@"
