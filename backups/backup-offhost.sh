#!/usr/bin/env bash
# backups/backup-offhost.sh — copy local backups somewhere the host cannot take
# with it when it dies. Runs LAST, after every local backup has completed.
#
# A backup that only exists on the machine being backed up is not a backup.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="${PROJECT_DIR}/.env.prod"
source "${SCRIPT_DIR}/lib/env.sh"
source "${SCRIPT_DIR}/lib/metrics.sh"

BACKUP_DIR="${PROJECT_DIR}/backups/artifacts"
TIMESTAMP="$(date -Iseconds)"

MODE="$(get_env OFF_HOST_MODE)"
RSYNC_TARGET="$(get_env OFF_HOST_RSYNC_TARGET)"
S3_BUCKET="$(get_env OFF_HOST_S3_BUCKET)"
WEBHOOK_FILE="${PROJECT_DIR}/monitoring/alertmanager/secrets/webhook-url"

send_alert() {
  echo "[$TIMESTAMP] ALERT: $1"
  [ -f "$WEBHOOK_FILE" ] || return 0
  curl -sf -X POST "$(tr -d '\n\r' < "$WEBHOOK_FILE")" \
    -H "Content-Type: application/json" \
    -d "{\"text\": \"[backup] $1\"}" >/dev/null 2>&1 || true
}

[ -d "$BACKUP_DIR" ] || { send_alert "Off-host backup FAILED: $BACKUP_DIR missing"; exit 1; }

case "$MODE" in
  rsync)
    [ -n "$RSYNC_TARGET" ] || { send_alert "OFF_HOST_RSYNC_TARGET not set"; exit 1; }
    # --delete mirrors deletions, so local retention pruning propagates.
    # ⚠️ It also propagates an accidental local wipe. If you want the remote to
    # be a safety net against local deletion, DROP --delete and prune remotely
    # on a longer schedule, or use a versioned/immutable destination.
    rsync -avz --delete "${BACKUP_DIR}/" "${RSYNC_TARGET}" \
      || { send_alert "Off-host rsync FAILED"; exit 1; }
    ;;
  s3)
    [ -n "$S3_BUCKET" ] || { send_alert "OFF_HOST_S3_BUCKET not set"; exit 1; }
    # Prefer a bucket with versioning + object lock so ransomware cannot
    # overwrite your only remaining copy.
    aws s3 sync "${BACKUP_DIR}/" "s3://${S3_BUCKET}/" --delete \
      || { send_alert "Off-host S3 sync FAILED"; exit 1; }
    ;;
  *)
    send_alert "Off-host backup FAILED: unknown OFF_HOST_MODE '$MODE'"; exit 1 ;;
esac

record_backup_success offhost 0
echo "[$TIMESTAMP] Off-host backup completed successfully"
