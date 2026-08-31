# Runbook — secret rotation

**Cadence:** annually, and immediately when someone leaves the team or a
secret may have been exposed.

## Procedure
1. Generate the new value (`openssl rand -hex 32`, etc.).
2. `sops secrets/app.sops.env` — edit in place.
3. Commit + MR. The encrypted file is what is reviewed.
4. On the host: `sops -d ... > .env.prod`, `chmod 600`, `chown` to the
   container uid.
5. Restart only the services that read it.
6. Verify, then confirm the old value is dead.

## Impact table — fill this in for YOUR app

| Secret | Services to restart | Invalidates live sessions? | Notes |
|---|---|---|---|
| `JWT_SECRET` | app | **Yes — all users logged out** | Announce first |
| `JWT_REFRESH_SECRET` | app | Yes | |
| `CREDS_KEY` / `CREDS_IV` | app | No, but **any data encrypted with the old key becomes unreadable** — needs a re-encryption migration, not a swap | Highest-risk rotation |
| `POSTGRES_PASSWORD` | app, postgres, postgres-exporter | No | Change in the DB too, not just the env |
| `GRAFANA_ADMIN_PASSWORD` | grafana | No | |
| Provider API keys | app | No | Revoke the old key at the provider |

## Removing a person
1. Delete their age recipient from `.sops.yaml`.
2. `for f in secrets/*.sops.env; do sops updatekeys -y "$f"; done`
3. Remove them from `admin_users`, re-run the hardening role.
4. Rotate anything they held in plaintext.
