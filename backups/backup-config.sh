#!/usr/bin/env bash
# backups/backup-config.sh — archive the configuration needed to rebuild.
#
# ⚠️ Archive the ENCRYPTED env (secrets/*.sops.env), NOT the decrypted
# .env.prod. A config backup containing plaintext credentials turns every
# backup copy — including the off-host one — into a secret store.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
source "${SCRIPT_DIR}/lib/metrics.sh"

BACKUP_DIR="${PROJECT_DIR}/backups/artifacts/config"
RETENTION_DAYS=30
TIMESTAMP="$(date +%Y%m%d_%H%M%S)"
ARCHIVE="${BACKUP_DIR}/config_${TIMESTAMP}.tar.gz"

mkdir -p "$BACKUP_DIR"
cd "$PROJECT_DIR"

tar -czf "$ARCHIVE" \
  --exclude='.env' --exclude='.env.prod' --exclude='edge/caddy.env' \
  secrets/ \
  app/docker-compose.yml app/docker-compose.prod.yml \
  monitoring/ \
  edge/Caddyfile edge/sites edge/docker-compose.yml \
  ansible/ \
  prod.sh prod-mon.sh backups/ 2>/dev/null

SIZE_BYTES="$(stat -c%s "$ARCHIVE" 2>/dev/null || stat -f%z "$ARCHIVE")"
find "$BACKUP_DIR" -name 'config_*.tar.gz' -mtime "+${RETENTION_DAYS}" -delete
record_backup_success config "$SIZE_BYTES"
echo "[$(date -Iseconds)] Config backup completed: $ARCHIVE"

# Also worth capturing separately: the edge's ACME state, so a rebuild does not
# re-issue certificates and hit Let's Encrypt rate limits:
#   docker run --rm -v edge_caddy_data:/data -v "$BACKUP_DIR":/backup alpine \
#     tar -czf "/backup/caddy_data_${TIMESTAMP}.tar.gz" -C /data .
