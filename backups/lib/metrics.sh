#!/usr/bin/env bash
# backups/lib/metrics.sh — publish backup freshness to Prometheus.
#
# THIS IS THE HALF EVERYONE FORGETS. A BackupStale alert whose metric is never
# written produces no series, and a Prometheus alert over an empty series
# NEVER FIRES. You get a dashboard full of green and no backups. Wiring needs
# BOTH ends:
#   1. node-exporter: --collector.textfile.directory=/host/textfile  + the dir
#      bind-mounted (app/docker-compose.prod.yml already does this).
#   2. every backup script calling record_backup_success on the happy path.
#
# Write atomically (temp file + mv). node-exporter may scrape mid-write and a
# partially-written file makes it drop the whole textfile.
TEXTFILE_DIR="${TEXTFILE_DIR:-/opt/docker/app/data/node-exporter-textfile}"

record_backup_success() {
  local type="$1"
  local size_bytes="${2:-0}"
  mkdir -p "$TEXTFILE_DIR"
  local tmp
  tmp="$(mktemp "${TEXTFILE_DIR}/.backup_${type}.XXXXXX")"
  cat > "$tmp" <<EOF
# HELP backup_last_success_timestamp Unix time of the last successful backup.
# TYPE backup_last_success_timestamp gauge
backup_last_success_timestamp{type="${type}"} $(date +%s)
# HELP backup_last_size_bytes Size in bytes of the last successful backup artefact.
# TYPE backup_last_size_bytes gauge
backup_last_size_bytes{type="${type}"} ${size_bytes}
EOF
  chmod 644 "$tmp"
  mv "$tmp" "${TEXTFILE_DIR}/backup_${type}.prom"
}

# Verify after the first run:
#   curl -s 'http://127.0.0.1:9090/api/v1/query?query=backup_last_success_timestamp' \
#     | jq '.data.result | length'
# 0 means the alert is dead. Anything >0 means it is live.
