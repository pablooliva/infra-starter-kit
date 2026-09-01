# AI Application Starter Kit

An opinionated, single-host substrate for standing up a new AI application:
**Ansible** for host hardening, **Caddy** for the TLS edge, **SOPS/age** for
secrets, **Docker Compose** for the stacks, **Prometheus + Grafana +
Alertmanager + blackbox** for observability, and **cron** for backups.

<https://github.com/pablooliva/infra-starter-kit>

Distilled from a real self-hosted LLM-application deployment. Every comment
marked ⚠️ documents a failure that actually happened in production — those are
the reason this kit exists. Read them; they are the value, not the YAML.

## Why this shape

One VM, Docker Compose, one reverse proxy. Not Kubernetes. This is the right
default until you have a second host **and** someone whose job is to own the
cluster. Everything here is portable to K8s later; nothing here requires it.

## Layout

```
├── ansible/          host provisioning & hardening (hardening, docker, firewall)
├── secrets/          SOPS/age-encrypted env files (safe to commit)
├── edge/             Caddy — TLS, routing, security headers
├── app/              your application stack (base + prod override)
├── monitoring/       Prometheus, Grafana, Alertmanager, blackbox, exporters
├── backups/          backup scripts, freshness metrics, cron, watchdog
├── docs/runbooks/    host bring-up, secret rotation, DR, restart, guardrails
├── docs/SERVICE.template.md   per-service owners, architecture, data inventory
├── docs/policy-controls.md    what a control catalogue asks for vs. what is here
├── scripts/          CIS benchmark + vulnerability scanning
├── prod.sh           app stack wrapper (compose merge + --env-file)
├── prod-mon.sh       monitoring stack wrapper (separate project)
└── CHECKLIST.md      the tick-through list for a new deployment
```

## Quick start

```sh
# 0. Rename things: grep -rl 'example.com' . | xargs sed -i '' 's/example.com/yourdomain/g'

# 1. Host
cp ansible/inventory.example.ini ansible/inventory.ini    # edit
$EDITOR ansible/roles/hardening/defaults/main.yml         # admin_users, service_users
ansible-playbook -i ansible/inventory.ini ansible/site.yml --check
ansible-playbook -i ansible/inventory.ini ansible/site.yml

# 2. Secrets
age-keygen -o age.key                 # public key -> .sops.yaml, private key OFF git
cp .env.prod.template .env.prod       # fill EVERY value
sops -e .env.prod > secrets/app.sops.env

# 3. Edge
docker network create caddy_net
cd edge && cp caddy.env.example caddy.env && docker compose up -d && cd ..

# 4. App + monitoring
./prod.sh up -d
./prod-mon.sh up -d

# 5. Backups
crontab backups/crontab.example

# 6. Ownership + baseline (the part that is not YAML)
cp docs/SERVICE.template.md SERVICE.md   # then actually fill it in
sudo ./scripts/cis-bench.sh              # CIS Docker Engine benchmark
./scripts/scan-images.sh                 # CVE + IaC scan
```

Then work through `CHECKLIST.md`. The post-deploy verification section is the
part that catches the silent failures.

## The things most often gotten wrong

1. **`cap_drop: ALL` + root-owned bind mounts = EACCES crash-loop.** Chown host
   paths to the container uid *before* the first `up`.
2. **`user: "${UID}:${GID}"` run as root resolves to `0:0`.** Pin uids literally.
3. **A Prometheus alert over a non-existent metric never fires.** It looks
   configured and is dead. Verify every rule returns series.
4. **Single-file bind mounts latch onto the inode.** Mount config *directories*
   or your edits silently do nothing after a `git pull`.
5. **Overlapping Grafana provider paths silently block all dashboard updates.**
   Give every provider a disjoint leaf directory.
6. **ufw does not protect Docker-published ports.** Docker writes its own
   iptables rules, evaluated before ufw's. "Default deny incoming" is not
   covering that `ports:` line. Don't publish; let the edge reach the container
   by name.
7. **An upstream merge can add a whole new service.** Base compose files are
   upstream-owned — a `docker compose pull` can hand you an unpinned, unhardened,
   port-publishing container you never reviewed. Diff the service list after
   every merge, and put your overrides in a file upstream does not own.
8. **`up == 0` only covers targets you scrape.** If Alertmanager is not a scrape
   target, nothing tells you it died — and its death silences everything else.
9. **Installing fail2ban is not configuring it.** Ship an explicit `jail.local`;
   `jail.conf` is overwritten on package upgrade and its defaults vary by release.
10. **Security updates are not applied until reboot.** Without an auto-reboot
    policy the host accumulates patched-but-inactive packages indefinitely.
11. **A pinned image is a frozen image.** Pinning is correct — and it means the
    image stops getting patched. Track how far behind each pin has drifted, or
    you will learn it from a CVE.
12. **"No benchmark" quietly becomes "not hardened".** Incident-derived
    hardening has excellent signal and unknown coverage: a topic you never
    thought about looks identical to one you deliberately skipped. Run a named
    baseline so the gaps are enumerable.
13. **A deviation without a named owner is not an accepted risk, it is a hole.**
    Single-VM deployments break several standard controls by construction. That
    is fine and defensible — but only in writing.

## What is deliberately NOT here

- **No `backups` Ansible role.** Backups are cron (`backups/crontab.example`).
  Two mechanisms for one job is how you get a second scheduler competing with
  the first — a real drift incident in the source deployment.
- **No Helm charts / K8s manifests.** See "Why this shape".
- **No CI config.** Add it — and make sure it runs on the branch you actually
  merge to, which is a surprisingly common miss.
- **No log aggregation.** The monitoring stack is *availability* monitoring: it
  answers "is it up?", never "what happened?". Container logs rotate at 10 MB
  and are gone, so there is no forensic trail after an incident and no way to
  alert on failed logins or admin access. Loki next to Prometheus is the
  cheapest fix; until then, know that this is missing rather than assume the
  17 alert rules cover it.
- **No EDR, no pentest, no DMZ.** A single VM cannot have a real DMZ, and
  `fail2ban` detects SSH brute force and nothing else — it is not endpoint
  protection. These are legitimate deviations for this shape of deployment, but
  they are only deviations once written down with a risk owner. See
  `docs/policy-controls.md`.
- **No identity provider.** Caddy basic auth is one shared factor on the public
  internet, and Grafana's local admin is an identity outside your IdP that no
  central monitoring ever sees.
