# Policy controls — what this kit covers, and what it does not

Most organisations running a service like this are held to a corporate
information-security control catalogue: the ISO 27001-flavoured list of ~25
technical controls that a Process Owner has to evidence per service. This kit
was distilled from incidents, not from such a catalogue, so the two overlap
strongly in some places and not at all in others.

This file is the honest map. **Read the "Not covered" section first** — the
covered part is the part you were going to get right anyway.

> The controls a compliance reviewer asks about and the controls that actually
> stop your incidents are different sets with a large intersection. Do not
> optimise for either one alone.

---

## Covered by the kit

| Control | Where |
|---|---|
| Operational manual | `docs/runbooks/` — bring-up, restart, backup/restore, DR, secret rotation, guardrail override |
| System hardening | `ansible/roles/hardening`, `ansible/roles/docker`, `app/docker-compose.prod.yml` |
| OS security patching | `unattended-upgrades` + **auto-reboot policy** (a downloaded fix is not an applied fix) |
| TLS in transit | `edge/Caddyfile` — automatic ACME, HSTS, no legacy versions; expiry probed by `blackbox-tls` |
| Network segmentation (partial) | Databases on the internal bridge only; `ports: !override []`; edge reaches apps by name |
| RBAC at the host layer | Named admins with key-only login, password-required sudo, **empty `docker` group** |
| Password/secret standards | SOPS + age; long random generated secrets; no forced expiry; nothing in git |
| High-availability planning (partial) | RPO/RTO decided in `CHECKLIST.md` §0; `docs/runbooks/disaster-recovery.md` |
| CIS benchmark — container platform | `scripts/cis-bench.sh` |
| Vulnerability + pre-release scanning | `scripts/scan-images.sh` |
| Defined roles, architecture, data inventory | `docs/SERVICE.template.md` — copy it, fill it in |

## NOT covered — you have to build or buy these

Each of these is a control a reviewer will ask for and this kit does not give
you. Listed with the cheapest honest starting point, because "not covered" with
no next step is how a gap becomes permanent.

| Control | Why it is missing | Cheapest start |
|---|---|---|
| **Security monitoring / log retention** | The monitoring stack here is *availability* monitoring. It answers "is it up?", never "what happened?". Container `json-file` logs rotate at 10 MB × 3 and are then gone — there is no forensic trail after an incident, and no alerting on failed logins, admin access or account creation. | Add Loki next to Prometheus (same Grafana, same Alertmanager), ship container + auth logs, set a retention period, then add security-event alert rules. |
| **DMZ / true network zoning** | One VM cannot have a DMZ. Edge and data share a host and a bridge. | Accept as a documented deviation, or move the edge to a second host. |
| **Endpoint protection (EDR)** | No agent, no managed detection. `fail2ban` is an SSH brute-force throttle — do not let it stand in for EDR in a review, it detects nothing else. | Buy it, or document the deviation with the compensating controls. |
| **Pre-release penetration test** | Nothing here tests an internet-facing system against a real attacker before it is exposed. | Scope one before go-live; `scripts/scan-images.sh` is a scan, not a pentest. |
| **Continuous exposure agent on internet-facing hosts** | Prometheus has no notion of exposure. Between scheduled scans you are blind to newly disclosed CVEs. | An agent reporting to a central platform, or accept the scan cadence as the deviation. |
| **Central identity / SSO for admin tools** | Caddy basic auth and Grafana's local admin are credentials *outside* your IdP. Their sign-in events reach no central monitoring, and a shared `admin` account cannot be deprovisioned per-person. | Put internal tools behind the IdP via Caddy `forward_auth`; failing that, forward their audit logs centrally. |
| **MFA on internet-facing logins** | Basic auth is one factor. So is an SSH key. | IdP-backed auth at the edge; passkeys/FIDO2 where the platform supports them. |
| **Secure SDLC gate** | The README says it plainly: no CI config. So no enforced review, no dependency scan, no secret scan before merge. | CI **on the branch you actually merge to** — that specific miss is why an unreviewed upstream service can reach production. |
| **Image staleness tracking** | Pinning images is correct and makes them frozen. Nothing here reports how far behind a pin has drifted. | A bot that watches upstream tags; treat "14 months behind" as a finding in its own right, before any CVE says so. |
| **Full-disk encryption at rest** | Host volume encryption is out of this kit's scope — but note the decrypted `.env.prod` lives on that volume. | Provider-side volume encryption; keep the plaintext env file's lifetime as short as you can. |
| **Access recertification / joiner-mover-leaver** | `admin_users` is a list in a file with no review cycle attached. | Put a recertification date in `SERVICE.md` and actually hold it. |

---

## The deviations table is the deliverable

Most catalogues of this kind say the same thing: full implementation is the
default, and **deviations must be documented and justified with a named risk
owner**. That sentence is the one to design around.

It means a single-VM deployment is not automatically non-compliant. It means an
*undocumented* single-VM deployment is. The gap between those two states is a
table someone fills in — see the "Accepted deviations" section of
`docs/SERVICE.template.md`.

A deviation row needs all five of these or it is not a deviation, it is a hole:

1. **Which control**, by name.
2. **What you actually do instead.**
3. **Why** — the business or architectural reason, in a sentence a reviewer can
   evaluate.
4. **The compensating control** that carries the risk in the meantime.
5. **A named risk owner and a review date.** A deviation with no owner expires
   into an audit finding the moment anyone looks.

This is the same principle as lesson 15 in the README — *a comment is not a
control* — applied to compliance instead of configuration. An unwritten
justification protects nobody.
