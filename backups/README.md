# backups

Cron-driven backups. **One mechanism, in one place** — deliberately *not* an
Ansible role, so there is never a second scheduler competing for the same
paths. (Ask how we know.)

## What to back up

| Class | Example | Decision |
|---|---|---|
| Data of record | user accounts, conversations, transactions | **Must** be backed up; drives your RPO |
| Derived / rebuildable | vector embeddings, search indexes | Back up only if rebuild time > acceptable RTO — otherwise document the rebuild |
| Config | compose files, Caddyfile, encrypted env | Back up (encrypted form only) |
| Edge state | `caddy_data` ACME certs | Back up — avoids Let's Encrypt rate limits on rebuild |
| Ephemeral | container logs, caches | Skip |

Write the answer down. "We assumed the other person had it" is the standard
cause of a bad day.

## Rules encoded in these scripts

1. **Never `source` a dotenv.** Use `lib/env.sh`'s `get_env`. Sourcing expands
   `$()` in passwords and dies on readonly built-ins like `UID`.
2. **Emit a freshness metric** (`lib/metrics.sh`) so `BackupStale` is a real
   end-to-end check. Both halves must be wired — the node-exporter textfile
   flag *and* the script's write — or the alert silently never fires.
3. **Sanity-check the artefact size.** `pg_dump` can exit 0 having dumped
   almost nothing.
4. **Off-host last**, and prefer a versioned/immutable destination.
5. **Archive the encrypted env**, never the plaintext one.

## The part people skip

**Do a restore drill, quarterly, and time it.** That number is your real RTO;
everything before the drill is a guess. An untested backup is not a backup —
it is a folder that makes you feel better. Write the result into
`docs/runbooks/disaster-recovery.md`.
