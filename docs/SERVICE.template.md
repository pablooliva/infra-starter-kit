# SERVICE.md — <service name>

Copy this file to the root of the service repo and keep it current. It exists to
satisfy four binding controls in one place, so that "who owns this and what does
it hold?" has an answer that survives the person who built it leaving.

| Control | What it demands | Which section below |
|---|---|---|
| 1 — Operational Manual | Anyone but the builder can operate and recover it | Operations |
| 2 — Defined Roles | Named owner + technical owner + deputies for both | Ownership |
| 3 — Architecture Overview | Components, data flows, dependencies, kept current | Architecture |
| 4 — Data Management | Data inventory, classification, location, retention | Data |

> Treat updating this file as part of "done" for any material change. A stale
> architecture section is worse than none — it gets trusted during an incident.

---

## Ownership

Roles are people, not teams. A team cannot be paged and cannot sign off.

| Role | Name | Deputy | Reviewed |
|---|---|---|---|
| Process Owner (business accountability) | | | YYYY-MM-DD |
| Security Analyst / IT-responsible (technical operation) | | | YYYY-MM-DD |

- Escalation path: <who, then who, then who>
- Re-checked on every joiner/mover/leaver event affecting the names above.

## Architecture

- **Runs on:** <host / provider / region>
- **Components:** <containers, their images, their purpose>
- **External dependencies:** <IdP, model providers, SaaS, payment, mail>
- **Ingress:** <edge, hostnames, who may reach it, auth mechanism>
- **Egress:** <what this service may call outbound; enforced how>
- **Diagram:** <path, kept in-repo — updated on every material change>

## Data

One row per data set. Classification drives everything downstream, so fill it
in before deciding on encryption, backups, or access.

| Data set | Classification | Stored in | Personal data? | Retention | Deletion path |
|---|---|---|---|---|---|
| e.g. user prompts / conversations | Confidential | primary DB | Yes (free text — assume yes) | | erasure script §? |
| e.g. embeddings / vector index | Confidential | vector store | Derived — can reconstruct source | | erasure script §? |
| e.g. uploaded files | | object storage | | | |
| e.g. application logs | Internal | container json-file | Possibly (IPs, user ids) | | |

Classification levels: **Public** / **Internal** / **Confidential** /
**Strictly confidential** (special-category personal data, credentials, critical
trade secrets).

- **Record of Processing Activity filed?** <yes/no — if personal data, this is
  not optional; report new or changed processing to the DPO>
- **Data-erasure script covers:** database ☐ object storage ☐ vector store ☐
  backups ☐ logs ☐
  *(the vector store is the one people forget — embeddings can reconstruct
  deleted content)*

## Operations

Link, do not duplicate. One location per procedure, version-controlled.

| Procedure | Where |
|---|---|
| Bring-up from nothing | `docs/runbooks/host-bringup.md` |
| Routine restart | `docs/runbooks/service-restart.md` |
| Backup + restore | `backups/README.md` |
| Disaster recovery | `docs/runbooks/disaster-recovery.md` |
| Secret rotation | `docs/runbooks/secret-rotation.md` |
| Guardrail override | `docs/runbooks/guardrail-override.md` |

- **RPO / RTO:** <target> / <target>
- **Last restore drill:** YYYY-MM-DD — **measured** RTO: <duration>
  *(an untested backup is not a backup; an unmeasured RTO is a guess)*

## Accepted deviations

Anything not fully implemented needs a reason and a named owner here, or it is
an undocumented gap rather than an accepted risk. See `docs/policy-controls.md`.

| Control | Deviation | Justification | Compensating control | Risk owner | Review date |
|---|---|---|---|---|---|
| | | | | | |
