#!/usr/bin/env bash
# cis-bench.sh — run the CIS Docker Engine Benchmark against this host.
#
# Control 10 ("Applicable CIS benchmark applied to each system type — OS,
# container platform, DB") asks for a recognised, auditable hardening baseline
# instead of a hand-rolled one. This script covers the CONTAINER PLATFORM leg.
#
# The other two legs are NOT covered here and need a decision, not a script:
#   OS  — CIS Ubuntu Linux Benchmark. Automated scanning means CIS-CAT, which
#         requires a CIS SecureSuite membership. Free-ish alternatives (Lynis,
#         OpenSCAP with an SSG profile) are close but are not the CIS benchmark.
#   DB  — CIS PostgreSQL / MongoDB Benchmarks. Same story.
# Whatever you choose, record it in docs/policy-controls.md. "No benchmark"
# must never quietly become "not hardened".
#
# ⚠️ This mounts the Docker socket read-only into a container. Socket access is
# root-equivalent — that is exactly why the kit keeps the `docker` group empty.
# Run it deliberately, from an admin shell, not from CI with stored creds.
#
# Read the output as a baseline, not a grade. Several WARNs are deliberate
# choices here (e.g. host networking on node-exporter) — those belong in the
# deviations table with a justification, not in a scramble to make the score go
# up. A silenced warning you did not understand is worse than a red line.
#
# Usage: sudo ./scripts/cis-bench.sh [report-dir]

set -euo pipefail

REPORT_DIR="${1:-reports}"
STAMP="$(date +%Y-%m-%d)"
OUT="${REPORT_DIR}/cis-docker-${STAMP}.txt"

command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }
mkdir -p "$REPORT_DIR"

echo "==> CIS Docker Engine Benchmark  (host: $(hostname))"
echo "==> writing ${OUT}"

# --net/--pid/--userns host and the read-only mounts are what the tool needs to
# inspect the daemon, its unit files and its on-disk state. cap audit_control
# lets it read audit rules (benchmark section 1.1.x).
docker run --rm \
  --net host --pid host --userns host \
  --cap-add audit_control \
  -e DOCKER_CONTENT_TRUST="${DOCKER_CONTENT_TRUST:-0}" \
  -v /etc:/etc:ro \
  -v /var/lib:/var/lib:ro \
  -v /var/run/docker.sock:/var/run/docker.sock:ro \
  -v /usr/bin/containerd:/usr/bin/containerd:ro \
  -v /usr/bin/runc:/usr/bin/runc:ro \
  -v /usr/lib/systemd:/usr/lib/systemd:ro \
  --label docker_bench_security \
  docker/docker-bench-security 2>&1 | tee "$OUT"

echo
echo "==> done: ${OUT}"
echo "    Now do the part that matters: for every [WARN], either fix it or add a"
echo "    row to the deviations table in docs/policy-controls.md with a"
echo "    justification and a named risk owner. Control 10 requires re-checking"
echo "    after major changes and on a defined cycle — put it in the calendar."
