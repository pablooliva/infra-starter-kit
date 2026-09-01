#!/usr/bin/env bash
# scan-images.sh — CVE scan every image this deployment runs, plus an IaC scan.
#
# Covers three controls that the rest of this kit does not touch at all:
#   12 — Security Patching. Images are PINNED to release tags on purpose, which
#        is right for reproducibility and wrong for patching: a pin is frozen,
#        and nothing else here tells you how far behind it has drifted. This is
#        the missing feedback loop.
#   16 — Vulnerability Management. Coverage tracked against the asset inventory,
#        scans on a schedule, findings prioritised by risk, re-scan to confirm.
#   20 — Pre-Release Scans. Run this before a go-live, not only on a cron.
#
# Two passes:
#   image  — CVEs in the running/declared images (OS packages + app deps)
#   config — misconfigurations in the compose files and Ansible (trivy config),
#            which catches a regressed `ports:` or a dropped security_opt
#
# Usage:
#   ./scripts/scan-images.sh              # scan images declared in the compose files
#   ./scripts/scan-images.sh --running    # scan what is ACTUALLY running instead
#
# Exit code is 1 if any CRITICAL is found, so it can gate a pipeline. HIGH is
# reported but does not fail the run — tune to your remediation SLA rather than
# leaving it at a default nobody agreed to.

set -euo pipefail

cd "$(dirname "$0")/.."
REPORT_DIR="reports"
STAMP="$(date +%Y-%m-%d)"
CACHE="${HOME}/.cache/trivy"
mkdir -p "$REPORT_DIR" "$CACHE"

trivy() {
  docker run --rm \
    -v /var/run/docker.sock:/var/run/docker.sock:ro \
    -v "${CACHE}:/root/.cache/" \
    -v "${PWD}:/work" -w /work \
    aquasec/trivy:latest "$@"
}

# ---------------------------------------------------------------------------
# Which images?
# ---------------------------------------------------------------------------
# `mapfile` is bash 4+; macOS ships bash 3.2, and you will run this locally
# before you run it on the host. Read into an array the portable way.
IMAGES=()
collect() { while IFS= read -r line; do [[ -n "$line" ]] && IMAGES+=("$line"); done; }

if [[ "${1:-}" == "--running" ]]; then
  # What is actually running can differ from what is declared — a `docker run`
  # by hand, or a stack nobody re-deployed after editing the file.
  collect < <(docker ps --format '{{.Image}}' | sort -u)
else
  # Declared images across every stack. `compose config` resolves the merge, so
  # this sees what a real deploy would use, including overrides. Each `|| true`
  # covers a stack that is not present or has no .env yet — a fresh clone.
  collect < <(
    { ./prod.sh config 2>/dev/null || true; ./prod-mon.sh config 2>/dev/null || true
      docker compose -f edge/docker-compose.yml config 2>/dev/null || true
    } | awk '/^[[:space:]]+image:/ { print $2 }' | tr -d '"' | sort -u
  )
fi

[[ ${#IMAGES[@]} -gt 0 ]] || { echo "No images found to scan." >&2; exit 1; }

echo "==> ${#IMAGES[@]} image(s) in scope"
printf '    %s\n' "${IMAGES[@]}"

FAILED=0
for img in "${IMAGES[@]}"; do
  safe="${img//[^A-Za-z0-9._-]/_}"
  out="${REPORT_DIR}/trivy-${safe}-${STAMP}.txt"
  echo
  echo "==> ${img}"
  # --ignore-unfixed: a CVE with no upstream fix is not a patching failure, it
  # is a risk-acceptance decision. Drop the flag when you want the full picture
  # for a risk review; keep it when the question is "what can we act on today?"
  if ! trivy image --severity HIGH,CRITICAL --ignore-unfixed \
        --exit-code 1 --scanners vuln "$img" | tee "$out"; then
    grep -q 'CRITICAL' "$out" && FAILED=1
  fi
done

echo
echo "==> IaC / misconfiguration scan"
trivy config --severity HIGH,CRITICAL app/ edge/ monitoring/ ansible/ \
  | tee "${REPORT_DIR}/trivy-config-${STAMP}.txt" || true

echo
echo "==> reports in ${REPORT_DIR}/"
cat <<'NOTE'

    Control 16 is not "we ran a scanner" — it is coverage, schedule, SLA, and
    re-scan evidence. So:
      * check every asset in SERVICE.md appears above (coverage),
      * put this on a schedule (cron / CI), not just in someone's shell history,
      * record a remediation SLA per severity and track against it,
      * re-run after fixing and keep the clean report as closure evidence.

    For Control 12 (staleness), CVE count is a lagging signal. Pair this with a
    tool that watches for newer upstream tags on your pinned images so you learn
    a pin is 14 months old BEFORE a CVE tells you.
NOTE

exit "$FAILED"
