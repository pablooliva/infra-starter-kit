# New AI Application — Deployment Checklist

Copy into the project and tick through. Items marked **[V]** are *verifications*
— they catch silent failures that configuration alone does not.

---

## 0. Decide (before provisioning anything)

- [ ] New host, or a stack on an existing host? (Sharing = join `caddy_net`, add
      a Caddyfile block, add scrape targets. New host = full section 1.)
- [ ] **Data of record vs. rebuildable data** identified and written down.
      This determines backup scope and RPO.
- [ ] Auth model decided: who may log in, via what IdP, and the group→role map.
- [ ] **Model egress enumerated** (AI-specific): which outbound domains may
      tools/actions reach; is code execution enabled; which tools can take
      irreversible actions; is there a human-in-the-loop gate for those.
- [ ] Data residency + DPA confirmed. Record which region for inference,
      which for embeddings, and why.
- [ ] RPO / RTO targets written down.
- [ ] Failure mode of any request-path guardrail chosen: fail-open or
      fail-closed (see `docs/runbooks/guardrail-override.md`).

## 1. Host

- [ ] `admin_users` filled with real public keys; uids in the 110x range
- [ ] `service_users` reserves the container uid (**not** one a human will get)
- [ ] `--check` run reviewed before applying
- [ ] Playbook applied with a second SSH session held open
- [ ] **[V]** Key login works; password auth **refused**
- [ ] **[V]** `sudo ufw status verbose` → default deny in, 22/80/443 only
- [ ] **[V]** `getent group docker` → **empty**
- [ ] fail2ban has an explicit `jail.local` with `[sshd] enabled = true`
      (installing the package proves nothing)
- [ ] **[V]** `sudo fail2ban-client status sshd` shows the jail active
- [ ] unattended-upgrades has an **auto-reboot policy** (patches are not applied
      until reboot), scheduled outside the backup window
- [ ] SSH uses ufw `limit` rather than `allow`
- [ ] **[V]** `docker info` shows `live-restore` and `no-new-privileges`
- [ ] **[V]** `timedatectl status` → NTP synchronised (backup retention windows
      are meaningless with a drifting clock)
- [ ] Cloud-provider firewall attached (Docker can bypass ufw)
- [ ] `docker network create caddy_net`

## 2. Secrets

- [ ] Every secret generated fresh; **zero placeholders** remain
- [ ] `.sops.yaml` lists one recipient **per person + per host** (not one shared key)
- [ ] Whole env file encrypted → `secrets/app.sops.env`
- [ ] **[V]** `git check-ignore .env.prod` passes for every plaintext path
- [ ] **[V]** `git log --all --full-history -- .env.prod` is empty (never committed)
- [ ] Decrypted file on host: `chmod 600` **and** chowned to the container uid
- [ ] Values containing `$` stored pre-escaped (`$$`)
- [ ] `docs/runbooks/secret-rotation.md` impact table filled in

## 3. Edge (Caddy)

- [ ] Site block added; per-host sites gated via `EDGE_EXTRA_SITES`
- [ ] Security headers: HSTS, `nosniff`, CSP, Referrer-Policy
- [ ] Upstream CORS stripped if the app answers `Access-Control-Allow-Origin: *`
- [ ] One canonical hostname; the rest 301-redirect
- [ ] `caddy validate` clean, then `caddy reload`
- [ ] **[V]** TLS issued and valid: `curl -sI https://app.example.com | head -1`
- [ ] **[V]** No app container publishes a host port:
      `docker ps --format '{{.Names}}\t{{.Ports}}' | grep -v '127.0.0.1'`
      (remember ufw does NOT cover these — the cloud firewall is the only
      control, so a stray publish is a single-control surface)
- [ ] **[V]** After any upstream merge, re-diff the service list:
      `docker compose config --services` — an upstream commit can silently add
      a new, unhardened, port-publishing service to the base compose file
- [ ] `caddy_data` volume included in the config backup

## 4. Application stack

- [ ] Every image pinned to a release tag (or digest + dated debt note)
- [ ] `user:` pinned **literally**, `cap_drop: ALL`, `no-new-privileges`,
      read-only rootfs where tolerated
- [ ] **Bind-mount paths chowned to the pinned uid BEFORE first `up`**
- [ ] `ports: !override []` on every database
- [ ] Health check per service, using a probe the image can actually run
- [ ] Resource limits set
- [ ] **[V]** Limits actually enforced: `docker stats --no-stream` (they can be
      silently ignored depending on the cgroup driver)
- [ ] Log driver + rotation on every service
- [ ] Production env: `NODE_ENV=production` (secure cookies), log level, and
      the **correct proxy hop count** (wrong value breaks rate limiting *and*
      secure-cookie detection simultaneously)
- [ ] Public registration disabled; domain allowlist as the second layer
- [ ] Rate limits + ban thresholds tuned
- [ ] **[V]** DB not reachable from outside: from your laptop,
      `nc -zv <host> 5432` must fail
- [ ] **[V]** Session cookie has `Secure` + `HttpOnly` (DevTools → Application)
- [ ] First admin bootstrapped via CLI (registration is off)

## 5. Observability

- [ ] Scrape job added for the app
- [ ] **Blackbox liveness probe** added (do not rely on traffic-derived signals —
      at 3am a dead service and an idle one look identical)
