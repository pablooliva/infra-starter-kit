#!/usr/bin/env bash
# backups/backup-postgres.sh — logical dump of Postgres, with retention.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="${PROJECT_DIR}/.env.prod"
# shellcheck source=lib/env.sh
source "${SCRIPT_DIR}/lib/env.sh"
# shellcheck source=lib/metrics.sh
source "${SCRIPT_DIR}/lib/metrics.sh"

BACKUP_DIR="${PROJECT_DIR}/backups/artifacts/postgres"
RETENTION_DAYS=30
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
CONTAINER="app-postgres"

PGUSER="$(get_env POSTGRES_USER)"
PGDB="$(get_env POSTGRES_DB)"
BACKUP_FILE="${BACKUP_DIR}/${PGDB}_${TIMESTAMP}.dump"

mkdir -p "$BACKUP_DIR"
echo "[$(date -Iseconds)] Starting Postgres backup..."

# --format=custom is compressed and restorable selectively with pg_restore.
docker exec "$CONTAINER" pg_dump --format=custom --username "$PGUSER" "$PGDB" > "$BACKUP_FILE"

SIZE_BYTES="$(stat -c%s "$BACKUP_FILE" 2>/dev/null || stat -f%z "$BACKUP_FILE")"
echo "[$(date -Iseconds)] Backup complete: $BACKUP_FILE ($(du -sh "$BACKUP_FILE" | cut -f1))"

# Guard against a "successful" empty dump — pg_dump can exit 0 having written
# almost nothing if it hit an empty/wrong database.
if [ "$SIZE_BYTES" -lt 1024 ]; then
  echo "[$(date -Iseconds)] ERROR: dump is suspiciously small (${SIZE_BYTES} bytes)" >&2
  exit 1
fi

echo "[$(date -Iseconds)] Pruning backups older than ${RETENTION_DAYS} days..."
find "$BACKUP_DIR" -name '*.dump' -mtime "+${RETENTION_DAYS}" -delete

record_backup_success postgres "$SIZE_BYTES"
echo "[$(date -Iseconds)] Postgres backup completed successfully"