- [ ] Public hostnames added to `blackbox-tls` targets
- [ ] Baseline alerts present: ServiceDown, disk 80/90%, container memory,
      host memory, 5xx rate, BackupStale, TLS expiry
- [ ] AI-specific alerts: guardrail breaker open, **guardrail service down**,
      token-spend anomaly, admin-endpoint abuse
- [ ] Provider budget alerts (Azure Budget / AWS Budgets) at 50/75/90%
- [ ] Grafana datasource + dashboards provisioned from files
- [ ] **[V]** Grafana provider paths are **disjoint** (overlap silently blocks
      *all* dashboard updates)
- [ ] Config mounted as **directories**, not single files
- [ ] **[V]** Every alert rule returns series — a rule over a non-existent
      metric never fires:
      ```sh
      curl -s 'http://127.0.0.1:9090/api/v1/query?query=<metric>' | jq '.data.result|length'
      ```
- [ ] **[V]** Alert routing proven by firing a **real** test alert end-to-end
      into the chat channel (not just "the config looks right")
- [ ] **[V]** Alertmanager and blackbox-exporter are themselves scrape targets —
      otherwise `ServiceDown` does not cover them and their death is invisible
- [ ] Dead-man's switch (`Watchdog`) routed to an **external** heartbeat service
      that alarms when pings stop — and confirmed it is NOT falling through to
      the normal channel as permanent noise
- [ ] Inode-exhaustion and OOM-kill alerts present (byte-based disk alerts do
      not cover either)
- [ ] Cron watchdog installed and covering the new stack
- [ ] **External, off-host uptime check configured** — the only signal that
      survives total host loss

## 6. Backups

- [ ] One script per data store; `get_env`, never `source`
- [ ] Artefact size sanity-checked (a 0-byte "successful" dump is the classic)
- [ ] Retention prune in place
- [ ] `record_backup_success` called on the happy path
- [ ] node-exporter has `--collector.textfile.directory` **and** the dir mounted
- [ ] **[V]** `backup_last_success_timestamp` visible in Prometheus (0 results
      = the BackupStale alert is dead config)
- [ ] Cron installed; off-host job runs last
- [ ] Config backup covers the new files, **encrypted env only**
- [ ] **[V]** Off-host destination actually received the files
- [ ] **[V] Restore drill performed and TIMED** → RTO recorded in the DR runbook

## 7. Documentation

- [ ] Host bring-up, service restart, backup/restore, DR, secret rotation
- [ ] Guardrail-override runbook (AI-specific)
- [ ] Data-erasure script cascading across **every** store — database, object
      storage, **and** vector store (the vector store is the one people forget,
      and embeddings can reconstruct deleted content)
- [ ] Accepted risks listed explicitly with their mitigations
- [ ] **[V]** CI runs on the branch you actually merge to
- [ ] `SERVICE.md` created from `docs/SERVICE.template.md` and **filled in** —
      named Process Owner, named technical owner, deputies for both

## 8. Policy controls

The corporate control catalogue your service is measured against asks for things
configuration alone does not produce — ownership, evidence, and a cadence. See
`docs/policy-controls.md` for the full map of what this kit does and does not
cover.

- [ ] **Roles named**, not assigned to a team. A team cannot be paged and cannot
      sign off. Deputies defined for both roles.
- [ ] **Data inventory written**, each data set classified (public / internal /
      confidential / strictly confidential) with a location and a retention
      period. Do this *before* deciding on encryption and backup scope — the
      classification is what makes those decisions defensible.
- [ ] Record of Processing Activity filed if any personal data is involved
- [ ] **CIS benchmark run for the container platform**: `sudo ./scripts/cis-bench.sh`
- [ ] OS and DB benchmark approach **decided and written down** (CIS-CAT needs a
      paid membership; Lynis/OpenSCAP are near-equivalents but are not the CIS
      benchmark — either is fine, silence is not)
- [ ] **[V]** Every benchmark WARN either fixed or entered in the deviations
      table with a justification and a named risk owner
- [ ] Benchmark re-check scheduled — "after major changes and on a defined
      cycle" means a calendar entry, not an intention
- [ ] **Vulnerability scan run**: `./scripts/scan-images.sh`, and put on a schedule
- [ ] **[V]** Scanner coverage matches the asset list in `SERVICE.md` — a scan
      that misses an asset reports a clean bill of health for it
- [ ] Remediation SLA per severity agreed, and re-scan kept as closure evidence
- [ ] Pre-release scan (and, for an internet-facing service, a **penetration
      test**) completed before go-live; critical/high fixed, then retested
- [ ] Image staleness tracked — pinned means frozen; something must tell you how
      far behind a pin has drifted before a CVE does
- [ ] **Log aggregation + retention decided.** Availability monitoring answers
      "is it up?", never "what happened?". Container logs rotate away, so with
      no aggregation there is no post-incident forensics at all.
- [ ] Security-event alerting: failed logins, admin-endpoint access, account
      creation, guardrail bypass attempts
- [ ] **[V]** Every admin surface is behind the central IdP — or its sign-in
      logs are forwarded centrally. Edge basic auth and a local Grafana admin
      are shared, single-factor identities outside your IdP that nobody can
      deprovision per-person.
- [ ] **Deviations table filled in** for everything not fully implemented:
      control, what you do instead, why, compensating control, **named risk
      owner**, review date. Missing any of the five makes it a hole rather than
      an accepted risk.
